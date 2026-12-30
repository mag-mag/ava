import Foundation
import AppKit

// MARK: - Bilingual Persian + English Code-Switching Processor
// Combines:
// 1. Acoustic Dual-Model Alignment (fa.tzf + en-ru-uk.tzf word timestamps + Persian-to-English phonetic skeleton matching)
// 2. Curated Persian->English technical/SEO/dev/everyday glossary (works live during streaming & final pass)
// 3. User-defined custom mappings (`سرچ کنسول = Search Console`)

public enum BilingualCodeSwitchProcessor {
    // MARK: - Custom Pair Parsing (`سرچ کنسول = Search Console` or `سرچ کنسول -> Search Console`)

    public static func parseCustomMappings(_ raw: String) -> [(source: String, target: String)] {
        var pairs: [(String, String)] = []
        for line in raw.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            let sep: String? = trimmed.contains("=") ? "=" : (trimmed.contains("->") ? "->" : (trimmed.contains("=>") ? "=>" : nil))
            guard let sep, let range = trimmed.range(of: sep) else { continue }
            let left = trimmed[..<range.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
            let right = trimmed[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
            if !left.isEmpty && !right.isEmpty {
                pairs.append((left, right))
            }
        }
        return pairs
    }

    /// Extracts Latin/English targets from custom mappings + keywords to feed into TinyASR's native acoustic context biasing.
    public static func extractContextBiasingTitle(keywords: String, customMappingsRaw: String) -> String {
        var tokens: [String] = []
        let kw = keywords.trimmingCharacters(in: .whitespacesAndNewlines)
        if !kw.isEmpty {
            tokens.append(kw.replacingOccurrences(of: ",", with: " "))
        }
        for pair in parseCustomMappings(customMappingsRaw) {
            tokens.append(pair.target)
        }
        return tokens.joined(separator: " ")
    }

    // MARK: - Layer 2: Acoustic Dual-Model Word Alignment (FA + EN)

    /// Merges English words decoded by `en-ru-uk.tzf` into `fa.tzf` timed words whenever:
    /// - `fa.tzf` produced a misspelled Latin word that overlaps a clean English word, OR
    /// - `fa.tzf` transliterated an English loanword into Persian script whose phonetic consonant skeleton matches
    ///   the time-aligned English word from `en-ru-uk.tzf` (and is NOT a protected native Persian word).
    public static func mergeAcousticEnglish(
        faWords: [TimedWord],
        enWords: [TimedWord],
        customMappingsRaw: String = ""
    ) -> [TimedWord] {
        guard !faWords.isEmpty else { return faWords }
        if enWords.isEmpty {
            return applyGlossaryToWords(faWords, customMappingsRaw: customMappingsRaw)
        }

        // First run glossary pass on multi-word phrases & known loanwords so e.g. "سرچ کنسول" -> "Search Console" immediately
        var words = applyGlossaryToWords(faWords, customMappingsRaw: customMappingsRaw)

        let spellChecker = NSSpellChecker.shared

        for i in words.indices {
            let w = words[i]
            if w.text == "\n" || w.text == "\n\n" { continue }

            let (leadPunct, core, trailPunct) = splitPunctuation(w.text)
            guard core.count >= 3 else { continue }

            // Find best time-overlapping English word(s)
            let candidates = overlappingEnglishWords(for: w, in: enWords)
            guard !candidates.isEmpty else { continue }

            // Case A: fa.tzf already wrote Latin, possibly with a typo (e.g. "goodle", "blass", "consol")
            if isMostlyLatin(core) {
                if isValidEnglishWord(core, checker: spellChecker) { continue }
                if let best = candidates.first {
                    let (_, enCore, _) = splitPunctuation(best.text)
                    if enCore.count >= 3 && isMostlyLatin(enCore) {
                        let sim = normalizedSimilarity(englishSkeleton(core), englishSkeleton(enCore))
                        let charSim = normalizedSimilarity(core.lowercased(), enCore.lowercased())
                        if sim >= 0.72 || charSim >= 0.65 {
                            words[i] = TimedWord(
                                id: w.id,
                                text: leadPunct + enCore + trailPunct,
                                start: w.start,
                                end: w.end,
                                join: w.join
                            )
                        }
                    }
                }
                continue
            }

            // Case B: fa.tzf wrote Persian script — check if it's actually a spoken English word
            guard isMostlyPersian(core) else { continue }
            guard !isProtectedPersianWord(core) else { continue }

            let faSkel = persianSkeleton(core)
            guard faSkel.count >= 3 else { continue }

            // Try matching against single overlapping English word (or pair of short English words)
            var bestMatch: (text: String, score: Double)? = nil
            for cand in candidates {
                let (_, enCore, _) = splitPunctuation(cand.text)
                guard enCore.count >= 3, isMostlyLatin(enCore) else { continue }
                let enSkel = englishSkeleton(enCore)
                guard enSkel.count >= 3 else { continue }

                let sim = normalizedSimilarity(faSkel, enSkel)
                let isRealEnglish = isValidEnglishWord(enCore, checker: spellChecker)
                let threshold = isRealEnglish ? 0.78 : 0.88

                if sim >= threshold {
                    let overlap = timeOverlapRatio(aStart: w.start, aEnd: w.end, bStart: cand.start, bEnd: cand.end)
                    if overlap >= 0.30 {
                        let score = sim * 0.75 + overlap * 0.25
                        if bestMatch == nil || score > bestMatch!.score {
                            bestMatch = (enCore, score)
                        }
                    }
                }
            }

            if let match = bestMatch {
                // Keep lowercase mid-sentence unless it's a proper noun/acronym already capitalized
                let replacement = normalizeEnglishCasing(match.text, isSentenceStart: i == 0)
                words[i] = TimedWord(
                    id: w.id,
                    text: leadPunct + replacement + trailPunct,
                    start: w.start,
                    end: w.end,
                    join: w.join
                )
            }
        }

        return words
    }

    // MARK: - Layer 3: Live & Final Glossary Replacement (Multi-word + Single-word)

    /// Fast text-level replacement suitable for live streaming preview & post-processing.
    public static func applyGlossaryToText(_ text: String, customMappingsRaw: String = "") -> String {
        guard !text.isEmpty else { return text }
        var result = text

        // 1. User custom pairs first (longest first so multi-word phrases win)
        let custom = parseCustomMappings(customMappingsRaw).sorted { $0.source.count > $1.source.count }
        for pair in custom {
            result = replacePersianPhrase(in: result, phrase: pair.source, replacement: pair.target)
        }

        // 2. Built-in multi-word phrases (longest first)
        for pair in multiWordGlossary {
            if result.contains(pair.0) || result.contains(pair.0.replacingOccurrences(of: " ", with: "\u{200C}")) {
                result = replacePersianPhrase(in: result, phrase: pair.0, replacement: pair.1)
            }
        }

        // 3. Built-in single-word technical/SEO/dev loanwords (exact word boundary match)
        for pair in singleWordGlossary {
            if result.contains(pair.0) {
                result = replacePersianPhrase(in: result, phrase: pair.0, replacement: pair.1)
            }
        }

        return result
    }

    private static func applyGlossaryToWords(_ words: [TimedWord], customMappingsRaw: String) -> [TimedWord] {
        var result = words
        let custom = parseCustomMappings(customMappingsRaw)
        let allMulti: [(String, String)] = custom.filter { $0.source.contains(" ") || $0.source.contains("\u{200C}") } + multiWordGlossary
        let allSingle: [String: String] = {
            var dict = Dictionary(uniqueKeysWithValues: singleWordGlossary)
            for pair in custom where !pair.source.contains(" ") {
                dict[normalizePersian(pair.source)] = pair.target
            }
            return dict
        }()

        // Multi-word sliding window (up to 3 words)
        var i = 0
        while i < result.count {
            var matchedLen = 0
            var matchedReplacement = ""

            for span in stride(from: min(3, result.count - i), through: 2, by: -1) {
                let slice = result[i..<(i + span)]
                if slice.contains(where: { $0.text == "\n" || $0.text == "\n\n" }) { continue }
                let joined = slice.map { splitPunctuation($0.text).1 }.joined(separator: " ")
                let normJoined = normalizePersian(joined)
                if let hit = allMulti.first(where: { normalizePersian($0.0) == normJoined }) {
                    matchedLen = span
                    matchedReplacement = hit.1
                    break
                }
            }

            if matchedLen >= 2 {
                let first = result[i]
                let last = result[i + matchedLen - 1]
                let lead = splitPunctuation(first.text).0
                let trail = splitPunctuation(last.text).2
                let merged = TimedWord(
                    id: first.id,
                    text: lead + matchedReplacement + trail,
                    start: first.start,
                    end: last.end,
                    join: first.join
                )
                result.replaceSubrange(i..<(i + matchedLen), with: [merged])
                i += 1
                continue
            }

            // Single word check
            let w = result[i]
            let (lead, core, trail) = splitPunctuation(w.text)
            let norm = normalizePersian(core)
            if let rep = allSingle[norm] {
                result[i] = TimedWord(id: w.id, text: lead + rep + trail, start: w.start, end: w.end, join: w.join)
            }
            i += 1
        }
        return result
    }

    // MARK: - Phonetic Skeleton Engine (Persian <-> English)

    public static func persianSkeleton(_ word: String) -> String {
        let norm = normalizePersian(word)
        var out = ""
        let chars = Array(norm)
        for (idx, ch) in chars.enumerated() {
            switch ch {
            case "ب": out.append("b")
            case "پ": out.append("p")
            case "ت", "ط": out.append("t")
            case "ث", "س", "ص": out.append("s")
            case "ج": out.append("j")
            case "چ": out.append("c") // ch
            case "ح", "ه":
                // Ignore final silent ه (like کلمه -> klm, کنسوله)
                if idx < chars.count - 1 { out.append("h") }
            case "خ": out.append("k")
            case "د": out.append("d")
            case "ذ", "ز", "ض", "ظ": out.append("z")
            case "ر": out.append("r")
            case "ژ": out.append("z")
            case "ش": out.append("x") // sh
            case "ف": out.append("f")
            case "ق", "غ", "گ": out.append("g")
            case "ک": out.append("k")
            case "ل": out.append("l")
            case "م": out.append("m")
            case "ن": out.append("n")
            case "و":
                // و at word start acts as v/w; mid-word is often vowel 'o'/'u' unless preceded by consonant+vowel
                if idx == 0 { out.append("v") }
            case "ی":
                if idx == 0 { out.append("y") }
            default:
                break // vowels ا, آ, ع, ء, ZWNJ omitted in consonant skeleton
            }
        }
        return collapseRepeats(out)
    }

    public static func englishSkeleton(_ word: String) -> String {
        let lower = word.lowercased()
        let chars = Array(lower)
        var out = ""
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            let next: Character? = (i + 1 < chars.count) ? chars[i + 1] : nil

            if ch == "s" && next == "h" { out.append("x"); i += 2; continue }
            if ch == "c" && next == "h" { out.append("c"); i += 2; continue }
            if ch == "p" && next == "h" { out.append("f"); i += 2; continue }
            if ch == "t" && next == "h" { out.append("t"); i += 2; continue }
            if ch == "c" && next == "k" { out.append("k"); i += 2; continue }
            if ch == "t" && next == "i" && i + 2 < chars.count && chars[i + 2] == "o" {
                out.append("x"); i += 2; continue // -tion -> shn
            }

            switch ch {
            case "b": out.append("b")
            case "p": out.append("p")
            case "t": out.append("t")
            case "d": out.append("d")
            case "f": out.append("f")
            case "v", "w": if i == 0 || ch == "v" { out.append("v") }
            case "s": out.append("s")
            case "z": out.append("z")
            case "j": out.append("j")
            case "k", "q": out.append("k")
            case "c":
                if let next, "eiy".contains(next) { out.append("s") } else { out.append("k") }
            case "g":
                if let next, "ei".contains(next) { out.append("j") } else { out.append("g") }
            case "x": out.append("ks")
            case "l": out.append("l")
            case "m": out.append("m")
            case "n": out.append("n")
            case "r": out.append("r")
            case "h": if i == 0 { out.append("h") }
            case "y": if i == 0 { out.append("y") }
            default: break // vowels a, e, i, o, u
            }
            i += 1
        }
        return collapseRepeats(out)
    }

