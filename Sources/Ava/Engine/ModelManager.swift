import Foundation
import Combine

// MARK: - Language & Model Catalog for Telegram TinyASR (75 Languages)

public struct ASRLanguage: Identifiable, Hashable, Codable, Sendable {
    public let id: String        // tinyasr language code, e.g. "fa", "en", "ar-EG"
    public let name: String      // English name
    public let nativeName: String
    public let modelFile: String // e.g. "fa.tzf"
    public let isRTL: Bool

    public init(id: String, name: String, nativeName: String, modelFile: String, isRTL: Bool = false) {
        self.id = id
        self.name = name
        self.nativeName = nativeName
        self.modelFile = modelFile
        self.isRTL = isRTL
    }
}

public struct ASRModelSpec: Identifiable, Hashable, Sendable {
    public var id: String { file }
    public let file: String      // unpacked filename, e.g. "fa.tzf"
    public let title: String
    public let subtitle: String
    public let languages: [String]
    public let downloadMB: Double
    public let isFeatured: Bool

    public init(file: String, title: String, subtitle: String, languages: [String], downloadMB: Double, isFeatured: Bool = false) {
        self.file = file
        self.title = title
        self.subtitle = subtitle
        self.languages = languages
        self.downloadMB = downloadMB
        self.isFeatured = isFeatured
    }
}

public enum ModelCatalog {
    public static let vadFile = "silero_vad.onnx"
    public static let lidFile = "tinylid.bin"
    public static let paraFile = "tinypar.tpar"

    public static let primaryBaseURL = "https://raw.githubusercontent.com/dkaraush/tinyasr/HEAD/models"
    public static let fallbackBaseURL = "https://huggingface.co/TelegramMessenger/TinyASR/resolve/main/models"

