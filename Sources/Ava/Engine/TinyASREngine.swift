import Foundation
import CTinyASR

// MARK: - Word & Event Models Returned by tinyasr

public struct TimedWord: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let text: String
    public let start: Double
    public let end: Double
    public let join: Bool

    public init(id: UUID = UUID(), text: String, start: Double, end: Double, join: Bool = false) {
        self.id = id
        self.text = text
        self.start = start
        self.end = end
        self.join = join
    }

    enum CodingKeys: String, CodingKey {
        case text, start, end, join
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = UUID()
        self.text = try c.decode(String.self, forKey: .text)
        self.start = (try? c.decode(Double.self, forKey: .start)) ?? 0
        self.end = (try? c.decode(Double.self, forKey: .end)) ?? 0
        self.join = (try? c.decode(Bool.self, forKey: .join)) ?? false
    }
}

public enum TranscriptFormatter {
    /// Joins tinyasr TimedWord tokens properly, respecting `join` flags, paragraph breaks (`\n`, `\n\n`),
    /// punctuation, and RTL/Persian spacing.
    public static func format(words: [TimedWord]) -> String {
        var output = ""
        var prevEndedNewline = true
        for word in words {
            let t = word.text
            if t.isEmpty { continue }
            if t == "\n" || t == "\n\n" {
                output += t
                prevEndedNewline = true
                continue
            }
            if word.join || prevEndedNewline || output.isEmpty {
                output += t
            } else {
                output += " " + t
            }
            prevEndedNewline = t.hasSuffix("\n")
        }
        return output.trimmingCharacters(in: .whitespaces)
    }

    public static func exportSRT(words: [TimedWord]) -> String {
        guard !words.isEmpty else { return "" }
        // Group words into ~8-word or sentence-ended cues
        var cues: [(start: Double, end: Double, text: String)] = []
        var bucket: [TimedWord] = []

        func flush() {
            guard let first = bucket.first, let last = bucket.last else { return }
            let txt = format(words: bucket).replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
            if !txt.isEmpty {
                cues.append((first.start, max(last.end, first.start + 0.4), txt))
            }
            bucket.removeAll()
        }

        for w in words {
            if w.text == "\n" || w.text == "\n\n" {
                flush()
                continue
            }
            bucket.append(w)
            let endsSentence = w.text.hasSuffix(".") || w.text.hasSuffix("?") || w.text.hasSuffix("!") || w.text.hasSuffix("؟") || w.text.hasSuffix("。")
            if bucket.count >= 10 || endsSentence || (bucket.last!.end - bucket.first!.start) >= 4.2 {
                flush()
            }
        }
        flush()

        return cues.enumerated().map { idx, cue in
            "\(idx + 1)\n\(srtTime(cue.start)) --> \(srtTime(cue.end))\n\(cue.text)\n"
        }.joined(separator: "\n")
    }

    private static func srtTime(_ seconds: Double) -> String {
        let totalMs = max(0, Int((seconds * 1000.0).rounded()))
        let h = totalMs / 3_600_000
        let m = (totalMs % 3_600_000) / 60_000
        let s = (totalMs % 60_000) / 1000
        let ms = totalMs % 1000
        return String(format: "%02d:%02d:%02d,%03d", h, m, s, ms)
    }
}

public struct LiveStreamSnapshot: Sendable {
    public var committedWords: [TimedWord]
    public var openWords: [TimedWord]
    public var tailWords: [TimedWord]
    public var activeLanguage: String
    public var languageConfidence: Float?
    public var endOfUtterance: Bool

    public var committedText: String { TranscriptFormatter.format(words: committedWords) }
    public var openText: String { TranscriptFormatter.format(words: openWords) }
    public var tailText: String { TranscriptFormatter.format(words: tailWords) }

    public var fullText: String {
        let all = committedWords + openWords + tailWords
        return TranscriptFormatter.format(words: all)
    }
}