    private static func collapseRepeats(_ s: String) -> String {
        var out = ""
        var prev: Character?
        for c in s {
            if c != prev { out.append(c); prev = c }
        }
        return out
    }

    private static func normalizedSimilarity(_ a: String, _ b: String) -> Double {
        if a == b { return 1.0 }
        let aArr = Array(a), bArr = Array(b)
        let m = aArr.count, n = bArr.count
        let maxLen = max(m, n)
        if maxLen == 0 { return 1.0 }
        var prev = Array(0...n)
        var curr = Array(repeating: 0, count: n + 1)
        for i in 1...m {
            curr[0] = i
            for j in 1...n {
                let cost = (aArr[i - 1] == bArr[j - 1]) ? 0 : 1
                curr[j] = min(prev[j] + 1, curr[j - 1] + 1, prev[j - 1] + cost)
            }
            swap(&prev, &curr)
        }
        return 1.0 - Double(prev[n]) / Double(maxLen)
    }

    // MARK: - Helpers

    private static func overlappingEnglishWords(for faWord: TimedWord, in enWords: [TimedWord]) -> [TimedWord] {
        let pad = 0.14
        return enWords.filter { en in
            en.end >= faWord.start - pad && en.start <= faWord.end + pad
        }.sorted { a, b in
            timeOverlapRatio(aStart: faWord.start, aEnd: faWord.end, bStart: a.start, bEnd: a.end) >
            timeOverlapRatio(aStart: faWord.start, aEnd: faWord.end, bStart: b.start, bEnd: b.end)
        }
    }

