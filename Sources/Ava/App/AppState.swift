import Foundation
import SwiftUI
import AppKit
import Combine

public enum StudioTab: String, CaseIterable, Identifiable {
    case dictate = "Dictate"
    case models = "Models"
    case settings = "Settings"

    public var id: String { rawValue }
    public var icon: String {
        switch self {
        case .dictate: return "waveform.and.mic"
        case .models: return "square.stack.3d.up"
        case .settings: return "slider.horizontal.3"
        }
    }
}

// Isolated high-frequency meter store so audioLevel & timer ticks NEVER re-render StudioWindowView,
// Sidebar, History, or BilingualGlassTextEditor!
@MainActor
public final class LiveMeterState: ObservableObject {
    @Published public var audioLevel: Double = 0
    @Published public var recordingDuration: TimeInterval = 0
    @Published public var isSpeaking: Bool = false
}

@MainActor
public final class AppState: ObservableObject {
    // Subsystems
    public let modelManager = ModelManager()
    public let historyStore = TranscriptHistoryStore()
    public let engine = TinyASREngine()
    public let audioCapture = AudioCaptureService()
    public let hotkeyManager = GlobalHotkeyManager()
    public let meter = LiveMeterState()

    // Navigation & Window state
    @Published public var studioTab: StudioTab = .dictate
    @Published public var selectedHistoryID: UUID?
    @Published public var isHUDVisible: Bool = false

    // Persisted Preferences
    @Published public var selectedLanguageMode: String {
        didSet { UserDefaults.standard.set(selectedLanguageMode, forKey: "ava.langMode") }
    }
    @Published public var hotkeyPreset: HotkeyPreset {
        didSet {
            UserDefaults.standard.set(hotkeyPreset.rawValue, forKey: "ava.hotkey")
            registerGlobalHotkey()
        }
    }
    @Published public var autoPasteOnHUDFinish: Bool {
        didSet { UserDefaults.standard.set(autoPasteOnHUDFinish, forKey: "ava.autoPaste") }
    }
    @Published public var highAccuracyBeam: Bool {
        didSet { UserDefaults.standard.set(highAccuracyBeam, forKey: "ava.highAccuracy") }
    }
    @Published public var enableParagraphing: Bool {
        didSet { UserDefaults.standard.set(enableParagraphing, forKey: "ava.paragraphing") }
    }
    @Published public var bilingualPersianEnglish: Bool {
        didSet { UserDefaults.standard.set(bilingualPersianEnglish, forKey: "ava.bilingualFaEn") }
    }
    @Published public var contextKeywords: String {
        didSet { UserDefaults.standard.set(contextKeywords, forKey: "ava.contextKeywords") }
    }
    @Published public var customReplacementsText: String {
        didSet { UserDefaults.standard.set(customReplacementsText, forKey: "ava.customReplacements") }
    }

    // Live Dictation & Editable Canvas State
    @Published public var editableText: String = ""
    @Published public var orbState: VoiceOrbState = .idle
    @Published public var isRecording: Bool = false
    @Published public var committedWords: [TimedWord] = []
    @Published public var openWords: [TimedWord] = []
    @Published public var tailWords: [TimedWord] = []
    @Published public var activeLanguageCode: String = "fa"
    @Published public var detectedConfidence: Float?
    @Published public var lastSpeedMultiplier: Double?

    // File Transcription State
    @Published public var isTranscribingFile: Bool = false
    @Published public var fileProgress: Double = 0
    @Published public var transcribingFileName: String = ""

    // Feedback & Errors
    @Published public var errorMessage: String?
    @Published public var toastMessage: String?
    @Published public var hasAccessibilityPermission: Bool = TextInsertionService.hasAccessibilityPermission

    // Callback wired by AppDelegate to show/hide floating HUD NSPanel & bring Studio window forward
    public var onShowHUD: (() -> Void)?
    public var onHideHUD: (() -> Void)?
    public var onOpenStudioWindow: (() -> Void)?