public struct FileTranscriptionResult: Sendable {
    public let words: [TimedWord]
    public let text: String
    public let language: String
    public let audioDuration: Double
    public let elapsedSeconds: Double
    public var speedMultiplier: Double { elapsedSeconds > 0 ? audioDuration / elapsedSeconds : 0 }
}

// MARK: - Apple Silicon GCD Parallel Executor (matches tinyasr.h recommendation)

private struct UncheckedPointerBox: @unchecked Sendable {
    let ptr: UnsafeMutableRawPointer?
}

private func cBufferToString(_ buf: [CChar]) -> String {
    let bytes = buf.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
    return String(decoding: bytes, as: UTF8.self)
}

private func avaGCDParallelFor(
    _ user: UnsafeMutableRawPointer?,
    _ count: Int,
    _ task: (@convention(c) (UnsafeMutableRawPointer?, Int) -> Void)?,
    _ ctx: UnsafeMutableRawPointer?
) {
    guard let task, count > 0 else { return }
    let box = UncheckedPointerBox(ptr: ctx)
    DispatchQueue.concurrentPerform(iterations: count) { i in
        task(box.ptr, i)
    }
}

private func appleSiliconPerformanceCoreCount() -> UInt32 {
    var count: Int32 = 0
    var size = MemoryLayout<Int32>.size
    if sysctlbyname("hw.perflevel0.physicalcpu", &count, &size, nil, 0) == 0 && count > 0 {
        return UInt32(count)
    }
    return UInt32(max(1, min(4, ProcessInfo.processInfo.activeProcessorCount)))
}

private func monotonicClockSeconds() -> Double {
    var ts = timespec()
    clock_gettime(CLOCK_MONOTONIC, &ts)
    return Double(ts.tv_sec) + Double(ts.tv_nsec) / 1_000_000_000.0
}

// MARK: - Native TinyASR Engine (Dedicated High-QoS Thread)