    private static func timeOverlapRatio(aStart: Double, aEnd: Double, bStart: Double, bEnd: Double) -> Double {
        let inter = max(0, min(aEnd, bEnd) - max(aStart, bStart))
        let dur = max(0.05, min(aEnd - aStart, bEnd - bStart))
        return min(1.0, inter / dur)
    }

    private static func isValidEnglishWord(_ word: String, checker: NSSpellChecker) -> Bool {
        let range = checker.checkSpelling(of: word, startingAt: 0, language: "en_US", wrap: false, inSpellDocumentWithTag: 0, wordCount: nil)
        return range.location == NSNotFound
    }

    private static func normalizeEnglishCasing(_ word: String, isSentenceStart: Bool) -> String {
        if word.allSatisfy({ $0.isUppercase }) && word.count <= 5 { return word }
        if isSentenceStart { return word }
        // Keep known brand/proper capitalization if it has internal uppercase (e.g. GitHub, macOS, ChatGPT)
        if word.dropFirst().contains(where: { $0.isUppercase }) { return word }
        return word
    }

    private static func splitPunctuation(_ token: String) -> (String, String, String) {
        let punct = CharacterSet.punctuationCharacters.union(.symbols)
        var scalars = Array(token.unicodeScalars)
        var lead = ""
        while let first = scalars.first, punct.contains(first) {
            lead.unicodeScalars.append(first)
            scalars.removeFirst()
        }
        var trail = ""
        while let last = scalars.last, punct.contains(last) {
            trail.unicodeScalars.insert(last, at: trail.unicodeScalars.startIndex)
            scalars.removeLast()
        }
        return (lead, String(String.UnicodeScalarView(scalars)), trail)
    }