    private var lastMeterUpdate: CFAbsoluteTime = 0
    private var recordingStartDate: Date?
    private var durationTimer: Timer?
    private var startedFromHUD: Bool = false
    private var toastDismissTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()
    private var sessionPrefixText: String = ""
    private var lastSyncedCommittedCount: Int = 0
    private var userEditedDuringSession: Bool = false
    private var isProgrammaticTextUpdate: Bool = false

    public init() {
        self.selectedLanguageMode = UserDefaults.standard.string(forKey: "ava.langMode") ?? "auto"
        let savedHotkey = UserDefaults.standard.string(forKey: "ava.hotkey").flatMap(HotkeyPreset.init(rawValue:))
        self.hotkeyPreset = savedHotkey ?? .optionSpace
        self.autoPasteOnHUDFinish = UserDefaults.standard.object(forKey: "ava.autoPaste") as? Bool ?? true
        self.highAccuracyBeam = UserDefaults.standard.object(forKey: "ava.highAccuracy") as? Bool ?? true
        self.enableParagraphing = UserDefaults.standard.object(forKey: "ava.paragraphing") as? Bool ?? true
        self.bilingualPersianEnglish = UserDefaults.standard.object(forKey: "ava.bilingualFaEn") as? Bool ?? true
        self.contextKeywords = UserDefaults.standard.string(forKey: "ava.contextKeywords") ?? ""
        self.customReplacementsText = UserDefaults.standard.string(forKey: "ava.customReplacements") ?? ""

        engine.configure(modelsDirectory: modelManager.modelsDirectory)

        // Forward nested ObservableObject updates to SwiftUI views observing AppState
        modelManager.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        historyStore.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        registerGlobalHotkey()

        Task {
            await bootstrapModels()
        }
    }

    // MARK: - Computed Text Helpers

    public var liveCommittedText: String {
        applyLiveBilingualPolish(TranscriptFormatter.format(words: committedWords))
    }
    public var liveOpenText: String {
        applyLiveBilingualPolish(TranscriptFormatter.format(words: openWords))
    }
    public var liveTailText: String {
        applyLiveBilingualPolish(TranscriptFormatter.format(words: tailWords))
    }

    public var liveStreamingDraftText: String {
        let combined = [liveOpenText, liveTailText].filter { !$0.isEmpty }.joined(separator: " ")
        return applyLiveBilingualPolish(combined)
    }

    public var liveFullText: String {
        applyLiveBilingualPolish(TranscriptFormatter.format(words: committedWords + openWords + tailWords))
    }

    private func applyLiveBilingualPolish(_ text: String) -> String {
        guard bilingualPersianEnglish && activeLanguageCode.lowercased() == "fa" && !text.isEmpty else {
            return text
        }
        return BilingualCodeSwitchProcessor.applyGlossaryToText(text, customMappingsRaw: customReplacementsText)
    }

    public var displayedTranscriptItem: TranscriptItem? {
        guard !isRecording, let id = selectedHistoryID else { return nil }
        return historyStore.items.first { $0.id == id }
    }

    public var activeTextForCopy: String {
        let trimmedEditable = editableText.trimmingCharacters(in: .whitespacesAndNewlines)
        if isRecording {
            let draft = liveStreamingDraftText
            if !trimmedEditable.isEmpty && !draft.isEmpty {
                return "\(editableText) \(draft)"
            }
            return !trimmedEditable.isEmpty ? editableText : draft
        }
        if !trimmedEditable.isEmpty {
            return editableText
        }
        return displayedTranscriptItem?.text ?? ""
    }

    public func selectHistoryItem(_ item: TranscriptItem) {
        studioTab = .dictate
        selectedHistoryID = item.id
        activeLanguageCode = item.languageCode
        setEditableTextProgrammatically(item.text)
    }

    public func userDidEditText(_ newValue: String) {
        guard !isProgrammaticTextUpdate else { return }
        editableText = newValue
        if isRecording {
            userEditedDuringSession = true
        } else if let id = selectedHistoryID {
            historyStore.updateText(id: id, newText: newValue)
        }
    }

    private func setEditableTextProgrammatically(_ text: String) {
        isProgrammaticTextUpdate = true
        editableText = text
        isProgrammaticTextUpdate = false
    }