public final class TinyASREngine: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.ava.tinyasr.inference", qos: .userInteractive)
    private let perfCores: UInt32 = appleSiliconPerformanceCoreCount()

    private var loadedModels: [String: OpaquePointer] = [:] // filename -> tinyasr_models*
    private var lidModel: OpaquePointer?                    // TinylidModel*
    private var activeSession: OpaquePointer?               // tinyasr_session*

    // Live session state
    private var modelsDirectory: URL?
    private var currentModelFile: String?
    private var currentLanguage: String = "fa"
    private var beamWidth: UInt32 = 4
    private var useParagrapher: Bool = true
    private var contextTitle: String = ""
    private var contextDescription: String = ""
    private var autoDetectEnabled: Bool = false
    private var autoDetectCandidates: [String] = []
    private var autoDetectResolved: Bool = false
    private var autoDetectBuffer: [Float] = []
    private var bilingualRescueEnabled: Bool = false
    private var bilingualAudioBuffer: [Float] = []
    private var customMappingsRaw: String = ""

    private var committedWords: [TimedWord] = []
    private var openWords: [TimedWord] = []
    private var tailWords: [TimedWord] = []
    private var detectedConfidence: Float?

    public init() {}

    deinit {
        queue.sync {
            if let s = activeSession { tinyasr_session_free(s); activeSession = nil }
            for (_, m) in loadedModels { tinyasr_free(m) }
            loadedModels.removeAll()
            if let l = lidModel { tinylid_free(l); lidModel = nil }
        }
    }

    public static var libraryVersion: UInt32 {
        tinyasr_version()
    }

    public func configure(modelsDirectory: URL) {
        queue.async {
            self.modelsDirectory = modelsDirectory
        }
    }

    /// Preloads a model file into memory (streaming tensor-by-tensor via tinyasr_load_file)
    public func preloadModel(filename: String, enableParagrapher: Bool = true) async throws {
        try await withCheckedThrowingContinuation { cont in
            queue.async {
                do {
                    self.useParagrapher = enableParagrapher
                    _ = try self.ensureModelLoadedLocked(filename: filename)
                    _ = self.ensureLIDLoadedLocked()
                    cont.resume()
                } catch {
                    cont.resume(throwing: error)
                }
            }
        }
    }

    /// Starts a live streaming ASR session.
    /// Pass `languageCode = nil` to enable automatic spoken language detection via `tinylid` across `candidateLanguages`.
    public func startLiveSession(
        languageCode: String?,
        fallbackLanguage: String,
        candidateLanguages: [String],
        beam: UInt32 = 4,
        enableParagrapher: Bool = true,
        bilingualEnglishRescue: Bool = false,
        contextTitle: String = "",
        contextKeywords: String = "",
        customMappingsRaw: String = ""
    ) async throws -> String {
        try await withCheckedThrowingContinuation { cont in
            queue.async {
                do {
                    self.stopSessionLocked()
                    self.useParagrapher = enableParagrapher
                    self.beamWidth = beam
                    self.bilingualRescueEnabled = bilingualEnglishRescue
                    self.customMappingsRaw = customMappingsRaw
                    self.bilingualAudioBuffer = []
                    if bilingualEnglishRescue {
                        self.bilingualAudioBuffer.reserveCapacity(16000 * 15)
                    }
                    let combinedTitle = [contextTitle, BilingualCodeSwitchProcessor.extractContextBiasingTitle(keywords: contextKeywords, customMappingsRaw: customMappingsRaw)]
                        .filter { !$0.isEmpty }
                        .joined(separator: " ")
                    self.contextTitle = combinedTitle
                    self.contextDescription = contextKeywords
                    self.committedWords = []
                    self.openWords = []
                    self.tailWords = []
                    self.detectedConfidence = nil

                    let isAuto = (languageCode == nil)
                    self.autoDetectEnabled = isAuto
                    self.autoDetectCandidates = candidateLanguages
                    self.autoDetectResolved = !isAuto
                    self.autoDetectBuffer = []
                    self.autoDetectBuffer.reserveCapacity(16000 * 6)

                    if isAuto {
                        _ = self.ensureLIDLoadedLocked()
                    }

                    let initialLang = languageCode ?? fallbackLanguage
                    try self.openSessionLocked(languageCode: initialLang)
                    cont.resume(returning: self.currentLanguage)
                } catch {
                    cont.resume(throwing: error)
                }
            }
        }
    }

    /// Feeds 16 kHz mono float PCM into the active streaming session.
    public func pushAudio(_ samples: [Float], onUpdate: @escaping @Sendable (LiveStreamSnapshot) -> Void) {
        guard !samples.isEmpty else { return }
        queue.async {
            guard self.activeSession != nil else { return }

            // Retain bounded PCM (up to 4 minutes) for fast dual-model English rescue when speaking Persian
            if self.bilingualRescueEnabled && self.bilingualAudioBuffer.count < 16000 * 240 {
                self.bilingualAudioBuffer.append(contentsOf: samples)
            }

            // Auto-detect language via tinylid once we have ~2.2 seconds of audio
            if self.autoDetectEnabled && !self.autoDetectResolved {
                self.autoDetectBuffer.append(contentsOf: samples)
                if self.autoDetectBuffer.count >= 16000 * 2 {
                    self.tryResolveAutoLanguageLocked()
                }
            }

            guard let session = self.activeSession else { return }
            let rawPtr = samples.withUnsafeBufferPointer { buf in
                tinyasr_session_push(session, buf.baseAddress, buf.count)
            }
            if let rawPtr {
                let json = String(cString: rawPtr)
                let eou = self.applySessionEventsLocked(json: json)
                let snapshot = LiveStreamSnapshot(
                    committedWords: self.committedWords,
                    openWords: self.openWords,
                    tailWords: self.tailWords,
                    activeLanguage: self.currentLanguage,
                    languageConfidence: self.detectedConfidence,
                    endOfUtterance: eou
                )
                onUpdate(snapshot)
            }
        }
    }

    /// Finishes the live session, running tinyasr's full-context second pass + tinypar paragraphing.
    public func finishLiveSession() async -> LiveStreamSnapshot {
        await withCheckedContinuation { cont in
            queue.async {
                if self.autoDetectEnabled && !self.autoDetectResolved && self.autoDetectBuffer.count >= 8000 {
                    self.tryResolveAutoLanguageLocked()
                }
                if let session = self.activeSession {
                    if let rawPtr = tinyasr_session_finish(session) {
                        let json = String(cString: rawPtr)
                        _ = self.applySessionEventsLocked(json: json)
                    }
                    tinyasr_session_free(session)
                    self.activeSession = nil
                }

                // Dual-model bilingual English-in-Persian rescue (on-device en-ru-uk.tzf + glossary)
                if self.bilingualRescueEnabled && self.currentLanguage.lowercased() == "fa" && !self.committedWords.isEmpty {
                    let enWords = self.runEnglishSecondaryPassLocked(samples: self.bilingualAudioBuffer)
                    self.committedWords = BilingualCodeSwitchProcessor.mergeAcousticEnglish(
                        faWords: self.committedWords,
                        enWords: enWords,
                        customMappingsRaw: self.customMappingsRaw
                    )
                }

                self.autoDetectBuffer.removeAll(keepingCapacity: false)
                self.bilingualAudioBuffer.removeAll(keepingCapacity: false)
                let snapshot = LiveStreamSnapshot(
                    committedWords: self.committedWords,
                    openWords: [],
                    tailWords: [],
                    activeLanguage: self.currentLanguage,
                    languageConfidence: self.detectedConfidence,
                    endOfUtterance: true
                )
                cont.resume(returning: snapshot)
            }
        }
    }

    public func cancelLiveSession() {
        queue.async {
            self.stopSessionLocked()
            self.autoDetectBuffer.removeAll(keepingCapacity: false)
            self.bilingualAudioBuffer.removeAll(keepingCapacity: false)
        }
    }

    /// Transcribes a full decoded 16 kHz mono float PCM buffer using chunked full-context sliding window (`tinyasr_file`).
    public func transcribeFilePCM(
        samples: [Float],
        languageCode: String?,
        fallbackLanguage: String,
        candidateLanguages: [String],
        beam: UInt32 = 4,
        enableParagrapher: Bool = true,
        bilingualEnglishRescue: Bool = false,
        contextTitle: String = "",
        contextKeywords: String = "",
        customMappingsRaw: String = "",
        onProgress: @escaping @Sendable (Double, String) -> Void
    ) async throws -> FileTranscriptionResult {
        try await withCheckedThrowingContinuation { cont in
            queue.async {
                do {
                    let startClock = monotonicClockSeconds()
                    self.useParagrapher = enableParagrapher

                    // Resolve language if Auto
                    var chosenLang = languageCode ?? fallbackLanguage
                    if languageCode == nil, let lid = self.ensureLIDLoadedLocked(), !candidateLanguages.isEmpty {
                        let sampleCount = min(samples.count, 16000 * 45)
                        let candidatesStr = candidateLanguages.joined(separator: ",")
                        var langBuf = [CChar](repeating: 0, count: 32)
                        var prob: Float = 0
                        let res = samples.withUnsafeBufferPointer { buf in
                            tinylid_detect(lid, buf.baseAddress, sampleCount, candidatesStr, &langBuf, langBuf.count, &prob)
                        }
                        if res == 1 {
                            let detected = cBufferToString(langBuf)
                            if !detected.isEmpty {
                                chosenLang = detected
                            }
                        }
                    }

                    guard let modelFile = ModelCatalog.modelFile(forLanguage: chosenLang) else {
                        throw self.engineError("No TinyASR model found for language '\(chosenLang)'")
                    }
                    let modelPtr = try self.ensureModelLoadedLocked(filename: modelFile)

                    var errBuf = [CChar](repeating: 0, count: 512)
                    guard let fileHandle = tinyasr_file_new(modelPtr, chosenLang, beam, &errBuf, errBuf.count) else {
                        throw self.engineError(cBufferToString(errBuf))
                    }
                    defer { tinyasr_file_free(fileHandle) }

                    let combinedTitle = [contextTitle, BilingualCodeSwitchProcessor.extractContextBiasingTitle(keywords: contextKeywords, customMappingsRaw: customMappingsRaw)]
                        .filter { !$0.isEmpty }
                        .joined(separator: " ")
                    if !combinedTitle.isEmpty || !contextKeywords.isEmpty {
                        tinyasr_file_set_context(fileHandle, combinedTitle, contextKeywords, nil, 2.0)
                    }

                    let actualLang = tinyasr_file_lang(fileHandle).map { String(cString: $0) } ?? chosenLang
                    var allWords: [TimedWord] = []

                    let chunkSize = 16000 * 2 // 2s chunks
                    var offset = 0
                    let total = samples.count

                    while offset < total {
                        let end = min(offset + chunkSize, total)
                        samples[offset..<end].withUnsafeBufferPointer { buf in
                            tinyasr_file_push(fileHandle, buf.baseAddress, buf.count)
                        }
                        while let raw = tinyasr_file_next(fileHandle) {
                            let json = String(cString: raw)
                            let chunkWords = self.decodeWordArray(json: json)
                            allWords.append(contentsOf: chunkWords)
                        }
                        offset = end
                        let prog = max(0, min(0.96, Double(tinyasr_file_progress(fileHandle))))
                        onProgress(prog, actualLang)
                    }

                    tinyasr_file_finish(fileHandle)
                    while let raw = tinyasr_file_next(fileHandle) {
                        let json = String(cString: raw)
                        let chunkWords = self.decodeWordArray(json: json)
                        allWords.append(contentsOf: chunkWords)
                    }
                    if bilingualEnglishRescue && actualLang.lowercased() == "fa" && !allWords.isEmpty {
                        let enWords = self.runEnglishSecondaryPassLocked(samples: samples)
                        allWords = BilingualCodeSwitchProcessor.mergeAcousticEnglish(
                            faWords: allWords,
                            enWords: enWords,
                            customMappingsRaw: customMappingsRaw
                        )
                    }
                    onProgress(1.0, actualLang)

                    let elapsed = max(0.001, monotonicClockSeconds() - startClock)
                    let duration = Double(samples.count) / 16000.0
                    let text = TranscriptFormatter.format(words: allWords)
                    cont.resume(returning: FileTranscriptionResult(
                        words: allWords,
                        text: text,
                        language: actualLang,
                        audioDuration: duration,
                        elapsedSeconds: elapsed
                    ))
                } catch {
                    cont.resume(throwing: error)
                }
            }
        }
    }

    // MARK: - Private Locked Helpers

    private func stopSessionLocked() {
        if let s = activeSession {
            tinyasr_session_free(s)
            activeSession = nil
        }
    }

    private func ensureModelLoadedLocked(filename: String) throws -> OpaquePointer {
        guard let dir = modelsDirectory else {
            throw engineError("Models directory not configured")
        }
        let vadURL = dir.appendingPathComponent(ModelCatalog.vadFile)
        let modelURL = dir.appendingPathComponent(filename)
        let paraURL = dir.appendingPathComponent(ModelCatalog.paraFile)

        guard FileManager.default.fileExists(atPath: vadURL.path) else {
            throw engineError("Silero VAD model missing (\(ModelCatalog.vadFile)). Download core models first.")
        }
        guard FileManager.default.fileExists(atPath: modelURL.path) else {
            throw engineError("Model \(filename) is not downloaded yet.")
        }

        if let existing = loadedModels[filename] {
            applyParagrapherLocked(model: existing, paraURL: paraURL)
            return existing
        }

        // Keep at most 3 loaded models in RAM (~120 MB max) to stay ultra-lightweight
        if loadedModels.count >= 3, let evictKey = loadedModels.keys.first(where: { $0 != currentModelFile }) {
            if let old = loadedModels.removeValue(forKey: evictKey) {
                tinyasr_free(old)
            }
        }

        var errBuf = [CChar](repeating: 0, count: 512)
        guard let ptr = tinyasr_load_file(modelURL.path, vadURL.path, &errBuf, errBuf.count) else {
            throw engineError("Failed to load \(filename): \(cBufferToString(errBuf))")
        }

        tinyasr_set_parallel_for(ptr, avaGCDParallelFor, nil, perfCores)
        applyParagrapherLocked(model: ptr, paraURL: paraURL)
        loadedModels[filename] = ptr
        return ptr
    }

    private func applyParagrapherLocked(model: OpaquePointer, paraURL: URL) {
        var errBuf = [CChar](repeating: 0, count: 256)
        if useParagrapher && FileManager.default.fileExists(atPath: paraURL.path) {
            _ = tinyasr_set_para_file(model, paraURL.path, &errBuf, errBuf.count)
        } else {
            _ = tinyasr_set_para(model, nil, 0, &errBuf, errBuf.count)
        }
    }

    private func ensureLIDLoadedLocked() -> OpaquePointer? {
        if let lidModel { return lidModel }
        guard let dir = modelsDirectory else { return nil }
        let lidURL = dir.appendingPathComponent(ModelCatalog.lidFile)
        let vadURL = dir.appendingPathComponent(ModelCatalog.vadFile)
        guard let lidData = try? Data(contentsOf: lidURL) else { return nil }

        let loaded: OpaquePointer? = lidData.withUnsafeBytes { raw in
            guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return nil }
            return tinylid_load(base, lidData.count)
        }
        guard let lid = loaded else { return nil }
        tinylid_set_parallel_for(lid, avaGCDParallelFor, nil, perfCores)
        if let vadData = try? Data(contentsOf: vadURL) {
            vadData.withUnsafeBytes { raw in
                if let base = raw.bindMemory(to: UInt8.self).baseAddress {
                    _ = tinylid_set_vad(lid, base, vadData.count)
                }
            }
        }
        self.lidModel = lid
        return lid
    }

    private func openSessionLocked(languageCode: String) throws {
        guard let modelFile = ModelCatalog.modelFile(forLanguage: languageCode) else {
            throw engineError("No model installed for language '\(languageCode)'")
        }
        let modelPtr = try ensureModelLoadedLocked(filename: modelFile)
        var errBuf = [CChar](repeating: 0, count: 512)
        guard let session = tinyasr_session_new(modelPtr, languageCode, monotonicClockSeconds, beamWidth, 0, &errBuf, errBuf.count) else {
            throw engineError("Session failed: \(cBufferToString(errBuf))")
        }
        if !contextTitle.isEmpty || !contextDescription.isEmpty {
            tinyasr_session_set_context(session, contextTitle, contextDescription, nil, 2.0)
        }
        self.activeSession = session
        self.currentModelFile = modelFile
        self.currentLanguage = tinyasr_session_lang(session).map { String(cString: $0) } ?? languageCode
    }

    private func tryResolveAutoLanguageLocked() {
        guard let lid = ensureLIDLoadedLocked(), !autoDetectCandidates.isEmpty else {
            autoDetectResolved = true
            return
        }
        let candidatesStr = autoDetectCandidates.joined(separator: ",")
        var langBuf = [CChar](repeating: 0, count: 32)
        var prob: Float = 0
        let res = autoDetectBuffer.withUnsafeBufferPointer { buf in
            tinylid_detect(lid, buf.baseAddress, buf.count, candidatesStr, &langBuf, langBuf.count, &prob)
        }
        if res == 0 {
            // Still silence; keep buffering up to 8s
            if autoDetectBuffer.count > 16000 * 8 {
                autoDetectBuffer.removeFirst(16000 * 2)
            }
            return
        }
        guard res == 1 else {
            autoDetectResolved = true
            return
        }
        let detected = cBufferToString(langBuf)
        self.detectedConfidence = prob
        self.autoDetectResolved = true

        // If detected language differs from our initial streaming language, seamlessly replay buffered PCM!
        if !detected.isEmpty && detected.lowercased() != currentLanguage.lowercased() {
            if let _ = ModelCatalog.modelFile(forLanguage: detected) {
                do {
                    stopSessionLocked()
                    committedWords = []
                    openWords = []
                    tailWords = []
                    try openSessionLocked(languageCode: detected)
                    if let s = activeSession {
                        let replay = autoDetectBuffer
                        let rawPtr = replay.withUnsafeBufferPointer { buf in
                            tinyasr_session_push(s, buf.baseAddress, buf.count)
                        }
                        if let rawPtr {
                            _ = applySessionEventsLocked(json: String(cString: rawPtr))
                        }
                    }
                } catch {
                    // Keep working if replay failed
                }
            }
        }
        autoDetectBuffer.removeAll(keepingCapacity: false)
    }

    private struct RawSessionEvent: Decodable {
        let type: String
        let words: [TimedWord]?
        let open: [TimedWord]?
        let tail: [TimedWord]?
        let p: Double?
    }

    private func applySessionEventsLocked(json: String) -> Bool {
        guard let data = json.data(using: .utf8),
              let events = try? JSONDecoder().decode([RawSessionEvent].self, from: data) else {
            return false
        }
        var sawEOU = false
        for ev in events {
            switch ev.type {
            case "commit":
                if let w = ev.words { committedWords.append(contentsOf: w) }
                openWords = []
                tailWords = []
            case "replace":
                if let w = ev.words { committedWords = w }
                openWords = []
                tailWords = []
            case "partial":
                openWords = ev.open ?? []
                tailWords = ev.tail ?? []
            case "eou":
                if (ev.p ?? 0) > 0.5 { sawEOU = true }
            default:
                break
            }
        }
        return sawEOU
    }

    private func runEnglishSecondaryPassLocked(samples: [Float]) -> [TimedWord] {
        guard !samples.isEmpty else { return [] }
        guard let enModel = try? ensureModelLoadedLocked(filename: "en-ru-uk.tzf") else { return [] }
        var errBuf = [CChar](repeating: 0, count: 256)
        // Fast beam=2 pass on Apple Silicon P-cores (~120x realtime) solely to align spoken English spans
        guard let tf = tinyasr_file_new(enModel, "en", 2, &errBuf, errBuf.count) else { return [] }
        defer { tinyasr_file_free(tf) }

        if !contextTitle.isEmpty || !contextDescription.isEmpty {
            tinyasr_file_set_context(tf, contextTitle, contextDescription, nil, 2.0)
        }

        var words: [TimedWord] = []
        let chunkSize = 16000 * 4
        var offset = 0
        while offset < samples.count {
            let end = min(offset + chunkSize, samples.count)
            samples[offset..<end].withUnsafeBufferPointer { buf in
                tinyasr_file_push(tf, buf.baseAddress, buf.count)
            }
            while let raw = tinyasr_file_next(tf) {
                words.append(contentsOf: decodeWordArray(json: String(cString: raw)))
            }
            offset = end
        }
        tinyasr_file_finish(tf)
        while let raw = tinyasr_file_next(tf) {
            words.append(contentsOf: decodeWordArray(json: String(cString: raw)))
        }
        return words
    }

    private func decodeWordArray(json: String) -> [TimedWord] {
        guard let data = json.data(using: .utf8),
              let words = try? JSONDecoder().decode([TimedWord].self, from: data) else {
            return []
        }
        return words
    }

    private func engineError(_ message: String) -> NSError {
        NSError(domain: "AvaTinyASR", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