    private static func isMostlyLatin(_ s: String) -> Bool {
        var latin = 0, other = 0
        for sc in s.unicodeScalars {
            if (0x0041...0x007A).contains(sc.value) { latin += 1 }
            else if CharacterSet.letters.contains(sc) { other += 1 }
        }
        return latin > 0 && latin >= other
    }

    private static func isMostlyPersian(_ s: String) -> Bool {
        var fa = 0, other = 0
        for sc in s.unicodeScalars {
            if (0x0600...0x06FF).contains(sc.value) { fa += 1 }
            else if CharacterSet.letters.contains(sc) { other += 1 }
        }
        return fa > 0 && fa >= other
    }

    private static func normalizePersian(_ s: String) -> String {
        s.replacingOccurrences(of: "ي", with: "ی")
            .replacingOccurrences(of: "ك", with: "ک")
            .replacingOccurrences(of: "\u{200C}", with: " ")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func replacePersianPhrase(in text: String, phrase: String, replacement: String) -> String {
        // Match both space and ZWNJ variants of multi-word Persian phrases, bounded by non-letters
        let escaped = NSRegularExpression.escapedPattern(for: phrase)
            .replacingOccurrences(of: "\\ ", with: "[\\s\\u200C]+")
            .replacingOccurrences(of: "\u{200C}", with: "[\\s\\u200C]+")
        let pattern = "(?<![\\p{L}\\p{N}])\(escaped)(?![\\p{L}\\p{N}])"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: NSRegularExpression.escapedTemplate(for: replacement))
    }