    public static let models: [ASRModelSpec] = [
        ASRModelSpec(file: "fa.tzf", title: "Persian (فارسی v2)", subtitle: "ZWNJ-preserving, colloquial + English code-switching", languages: ["fa"], downloadMB: 35.8, isFeatured: true),
        ASRModelSpec(file: "en-ru-uk.tzf", title: "English, Russian, Ukrainian", subtitle: "Primary English & Slavic pack", languages: ["en", "ru", "uk"], downloadMB: 33.4, isFeatured: true),
        ASRModelSpec(file: "ar.tzf", title: "Arabic (العربية)", subtitle: "Standard + Egyptian, Levantine, Gulf & Maghrebi", languages: ["ar", "ar-EG", "ar-Levantine", "ar-Gulf"], downloadMB: 31.3, isFeatured: true),
        ASRModelSpec(file: "fr-de.tzf", title: "French & German", subtitle: "Français, Deutsch", languages: ["fr", "de"], downloadMB: 32.3, isFeatured: true),
        ASRModelSpec(file: "en-es-it-pt.tzf", title: "Spanish, Italian, Portuguese", subtitle: "Español, Italiano, Português", languages: ["es", "it", "pt"], downloadMB: 32.2, isFeatured: true),
        ASRModelSpec(file: "tr-az.tzf", title: "Turkish & Azerbaijani", subtitle: "Türkçe, Azərbaycanca", languages: ["tr", "az"], downloadMB: 31.3, isFeatured: true),
        ASRModelSpec(file: "zh.tzf", title: "Chinese (中文)", subtitle: "Simplified & Traditional", languages: ["zh-Hans", "zh-Hant"], downloadMB: 37.2),
        ASRModelSpec(file: "ja.tzf", title: "Japanese (日本語)", subtitle: "Standard, Hiragana, Katakana", languages: ["ja", "ja-Hira", "ja-Kana"], downloadMB: 38.8),
        ASRModelSpec(file: "ko.tzf", title: "Korean (한국어)", subtitle: "한국어", languages: ["ko"], downloadMB: 37.8),
        ASRModelSpec(file: "hi-mr-ur.tzf", title: "Hindi, Marathi, Urdu", subtitle: "हिन्दी, मराठी, اردو", languages: ["hi", "mr", "ur"], downloadMB: 31.8),
        ASRModelSpec(file: "nl-sv-no-da-is-af.tzf", title: "Nordic & Dutch", subtitle: "Dutch, Swedish, Norwegian, Danish, Icelandic, Afrikaans", languages: ["nl", "sv", "no", "da", "is", "af"], downloadMB: 38.3),
        ASRModelSpec(file: "pl-cs-sk.tzf", title: "Polish, Czech, Slovak", subtitle: "Polski, Čeština, Slovenčina", languages: ["pl", "cs", "sk"], downloadMB: 31.8),
        ASRModelSpec(file: "bg-sr-hr-bs-sl-mk.tzf", title: "South Slavic", subtitle: "Bulgarian, Serbian, Croatian, Bosnian, Slovenian, Macedonian", languages: ["bg", "sr", "hr", "bs", "sl", "mk"], downloadMB: 36.8),
        ASRModelSpec(file: "id-ms.tzf", title: "Indonesian & Malay", subtitle: "Bahasa Indonesia, Bahasa Melayu", languages: ["id", "ms"], downloadMB: 31.3),
        ASRModelSpec(file: "vi.tzf", title: "Vietnamese", subtitle: "Tiếng Việt", languages: ["vi"], downloadMB: 36.8),
        ASRModelSpec(file: "th-lo.tzf", title: "Thai & Lao", subtitle: "ไทย, ລາວ", languages: ["th", "lo"], downloadMB: 36.8),
        ASRModelSpec(file: "he.tzf", title: "Hebrew (עברית)", subtitle: "עברית", languages: ["he"], downloadMB: 37.8),
        ASRModelSpec(file: "ku.tzf", title: "Kurdish (کوردی)", subtitle: "Kurmanji & Sorani", languages: ["ku-Sorani", "ku-Kurmanji"], downloadMB: 36.8),
        ASRModelSpec(file: "uz.tzf", title: "Uzbek", subtitle: "Latin, Mixed, Cyrillic", languages: ["uz-Latn", "uz-Cyrl"], downloadMB: 34.2),
        ASRModelSpec(file: "el.tzf", title: "Greek", subtitle: "Ελληνικά", languages: ["el"], downloadMB: 35.8),
        ASRModelSpec(file: "hu-fi-et.tzf", title: "Hungarian, Finnish, Estonian", subtitle: "Magyar, Suomi, Eesti", languages: ["hu", "fi", "et"], downloadMB: 37.8),
        ASRModelSpec(file: "ro-sq.tzf", title: "Romanian & Albanian", subtitle: "Română, Shqip", languages: ["ro", "sq"], downloadMB: 36.8),
        ASRModelSpec(file: "ka-hy.tzf", title: "Georgian & Armenian", subtitle: "ქართული, Հայերեն", languages: ["ka", "hy"], downloadMB: 36.8),
        ASRModelSpec(file: "kk-ky.tzf", title: "Kazakh & Kyrgyz", subtitle: "Қазақша, Кыргызча", languages: ["kk", "ky"], downloadMB: 37.8),
        ASRModelSpec(file: "tg.tzf", title: "Tajik", subtitle: "Тоҷикӣ", languages: ["tg"], downloadMB: 36.7),
        ASRModelSpec(file: "tk.tzf", title: "Turkmen", subtitle: "Türkmençe", languages: ["tk"], downloadMB: 36.8),
        ASRModelSpec(file: "yue.tzf", title: "Cantonese", subtitle: "粵語", languages: ["yue"], downloadMB: 39.7),
        ASRModelSpec(file: "bn.tzf", title: "Bengali", subtitle: "বাংলা", languages: ["bn"], downloadMB: 35.8),
        ASRModelSpec(file: "ta-te-kn-ml.tzf", title: "Dravidian", subtitle: "Tamil, Telugu, Kannada, Malayalam", languages: ["ta", "te", "kn", "ml"], downloadMB: 38.7),
        ASRModelSpec(file: "gu-bn-pa-si-or-as.tzf", title: "South Asian", subtitle: "Gujarati, Bengali, Punjabi, Sinhala, Odia, Assamese", languages: ["gu", "pa", "si", "or", "as"], downloadMB: 38.3),
        ASRModelSpec(file: "lt-lv.tzf", title: "Lithuanian & Latvian", subtitle: "Lietuvių, Latviešu", languages: ["lt", "lv"], downloadMB: 36.8),
        ASRModelSpec(file: "be.tzf", title: "Belarusian", subtitle: "Беларуская", languages: ["be"], downloadMB: 36.8),
        ASRModelSpec(file: "tt-ba.tzf", title: "Tatar & Bashkir", subtitle: "Татарча, Башҡортса", languages: ["tt", "ba"], downloadMB: 37.8),
        ASRModelSpec(file: "mn.tzf", title: "Mongolian", subtitle: "Монгол", languages: ["mn"], downloadMB: 36.7),
        ASRModelSpec(file: "my.tzf", title: "Burmese", subtitle: "မြန်မာ", languages: ["my"], downloadMB: 35.8),
        ASRModelSpec(file: "en-km.tzf", title: "Khmer", subtitle: "ភាសាខ្មែរ", languages: ["km"], downloadMB: 30.1),
        ASRModelSpec(file: "am.tzf", title: "Amharic", subtitle: "አማርኛ", languages: ["am"], downloadMB: 36.7),
    ]