    public var activeWordsForExport: [TimedWord] {
        if isRecording || !committedWords.isEmpty {
            return committedWords + openWords + tailWords
        }
        return displayedTranscriptItem?.words ?? []
    }

    public var activeLanguageDisplay: String {
        if selectedLanguageMode == "auto" {
            let info = ModelCatalog.languageInfo(for: activeLanguageCode)
            return isRecording || !liveFullText.isEmpty ? "Auto · \(info.native)" : "Auto Detect"
        }
        let info = ModelCatalog.languageInfo(for: selectedLanguageMode)
        return info.native
    }

    // MARK: - Startup & Hotkey

    private func bootstrapModels() async {
        modelManager.refreshInstalledFiles()
        if !modelManager.hasVAD || modelManager.installedLanguages.isEmpty {
            showToast("Downloading Telegram TinyASR core models…")
            await modelManager.ensureCoreModels()
        }
        // Preload Persian v2 + English pack in background so first tap and FA+EN dual-model rescue are instant!
        if modelManager.isInstalled("fa.tzf") {
            try? await engine.preloadModel(filename: "fa.tzf", enableParagrapher: enableParagraphing)
        } else if let first = modelManager.installedLanguages.first {
            try? await engine.preloadModel(filename: first.modelFile, enableParagrapher: enableParagraphing)
        }
        if bilingualPersianEnglish && modelManager.isInstalled("en-ru-uk.tzf") {
            try? await engine.preloadModel(filename: "en-ru-uk.tzf", enableParagrapher: enableParagraphing)
        }
    }

    public func registerGlobalHotkey() {
        hotkeyManager.register(preset: hotkeyPreset) { [weak self] in
            guard let self else { return }
            Task { @MainActor in
                await self.handleGlobalHotkeyPress()
            }
        }
    }

    public func refreshAccessibilityStatus() {
        hasAccessibilityPermission = TextInsertionService.hasAccessibilityPermission
    }

    private func handleGlobalHotkeyPress() async {
        if isRecording {
            await stopDictation()
        } else {
            isHUDVisible = true
            onShowHUD?()
            await startDictation(fromHUD: true)
        }
    }

    public func toggleHUDVisibility() {
        if isHUDVisible {
            isHUDVisible = false
            onHideHUD?()
        } else {
            isHUDVisible = true
            onShowHUD?()
        }
    }

    // MARK: - Live Dictation Lifecycle

    public func toggleDictation(fromHUD: Bool = false) {
        Task {
            if isRecording {
                await stopDictation()
            } else {
                await startDictation(fromHUD: fromHUD)
            }
        }
    }