    private static func isProtectedPersianWord(_ word: String) -> Bool {
        let norm = word.replacingOccurrences(of: "ي", with: "ی").replacingOccurrences(of: "ك", with: "ک")
        if norm.hasPrefix("می\u{200C}") || norm.hasPrefix("نمی\u{200C}") { return true }
        if protectedPersianWords.contains(norm) { return true }
        return false
    }

    // MARK: - Curated Multi-word Persian -> English Technical / SEO / Dev / AI Glossary

    private static let multiWordGlossary: [(String, String)] = [
        ("گوگل سرچ کنسول", "Google Search Console"),
        ("گوگل تگ منیجر", "Google Tag Manager"),
        ("چت جی پی تی", "ChatGPT"),
        ("سرچ کنسول", "Search Console"),
        ("گوگل آنالیتیکس", "Google Analytics"),
        ("گوگل ادز", "Google Ads"),
        ("گوگل درایو", "Google Drive"),
        ("گوگل داکس", "Google Docs"),
        ("گوگل شیت", "Google Sheets"),
        ("گوگل کلندر", "Google Calendar"),
        ("گوگل مپ", "Google Maps"),
        ("گوگل کروم", "Google Chrome"),
        ("گوگل کلود", "Google Cloud"),
        ("اپل سیلیکون", "Apple Silicon"),
        ("لیکوئید گلس", "Liquid Glass"),
        ("دیزاین سیستم", "Design System"),
        ("تگ منیجر", "Tag Manager"),
        ("اپ استور", "App Store"),
        ("پلی استور", "Play Store"),
        ("پول ریکوئست", "Pull Request"),
        ("کد ریویو", "Code Review"),
        ("لندینگ پیج", "Landing Page"),
        ("فرانت اند", "Frontend"),
        ("بک اند", "Backend"),
        ("فول استک", "Full-Stack"),
        ("وی اس کد", "VS Code"),
        ("نکست جی اس", "Next.js"),
        ("نود جی اس", "Node.js"),
        ("ری اکت", "React"),
        ("ای پی آی", "API"),
        ("اس ای او", "SEO"),
        ("یو آی", "UI"),
        ("یو ایکس", "UX"),
        ("گیت هاب", "GitHub"),
        ("گیت لب", "GitLab"),
        ("مک بوک", "MacBook"),
        ("مک اواس", "macOS"),
        ("آی اواس", "iOS"),
        ("آیفون", "iPhone"),
        ("آیپد", "iPad"),
        ("سوییفت یوآی", "SwiftUI"),
        ("اوپن ای آی", "OpenAI"),
        ("ماشین لرنینگ", "Machine Learning"),
        ("دیپ لرنینگ", "Deep Learning"),
        ("لارج لنگویج مدل", "LLM"),
        ("کلاود فلیر", "Cloudflare"),
        ("کلاد فلیر", "Cloudflare"),
        ("کلاد فلر", "Cloudflare"),
        ("اکس کد", "Xcode"),
        ("دیتا بیس", "database"),
        ("بک آپ", "backup"),
        ("بک لینک", "backlink"),
        ("سایت مپ", "sitemap"),
        ("کیورد ریسرچ", "keyword research"),
        ("سرچ انجین", "search engine"),
        ("ارگانیک ترافیک", "organic traffic"),
        ("بونس ریت", "bounce rate"),
        ("کانورژن ریت", "conversion rate"),
        ("یوزر اکسپرینس", "user experience"),
        ("یوزر اینترفیس", "user interface"),
        ("پروداکت منیجر", "Product Manager"),
        ("پراجکت منیجر", "Project Manager"),
        ("اسپرینت پلنینگ", "sprint planning"),
        ("دیلی استندآپ", "daily standup"),
        ("پوش نوتیفیکیشن", "push notification"),
        ("دارک مود", "Dark Mode"),
        ("لایت مود", "Light Mode"),
        ("اسکرین شات", "screenshot"),
        ("دیتا ساینس", "Data Science"),
        ("ای کامرس", "e-commerce"),
        ("سوشیال مدیا", "social media"),
        ("کانتنت مارکتینگ", "content marketing"),
        ("دیجیتال مارکتینگ", "digital marketing"),
        ("ایمیل مارکتینگ", "email marketing"),
        ("کلیک ترو ریت", "CTR"),
        ("وب هوک", "webhook"),
        ("میکروسرویس", "microservice"),
        ("کانتینر", "container"),
        ("فریم ورک", "framework"),
        ("لایبرری", "library"),
        ("پکیج منیجر", "package manager"),
        ("ورژن کنترل", "version control"),
        ("کامیت", "commit"),
        ("مرج", "merge")
    ]