    public static let languageDisplay: [String: (name: String, native: String, rtl: Bool)] = [
        "fa": ("Persian", "فارسی", true),
        "en": ("English", "English", false),
        "ru": ("Russian", "Русский", false),
        "uk": ("Ukrainian", "Українська", false),
        "ar": ("Arabic", "العربية", true),
        "ar-EG": ("Arabic (Egyptian)", "عربي مصري", true),
        "ar-Levantine": ("Arabic (Levantine)", "عربي شامي", true),
        "ar-Gulf": ("Arabic (Gulf)", "عربي خليجي", true),
        "fr": ("French", "Français", false),
        "de": ("German", "Deutsch", false),
        "es": ("Spanish", "Español", false),
        "it": ("Italian", "Italiano", false),
        "pt": ("Portuguese", "Português", false),
        "tr": ("Turkish", "Türkçe", false),
        "az": ("Azerbaijani", "Azərbaycanca", false),
        "zh-Hans": ("Chinese (Simplified)", "简体中文", false),
        "zh-Hant": ("Chinese (Traditional)", "繁體中文", false),
        "ja": ("Japanese", "日本語", false),
        "ja-Hira": ("Japanese (Hiragana)", "ひらがな", false),
        "ja-Kana": ("Japanese (Katakana)", "カタカナ", false),
        "ko": ("Korean", "한국어", false),
        "hi": ("Hindi", "हिन्दी", false),
        "mr": ("Marathi", "मराठी", false),
        "ur": ("Urdu", "اردو", true),
        "he": ("Hebrew", "עברית", true),
        "ku-Sorani": ("Kurdish (Sorani)", "کوردی سۆرانی", true),
        "ku-Kurmanji": ("Kurdish (Kurmanji)", "Kurmancî", false),
        "nl": ("Dutch", "Nederlands", false),
        "sv": ("Swedish", "Svenska", false),
        "no": ("Norwegian", "Norsk", false),
        "da": ("Danish", "Dansk", false),
        "is": ("Icelandic", "Íslenska", false),
        "af": ("Afrikaans", "Afrikaans", false),
        "pl": ("Polish", "Polski", false),
        "cs": ("Czech", "Čeština", false),
        "sk": ("Slovak", "Slovenčina", false),
        "id": ("Indonesian", "Bahasa Indonesia", false),
        "ms": ("Malay", "Bahasa Melayu", false),
        "vi": ("Vietnamese", "Tiếng Việt", false),
        "th": ("Thai", "ไทย", false),
        "lo": ("Lao", "ລາວ", false),
        "el": ("Greek", "Ελληνικά", false),
        "hu": ("Hungarian", "Magyar", false),
        "fi": ("Finnish", "Suomi", false),
        "et": ("Estonian", "Eesti", false),
        "ro": ("Romanian", "Română", false),
        "sq": ("Albanian", "Shqip", false),
        "ka": ("Georgian", "ქართული", false),
        "hy": ("Armenian", "Հայերեն", false),
        "kk": ("Kazakh", "Қазақша", false),
        "ky": ("Kyrgyz", "Кыргызча", false),
        "tg": ("Tajik", "Тоҷикӣ", false),
        "tk": ("Turkmen", "Türkmençe", false),
        "uz-Latn": ("Uzbek (Latin)", "Oʻzbek", false),
        "uz-Cyrl": ("Uzbek (Cyrillic)", "Ўзбек", false),
        "yue": ("Cantonese", "粵語", false),
        "bn": ("Bengali", "বাংলা", false),
        "ta": ("Tamil", "தமிழ்", false),
        "te": ("Telugu", "తెలుగు", false),
        "kn": ("Kannada", "ಕನ್ನಡ", false),
        "ml": ("Malayalam", "മലയാളം", false),
        "gu": ("Gujarati", "ગુજરાતી", false),
        "pa": ("Punjabi", "ਪੰਜਾਬੀ", false),
        "si": ("Sinhala", "සිංහල", false),
        "or": ("Odia", "ଓଡ଼ିଆ", false),
        "as": ("Assamese", "অসমীয়া", false),
        "bg": ("Bulgarian", "Български", false),
        "sr": ("Serbian", "Српски", false),
        "hr": ("Croatian", "Hrvatski", false),
        "bs": ("Bosnian", "Bosanski", false),
        "sl": ("Slovenian", "Slovenščina", false),
        "mk": ("Macedonian", "Македонски", false),
        "lt": ("Lithuanian", "Lietuvių", false),
        "lv": ("Latvian", "Latviešu", false),
        "be": ("Belarusian", "Беларуская", false),
        "tt": ("Tatar", "Татарча", false),
        "ba": ("Bashkir", "Башҡортса", false),
        "mn": ("Mongolian", "Монгол", false),
        "my": ("Burmese", "မြန်မာ", false),
        "km": ("Khmer", "ភាសាខ្មែរ", false),
        "am": ("Amharic", "አማርኛ", false)
    ]