    public func startDictation(fromHUD: Bool = false) async {
        guard !isRecording, !isTranscribingFile else { return }
        errorMessage = nil
        startedFromHUD = fromHUD

        // Verify microphone permission
        let micAllowed = await AudioCaptureService.requestMicrophonePermission()
        guard micAllowed else {
            errorMessage = "Microphone access is required. Allow Ava in System Settings → Privacy & Security → Microphone."
            return
        }

        modelManager.refreshInstalledFiles()
        if !modelManager.hasVAD || modelManager.installedLanguages.isEmpty {
            showToast("Downloading TinyASR models first…")
            await modelManager.ensureCoreModels()
        }

        let installedLangCodes = modelManager.installedLanguages.map(\.id)
        guard !installedLangCodes.isEmpty else {
            errorMessage = "No language model is installed yet. Open Models to download Persian or English."
            return
        }

        let isAuto = (selectedLanguageMode == "auto") && modelManager.hasLID
        let explicitLang: String? = isAuto ? nil : (
            installedLangCodes.contains(selectedLanguageMode) ? selectedLanguageMode : installedLangCodes.first!
        )
        let fallbackLang = installedLangCodes.contains("fa") ? "fa" : installedLangCodes[0]

        // In Studio mode, preserve existing edited text and append new dictation cleanly; in HUD mode, start fresh.
        if fromHUD {
            selectedHistoryID = nil
            sessionPrefixText = ""
            setEditableTextProgrammatically("")
        } else {
            let existing = editableText.trimmingCharacters(in: .whitespacesAndNewlines)
            sessionPrefixText = existing
            if existing.isEmpty { selectedHistoryID = nil }
        }
        lastSyncedCommittedCount = 0
        userEditedDuringSession = false
        committedWords = []
        openWords = []
        tailWords = []
        detectedConfidence = nil
        lastSpeedMultiplier = nil
        meter.recordingDuration = 0
        meter.audioLevel = 0
        meter.isSpeaking = false
        orbState = .listening

        do {
            let startedLang = try await engine.startLiveSession(
                languageCode: explicitLang,
                fallbackLanguage: fallbackLang,
                candidateLanguages: installedLangCodes,
                beam: highAccuracyBeam ? 4 : 1,
                enableParagrapher: enableParagraphing,
                bilingualEnglishRescue: bilingualPersianEnglish,
                contextTitle: "",
                contextKeywords: contextKeywords,
                customMappingsRaw: customReplacementsText
            )
            activeLanguageCode = startedLang

            try audioCapture.start(
                onPCM: { [weak self] samples in
                    guard let strongSelf = self else { return }
                    strongSelf.engine.pushAudio(samples) { [weak strongSelf] snapshot in
                        Task { @MainActor [weak strongSelf] in
                            guard let s = strongSelf, s.isRecording else { return }
                            s.activeLanguageCode = snapshot.activeLanguage
                            s.detectedConfidence = snapshot.languageConfidence
                            s.committedWords = snapshot.committedWords
                            s.openWords = snapshot.openWords
                            s.tailWords = snapshot.tailWords
                            s.syncCommittedWordsToEditableText(snapshot.committedWords)
                        }
                    }
                },
                onLevel: { [weak self] level in
                    let now = CFAbsoluteTimeGetCurrent()
                    Task { @MainActor [weak self] in
                        guard let self, self.isRecording else { return }
                        // Throttle UI meter updates to ~18 Hz and skip tiny noise jitter
                        guard now - self.lastMeterUpdate >= 0.055 else { return }
                        self.lastMeterUpdate = now
                        if abs(self.meter.audioLevel - level) > 0.015 {
                            self.meter.audioLevel = level
                        }
                        let speaking = level > 0.14
                        if self.meter.isSpeaking != speaking {
                            self.meter.isSpeaking = speaking
                        }
                    }
                }
            )

            isRecording = true
            recordingStartDate = Date()
            durationTimer?.invalidate()
            durationTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, let start = self.recordingStartDate else { return }
                    self.meter.recordingDuration = Date().timeIntervalSince(start)
                }
            }
        } catch {
            audioCapture.stop()
            engine.cancelLiveSession()
            orbState = .idle
            isRecording = false
            errorMessage = error.localizedDescription
        }
    }

    public func stopDictation() async {
        guard isRecording else { return }

        audioCapture.stop()
        durationTimer?.invalidate()
        durationTimer = nil
        isRecording = false
        meter.audioLevel = 0
        meter.isSpeaking = false
        orbState = .refining

        let duration = recordingStartDate.map { Date().timeIntervalSince($0) } ?? meter.recordingDuration
        let finalSnapshot = await engine.finishLiveSession()

        committedWords = finalSnapshot.committedWords
        openWords = []
        tailWords = []
        activeLanguageCode = finalSnapshot.activeLanguage
        detectedConfidence = finalSnapshot.languageConfidence

        let finalSessionText = applyLiveBilingualPolish(finalSnapshot.fullText).trimmingCharacters(in: .whitespacesAndNewlines)

        // Merge finalized text cleanly into editableText while preserving any manual edits the user made during recording
        let mergedFinalText: String
        if !userEditedDuringSession {
            if sessionPrefixText.isEmpty {
                mergedFinalText = finalSessionText
            } else if finalSessionText.isEmpty {
                mergedFinalText = sessionPrefixText
            } else {
                mergedFinalText = sessionPrefixText + "\n" + finalSessionText
            }
            setEditableTextProgrammatically(mergedFinalText)
        } else {
            // Append only words committed after the last live sync so user's manual edits stay intact
            if finalSnapshot.committedWords.count > lastSyncedCommittedCount {
                let tailDelta = Array(finalSnapshot.committedWords[lastSyncedCommittedCount...])
                let deltaText = applyLiveBilingualPolish(TranscriptFormatter.format(words: tailDelta)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !deltaText.isEmpty {
                    let sep = editableText.isEmpty || editableText.hasSuffix(" ") || editableText.hasSuffix("\n") ? "" : " "
                    setEditableTextProgrammatically(editableText + sep + deltaText)
                }
            }
            mergedFinalText = editableText.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if !mergedFinalText.isEmpty {
            if let existingID = selectedHistoryID, !startedFromHUD {
                historyStore.updateText(id: existingID, newText: mergedFinalText)
            } else {
                let item = TranscriptItem(
                    text: mergedFinalText,
                    words: finalSnapshot.committedWords,
                    languageCode: finalSnapshot.activeLanguage,
                    durationSeconds: duration,
                    sourceName: startedFromHUD ? "Quick Dictation" : "Studio Dictation"
                )
                historyStore.add(item)
                selectedHistoryID = item.id
            }

            let textForPaste = startedFromHUD ? finalSessionText : mergedFinalText
            if startedFromHUD && autoPasteOnHUDFinish {
                let pasted = TextInsertionService.pasteIntoFrontmostApp(textForPaste)
                hasAccessibilityPermission = TextInsertionService.hasAccessibilityPermission
                showToast(pasted ? "Inserted into active app" : "Copied to clipboard (⌘V to paste)")
            } else {
                TextInsertionService.copyToClipboard(textForPaste)
                showToast("Transcribed & copied to clipboard")
            }

            orbState = .completed
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(900))
                if !self.isRecording && !self.isTranscribingFile {
                    self.orbState = .idle
                }
            }
        } else {
            orbState = .idle
        }
    }

    private func syncCommittedWordsToEditableText(_ words: [TimedWord]) {
        guard words.count != lastSyncedCommittedCount else { return }
        if !userEditedDuringSession {
            let committedText = applyLiveBilingualPolish(TranscriptFormatter.format(words: words))
            if sessionPrefixText.isEmpty {
                setEditableTextProgrammatically(committedText)
            } else if committedText.isEmpty {
                setEditableTextProgrammatically(sessionPrefixText)
            } else {
                setEditableTextProgrammatically(sessionPrefixText + "\n" + committedText)
            }
        } else if words.count > lastSyncedCommittedCount {
            let delta = Array(words[lastSyncedCommittedCount...])
            let deltaText = applyLiveBilingualPolish(TranscriptFormatter.format(words: delta)).trimmingCharacters(in: .whitespaces)
            if !deltaText.isEmpty {
                let sep = editableText.isEmpty || editableText.hasSuffix(" ") || editableText.hasSuffix("\n") ? "" : " "
                setEditableTextProgrammatically(editableText + sep + deltaText)
            }
        }
        lastSyncedCommittedCount = words.count
    }

    public func cancelDictation() {
        guard isRecording else { return }
        audioCapture.stop()
        durationTimer?.invalidate()
        durationTimer = nil
        engine.cancelLiveSession()
        isRecording = false
        meter.audioLevel = 0
        meter.isSpeaking = false
        orbState = .idle
        committedWords = []
        openWords = []
        tailWords = []
    }

    // MARK: - Audio / Video File Transcription

    public func transcribeAudioFile(url: URL) {
        guard !isRecording, !isTranscribingFile else { return }
        Task {
            errorMessage = nil
            isTranscribingFile = true
            fileProgress = 0.04
            transcribingFileName = url.lastPathComponent
            orbState = .refining
            studioTab = .dictate
            selectedHistoryID = nil
            committedWords = []
            openWords = []
            tailWords = []

            defer {
                isTranscribingFile = false
            }

            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }

            do {
                let samples = try await AudioCaptureService.decodeAudioFileTo16kMono(url: url)
                let installedCodes = modelManager.installedLanguages.map(\.id)
                guard !installedCodes.isEmpty else {
                    throw NSError(domain: "Ava", code: 1, userInfo: [NSLocalizedDescriptionKey: "No language model installed."])
                }
                let isAuto = (selectedLanguageMode == "auto") && modelManager.hasLID
                let explicitLang: String? = isAuto ? nil : (
                    installedCodes.contains(selectedLanguageMode) ? selectedLanguageMode : installedCodes.first!
                )
                let fallback = installedCodes.contains("fa") ? "fa" : installedCodes[0]

                let result = try await engine.transcribeFilePCM(
                    samples: samples,
                    languageCode: explicitLang,
                    fallbackLanguage: fallback,
                    candidateLanguages: installedCodes,
                    beam: highAccuracyBeam ? 4 : 1,
                    enableParagrapher: enableParagraphing,
                    bilingualEnglishRescue: bilingualPersianEnglish,
                    contextTitle: url.deletingPathExtension().lastPathComponent,
                    contextKeywords: contextKeywords,
                    customMappingsRaw: customReplacementsText
                ) { prog, lang in
                    Task { @MainActor in
                        self.fileProgress = prog
                        self.activeLanguageCode = lang
                    }
                }

                committedWords = result.words
                activeLanguageCode = result.language
                lastSpeedMultiplier = result.speedMultiplier
                setEditableTextProgrammatically(result.text)

                let item = TranscriptItem(
                    text: result.text,
                    words: result.words,
                    languageCode: result.language,
                    durationSeconds: result.audioDuration,
                    sourceName: url.lastPathComponent,
                    speedMultiplier: result.speedMultiplier
                )
                historyStore.add(item)
                selectedHistoryID = item.id

                orbState = .completed
                showToast(String(format: "Done at %.0f× realtime", result.speedMultiplier))
                try? await Task.sleep(for: .milliseconds(1000))
                if !isRecording && !isTranscribingFile { orbState = .idle }
            } catch {
                orbState = .idle
                errorMessage = error.localizedDescription
            }
        }
    }

    // MARK: - Actions & Export

    public func copyActiveText() {
        let text = activeTextForCopy
        guard !text.isEmpty else { return }
        TextInsertionService.copyToClipboard(text)
        showToast("Copied to clipboard")
    }

    public func pasteActiveText() {
        let text = activeTextForCopy
        guard !text.isEmpty else { return }
        let pasted = TextInsertionService.pasteIntoFrontmostApp(text)
        hasAccessibilityPermission = TextInsertionService.hasAccessibilityPermission
        showToast(pasted ? "Inserted into active app" : "Copied — press ⌘V to paste")
    }

    public func clearCanvas() {
        selectedHistoryID = nil
        sessionPrefixText = ""
        lastSyncedCommittedCount = 0
        userEditedDuringSession = false
        setEditableTextProgrammatically("")
        committedWords = []
        openWords = []
        tailWords = []
        lastSpeedMultiplier = nil
    }

    public func showToast(_ message: String) {
        toastDismissTask?.cancel()
        withAnimation(GlassTokens.snappyGlass) {
            toastMessage = message
        }
        toastDismissTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.8))
            guard !Task.isCancelled else { return }
            withAnimation(GlassTokens.gentleFade) {
                self.toastMessage = nil
            }
        }
    }

    public func exportTranscript(format: ExportFormat) {
        let text = activeTextForCopy
        guard !text.isEmpty else { return }
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "Ava-Transcript.\(format.fileExtension)"
        if panel.runModal() == .OK, let dest = panel.url {
            let content: String
            switch format {
            case .txt:
                content = text
            case .markdown:
                let lang = ModelCatalog.languageInfo(for: activeLanguageCode).name
                content = "# Ava Transcript (\(lang))\n\n\(text)\n"
            case .srt:
                content = TranscriptFormatter.exportSRT(words: activeWordsForExport)
            }
            try? content.write(to: dest, atomically: true, encoding: .utf8)
            showToast("Saved \(dest.lastPathComponent)")
        }
    }
}

public enum ExportFormat {
    case txt, markdown, srt
    var fileExtension: String {
        switch self {
        case .txt: return "txt"
        case .markdown: return "md"
        case .srt: return "srt"
        }
    }
}