    private static let singleWordGlossary: [(String, String)] = [
        ("گیت‌هاب", "GitHub"),
        ("گیت‌لب", "GitLab"),
        ("کلادفلر", "Cloudflare"),
        ("فایربیس", "Firebase"),
        ("سوپابیس", "Supabase"),
        ("ورسِل", "Vercel"),
        ("ورسل", "Vercel"),
        ("داکر", "Docker"),
        ("کوبرنتیز", "Kubernetes"),
        ("پایتون", "Python"),
        ("جاوااسکریپت", "JavaScript"),
        ("تایپ‌اسکریپت", "TypeScript"),
        ("تایپاسکریپت", "TypeScript"),
        ("ری‌اکت", "React"),
        ("فلاتر", "Flutter"),
        ("سوییفت", "Swift"),
        ("سوییفت‌یوآی", "SwiftUI"),
        ("اکس‌کد", "Xcode"),
        ("مک‌اواس", "macOS"),
        ("آی‌اواس", "iOS"),
        ("فیگما", "Figma"),
        ("دریبل", "Dribbble"),
        ("نوشن", "Notion"),
        ("اسلک", "Slack"),
        ("دیسکورد", "Discord"),
        ("لینکدین", "LinkedIn"),
        ("یوتیوب", "YouTube"),
        ("اینستاگرام", "Instagram"),
        ("تلگرام", "Telegram"),
        ("واتساپ", "WhatsApp"),
        ("جمنای", "Gemini"),
        ("چت‌جی‌پی‌تی", "ChatGPT"),
        ("اوپن‌ای‌آی", "OpenAI"),
        ("آنالیتیکس", "Analytics"),
        ("کنسول", "console"),
        ("داشبورد", "dashboard"),
        ("دیتابیس", "database"),
        ("فرانت‌اند", "Frontend"),
        ("بک‌اند", "Backend"),
        ("فول‌استک", "Full-Stack"),
        ("ای‌پی‌آی", "API"),
        ("اس‌اس‌ال", "SSL"),
        ("سی‌دی‌ان", "CDN"),
        ("دی‌ان‌اس", "DNS"),
        ("اچ‌تی‌ام‌ال", "HTML"),
        ("سی‌اس‌اس", "CSS"),
        ("اس‌کیوال", "SQL"),
        ("جیسون", "JSON"),
        ("سایت‌مپ", "sitemap"),
        ("بک‌لینک", "backlink"),
        ("ایمپرشن", "impression"),
        ("کنونیکال", "canonical"),
        ("ریدایرکت", "redirect"),
        ("اسکیما", "schema"),
        ("دیپلوی", "deploy"),
        ("بک‌آپ", "backup"),
        ("ریپوزیتوری", "repository"),
        ("کامپوننت", "component"),
        ("پرامپت", "prompt"),
        ("ترمینال", "terminal"),
        ("اسکریپت", "script"),
        ("پلاگین", "plugin"),
        ("افزونه", "افزونه"),
        ("ویجت", "widget"),
        ("اپلیکیشن", "application"),
        ("نوتیفیکیشن", "notification"),
        ("لینوکس", "Linux"),
        ("ویندوز", "Windows"),
        ("اندروید", "Android"),
        ("مک‌بوک", "MacBook"),
        ("تینی‌ای‌اس‌آر", "TinyASR")
    ].filter { $0.0 != $0.1 }