    public static func languageInfo(for code: String) -> (name: String, native: String, rtl: Bool) {
        if let info = languageDisplay[code] { return info }
        let base = code.split(separator: "-").first.map(String.init) ?? code
        if let info = languageDisplay[base] { return info }
        return (code.uppercased(), code.uppercased(), false)
    }

    public static func modelFile(forLanguage code: String) -> String? {
        let lower = code.lowercased()
        if let exact = models.first(where: { $0.languages.contains(where: { $0.lowercased() == lower }) }) {
            return exact.file
        }
        let base = lower.split(separator: "-").first.map(String.init) ?? lower
        return models.first(where: {
            $0.languages.contains(where: { $0.lowercased().split(separator: "-").first.map(String.init) == base })
        })?.file
    }
}

// MARK: - Model Manager

@MainActor
public final class ModelManager: ObservableObject {
    @Published public private(set) var installedFiles: Set<String> = []
    @Published public private(set) var downloadProgress: [String: Double] = [:]
    @Published public private(set) var downloadErrors: [String: String] = [:]
    @Published public private(set) var isEnsuringCoreFiles = false

    public let modelsDirectory: URL

    public init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        self.modelsDirectory = appSupport.appendingPathComponent("Ava/Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: modelsDirectory, withIntermediateDirectories: true)
        seedBundledModelsIfNeeded()
        refreshInstalledFiles()
    }

    /// Copies any default models bundled inside `Ava.app/Contents/Resources/Models`
    /// into the user's Application Support folder when not already present.
    private func seedBundledModelsIfNeeded() {
        guard let bundledDir = Bundle.main.resourceURL?.appendingPathComponent("Models", isDirectory: true) else {
            return
        }
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: bundledDir, includingPropertiesForKeys: [.fileSizeKey]) else {
            return
        }
        for source in entries {
            let name = source.lastPathComponent
            if name.hasPrefix(".") { continue }
            let destination = modelsDirectory.appendingPathComponent(name)
            let destSize = (try? destination.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if destSize > 1024 { continue }
            if fm.fileExists(atPath: destination.path) {
                try? fm.removeItem(at: destination)
            }
            try? fm.copyItem(at: source, to: destination)
        }
    }

    public func url(for filename: String) -> URL {
        modelsDirectory.appendingPathComponent(filename)
    }

    public func isInstalled(_ filename: String) -> Bool {
        installedFiles.contains(filename)
    }

    public var hasVAD: Bool { isInstalled(ModelCatalog.vadFile) }
    public var hasLID: Bool { isInstalled(ModelCatalog.lidFile) }
    public var hasPara: Bool { isInstalled(ModelCatalog.paraFile) }

    public var installedLanguages: [ASRLanguage] {
        var result: [ASRLanguage] = []
        var seen = Set<String>()
        for spec in ModelCatalog.models where installedFiles.contains(spec.file) {
            for code in spec.languages where !seen.contains(code) {
                seen.insert(code)
                let info = ModelCatalog.languageInfo(for: code)
                result.append(ASRLanguage(id: code, name: info.name, nativeName: info.native, modelFile: spec.file, isRTL: info.rtl))
            }
        }
        return result
    }