    // MARK: - Core Protected Native Persian Words (Never Turned Into English by Acoustic Rescue)

    private static let protectedPersianWords: Set<String> = [
        "امروز", "فردا", "دیروز", "الان", "همیشه", "هرگز", "هنوز", "دیگر", "دیگه", "فقط", "خیلی", "کمی", "بیشتر", "کمتر",
        "بررسی", "کنم", "کنی", "کند", "کنیم", "کنید", "کنند", "کردم", "کردی", "کرد", "کردیم", "کردید", "کردند",
        "شدم", "شدی", "شد", "شدیم", "شدید", "شدند", "بشم", "بشی", "بشه", "باشم", "باشی", "باشه", "باشیم", "باشید", "باشند",
        "هستم", "هستی", "هست", "است", "هستیم", "هستید", "هستند", "نیست", "نیستم", "بود", "بودم", "بودی", "بودیم", "بودند",
        "دارم", "داری", "دارد", "داره", "داریم", "دارید", "دارند", "ندارم", "نداره", "نداریم",
        "خوام", "میخوام", "میخواهم", "خواستم", "بگم", "گفتم", "گفت", "ببینم", "دیدم", "دید", "بریم", "رفتم", "رفت",
        "سلام", "خداحافظ", "ممنون", "متشکرم", "لطفا", "لطفاً", "خواهش", "ببخشید", "چطور", "چطوری", "چرا", "کجا", "کی", "چند",
        "خوب", "خوبه", "عالی", "بد", "بزرگ", "کوچک", "جدید", "قدیمی", "سریع", "ساده", "سخت", "راحت", "مهم", "اصلی", "دقیق",
        "برای", "درباره", "بدون", "مثل", "مانند", "چون", "اگر", "اگه", "وقتی", "ولی", "اما", "یا", "هم", "پس", "یعنی", "البته",
        "این", "آن", "اون", "اینجا", "آنجا", "اونجا", "همه", "هیچ", "بعضی", "چیز", "چیزی", "کسی", "خودم", "خودت", "خودش",
        "یکی", "دوتا", "سوم", "اول", "دوم", "آخر", "بعد", "قبل", "روی", "توی", "زیر", "کنار", "بین", "داخل", "بیرون", "بالا", "پایین",
        "کار", "زمان", "وقت", "روز", "شب", "صبح", "عصر", "هفته", "ماه", "سال", "ساعت", "دقیقه", "ثانیه",
        "متن", "صدا", "حرف", "کلمه", "جمله", "زبان", "فارسی", "انگلیسی", "نوشته", "صفحه", "بخش", "قسمت", "موضوع", "نکته",
        "برنامه", "سیستم", "سایت", "کاربر", "مشتری", "تیم", "پروژه", "گزارش", "نتیجه", "تغییر", "اضافه", "حذف", "ویرایش",
        "درست", "غلط", "کامل", "کلا", "کلاً", "اصلا", "اصلاً", "واقعا", "واقعاً", "حتما", "حتماً", "شاید", "احتمالا", "احتمالاً",
        "بله", "آره", "نه", "خیر", "باشه", "اوکی", "درسته", "معلومه", "مشکل", "راه", "حل", "سوال", "سؤال", "جواب", "پاسخ",
        "تهران", "ایران", "خانه", "خونه", "شرکت", "دفتر", "جلسه", "تماس", "پیام", "عکس", "فیلم", "ویدیو", "فایل"
    ]
}