    public func refreshInstalledFiles() {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: modelsDirectory, includingPropertiesForKeys: [.fileSizeKey]) else {
            installedFiles = []
            return
        }
        var found = Set<String>()
        for url in entries {
            let name = url.lastPathComponent
            if name.hasPrefix(".") { continue }
            if let values = try? url.resourceValues(forKeys: [.fileSizeKey]), (values.fileSize ?? 0) > 1024 {
                found.insert(name)
            }
        }
        installedFiles = found
    }

    public func ensureCoreModels() async {
        isEnsuringCoreFiles = true
        defer { isEnsuringCoreFiles = false }

        let required = [ModelCatalog.vadFile, ModelCatalog.paraFile, ModelCatalog.lidFile]
        for file in required where !isInstalled(file) {
            try? await downloadModel(filename: file)
        }
        // If no ASR model is installed yet, download Persian v2 + English pack by default
        let hasAnyASR = ModelCatalog.models.contains { isInstalled($0.file) }
        if !hasAnyASR {
            try? await downloadModel(filename: "fa.tzf")
            try? await downloadModel(filename: "en-ru-uk.tzf")
        }
    }

    public func downloadModel(filename: String) async throws {
        if downloadProgress[filename] != nil { return }
        downloadErrors[filename] = nil
        downloadProgress[filename] = 0.02

        let primary = URL(string: "\(ModelCatalog.primaryBaseURL)/\(filename).gz")!
        let fallback = URL(string: "\(ModelCatalog.fallbackBaseURL)/\(filename).gz")!
        let destination = url(for: filename)
        let tempGz = modelsDirectory.appendingPathComponent(".\(filename).gz.part")
        let tempOut = modelsDirectory.appendingPathComponent(".\(filename).part")

        do {
            do {
                try await streamDownload(from: primary, to: tempGz, trackingKey: filename)
            } catch {
                try await streamDownload(from: fallback, to: tempGz, trackingKey: filename)
            }

            downloadProgress[filename] = 0.94
            try await Task.detached(priority: .userInitiated) {
                try Self.gunzipFile(source: tempGz, destination: tempOut)
                let fm = FileManager.default
                if fm.fileExists(atPath: destination.path) {
                    try fm.removeItem(at: destination)
                }
                try fm.moveItem(at: tempOut, to: destination)
                try? fm.removeItem(at: tempGz)
            }.value

            downloadProgress[filename] = nil
            refreshInstalledFiles()
        } catch {
            try? FileManager.default.removeItem(at: tempGz)
            try? FileManager.default.removeItem(at: tempOut)
            downloadProgress[filename] = nil
            downloadErrors[filename] = error.localizedDescription
            throw error
        }
    }

    public func deleteModel(filename: String) {
        try? FileManager.default.removeItem(at: url(for: filename))
        refreshInstalledFiles()
    }

    public func diskSizeString(for filename: String) -> String? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url(for: filename).path),
              let bytes = attrs[.size] as? Int64 else { return nil }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    // MARK: - Private Download & Gzip Unpack

    private func streamDownload(from url: URL, to destination: URL, trackingKey: String) async throws {
        let (bytes, response) = try await URLSession.shared.bytes(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw NSError(domain: "AvaModelDownload", code: 1, userInfo: [NSLocalizedDescriptionKey: "Download failed (HTTP error)"])
        }
        let expected = http.expectedContentLength
        FileManager.default.createFile(atPath: destination.path, contents: nil)
        let handle = try FileHandle(forWritingTo: destination)
        defer { try? handle.close() }

        var buffer = Data()
        buffer.reserveCapacity(128 * 1024)
        var received: Int64 = 0
        var lastUpdate = Date.distantPast

        for try await byte in bytes {
            buffer.append(byte)
            received += 1
            if buffer.count >= 65_536 {
                try handle.write(contentsOf: buffer)
                buffer.removeAll(keepingCapacity: true)
                let now = Date()
                if expected > 0 && now.timeIntervalSince(lastUpdate) >= 0.08 {
                    lastUpdate = now
                    let frac = min(0.92, Double(received) / Double(expected) * 0.92)
                    downloadProgress[trackingKey] = max(0.02, frac)
                }
            }
        }
        if !buffer.isEmpty {
            try handle.write(contentsOf: buffer)
        }
    }

    nonisolated private static func gunzipFile(source: URL, destination: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/gzip")
        process.arguments = ["-dc", source.path]

        FileManager.default.createFile(atPath: destination.path, contents: nil)
        let outHandle = try FileHandle(forWritingTo: destination)
        defer { try? outHandle.close() }

        let errPipe = Pipe()
        process.standardOutput = outHandle
        process.standardError = errPipe

        try process.run()
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            let msg = String(data: errData, encoding: .utf8) ?? "gzip decompression failed"
            throw NSError(domain: "AvaModelUnpack", code: Int(process.terminationStatus), userInfo: [NSLocalizedDescriptionKey: msg])
        }
    }
}
