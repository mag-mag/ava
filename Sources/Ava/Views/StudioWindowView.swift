import SwiftUI
import UniformTypeIdentifiers

// MARK: - Main Ava Liquid Glass Studio Window

public struct StudioWindowView: View {
    @ObservedObject var appState: AppState
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var sidebarTabNS

    private var _searchQuery = SwiftUI.State(initialValue: "")
    private var searchQuery: String {
        get { _searchQuery.wrappedValue }
        nonmutating set { _searchQuery.wrappedValue = newValue }
    }
    private var _isDropTargeted = SwiftUI.State(initialValue: false)
    private var isDropTargeted: Bool {
        get { _isDropTargeted.wrappedValue }
        nonmutating set { _isDropTargeted.wrappedValue = newValue }
    }
    private var _showTimestamps = SwiftUI.State(initialValue: false)
    private var showTimestamps: Bool {
        get { _showTimestamps.wrappedValue }
        nonmutating set { _showTimestamps.wrappedValue = newValue }
    }
    private var _hoveredHistoryID = SwiftUI.State<UUID?>(initialValue: nil)
    private var hoveredHistoryID: UUID? {
        get { _hoveredHistoryID.wrappedValue }
        nonmutating set { _hoveredHistoryID.wrappedValue = newValue }
    }
    private var _hoveredTab = SwiftUI.State<StudioTab?>(initialValue: nil)
    private var hoveredTab: StudioTab? {
        get { _hoveredTab.wrappedValue }
        nonmutating set { _hoveredTab.wrappedValue = newValue }
    }

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        ZStack {
            // Zero-overhead GPU ambient backdrop (never thrashes Liquid Glass blur!)
            LiquidAmbientBackdrop(isRecording: appState.isRecording)

            HStack(spacing: 14) {
                sidebar
                    .frame(width: 248)

                mainStage
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(16)

            // Transient Liquid Glass Toast Banner
            if let toast = appState.toastMessage {
                VStack {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(GlassTokens.auraMint)
                        Text(toast)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .glassEffect(.regular, in: .capsule)
                    .overlay {
                        Capsule().strokeBorder(GlassTokens.specularRim(colorScheme: colorScheme), lineWidth: 1)
                    }
                    .shadow(color: .black.opacity(0.16), radius: 18, y: 8)
                    Spacer()
                }
                .padding(.top, 14)
                .transition(.asymmetric(
                    insertion: .move(edge: .top).combined(with: .scale(scale: 0.92)).combined(with: .opacity),
                    removal: .move(edge: .top).combined(with: .opacity)
                ))
            }
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.76), value: appState.toastMessage)
        .frame(minWidth: 920, minHeight: 620)
        .onDrop(of: [.fileURL], isTargeted: _isDropTargeted.projectedValue) { providers in
            handleFileDrop(providers: providers)
        }
    }

    // MARK: - Left Liquid Glass Sidebar

    private var sidebar: some View {
        GlassSurfaceCard(cornerRadius: GlassTokens.radiusXL, padding: 14) {
            VStack(alignment: .leading, spacing: 14) {
                // Brand Header
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [GlassTokens.auraLilac, GlassTokens.auraRose, GlassTokens.auraIce],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 34, height: 34)
                            .shadow(color: GlassTokens.auraLilac.opacity(0.50), radius: 9, y: 3)
                        Image(systemName: "waveform")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        Text("Ava")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                        Text("TinyASR v\(TinyASREngine.libraryVersion) · On-Device")
                            .font(.system(size: 10.5, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.top, 2)

                // Navigation Tabs (100% full-row clickable + instant hover feedback + sliding pill)
                VStack(spacing: 6) {
                    ForEach(StudioTab.allCases) { tab in
                        let selected = appState.studioTab == tab
                        let hovered = hoveredTab == tab
                        Button {
                            withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
                                appState.studioTab = tab
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: tab.icon)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(selected ? GlassTokens.auraLilacDeep : .secondary)
                                    .frame(width: 20)
                                Text(tab.rawValue)
                                    .font(.system(size: 13.5, weight: selected ? .semibold : .medium, design: .rounded))
                                Spacer(minLength: 8)
                                if tab == .models {
                                    Text("\(appState.modelManager.installedLanguages.count)")
                                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Color.primary.opacity(0.07), in: Capsule())
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background {
                                if selected {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(GlassTokens.auraLilac.opacity(colorScheme == .dark ? 0.24 : 0.22))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .strokeBorder(GlassTokens.chromaticEdge(active: true, colorScheme: colorScheme), lineWidth: 1.0)
                                        }
                                        .matchedGeometryEffect(id: "activeSidebarTab", in: sidebarTabNS)
                                } else if hovered {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.055))
                                }
                            }
                            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .onHover { over in
                            hoveredTab = over ? tab : (hoveredTab == tab ? nil : hoveredTab)
                        }
                    }
                }

                Divider().opacity(0.35)

                // History Header & Search
                HStack {
                    Text("History")
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if !appState.historyStore.items.isEmpty || !appState.editableText.isEmpty {
                        Button("New") {
                            withAnimation(GlassTokens.snappyGlass) {
                                appState.studioTab = .dictate
                                appState.clearCanvas()
                            }
                        }
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .buttonStyle(.plain)
                        .foregroundStyle(GlassTokens.auraLilacDeep)
                    }
                }

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    TextField("Search transcripts…", text: _searchQuery.projectedValue)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                // History List
                ScrollView {
                    LazyVStack(spacing: 6) {
                        if filteredHistory.isEmpty {
                            Text("Your recordings and file transcriptions will appear here.")
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(.secondary.opacity(0.75))
                                .multilineTextAlignment(.center)
                                .padding(.vertical, 26)
                                .padding(.horizontal, 8)
                        } else {
                            ForEach(filteredHistory) { item in
                                historyRow(item)
                                    .transition(.asymmetric(
                                        insertion: .move(edge: .top).combined(with: .opacity),
                                        removal: .scale(scale: 0.94).combined(with: .opacity)
                                    ))
                            }
                        }
                    }
                    .animation(GlassTokens.calmSpring, value: filteredHistory.map(\.id))
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private var filteredHistory: [TranscriptItem] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return appState.historyStore.items }
        return appState.historyStore.items.filter {
            $0.text.localizedCaseInsensitiveContains(q) || $0.sourceName.localizedCaseInsensitiveContains(q)
        }
    }

    private func historyRow(_ item: TranscriptItem) -> some View {
        let selected = appState.selectedHistoryID == item.id && !appState.isRecording
        let hovered = hoveredHistoryID == item.id
        let isRTL = TextDirectionHelper.isRightToLeft(text: item.text, languageCode: item.languageCode)
        return Button {
            withAnimation(GlassTokens.snappyGlass) {
                appState.selectHistoryItem(item)
            }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(TextDirectionHelper.bidiDisplay(item.preview, isRTL: isRTL))
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(2)
                    .multilineTextAlignment(isRTL ? .trailing : .leading)
                    .frame(maxWidth: .infinity, alignment: isRTL ? .trailing : .leading)

                HStack(spacing: 6) {
                    Text(ModelCatalog.languageInfo(for: item.languageCode).native)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(GlassTokens.auraLilacDeep)
                    Text("·")
                        .foregroundStyle(.secondary)
                    Text(formatShortDuration(item.durationSeconds))
                        .font(.system(size: 10, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(item.createdAt, style: .time)
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(.secondary.opacity(0.8))
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        selected
                            ? GlassTokens.auraLilac.opacity(colorScheme == .dark ? 0.24 : 0.20)
                            : Color.primary.opacity(hovered ? 0.065 : 0.035)
                    )
            }
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(GlassTokens.chromaticEdge(active: true, colorScheme: colorScheme), lineWidth: 0.95)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .animation(.easeOut(duration: 0.14), value: hovered)
            .animation(.easeOut(duration: 0.16), value: selected)
        }
        .buttonStyle(.plain)
        .onHover { isOver in
            hoveredHistoryID = isOver ? item.id : (hoveredHistoryID == item.id ? nil : hoveredHistoryID)
        }
        .contextMenu {
            Button("Copy Transcript") {
                TextInsertionService.copyToClipboard(item.text)
                appState.showToast("Copied to clipboard")
            }
            Button("Delete", role: .destructive) {
                if appState.selectedHistoryID == item.id { appState.clearCanvas() }
                appState.historyStore.delete(id: item.id)
            }
        }
    }

    // MARK: - Main Stage Router (Zero-Lag Tab Switching — Keeps Dictate NSTextView Alive!)

    @ViewBuilder
    private var mainStage: some View {
        ZStack {
            // Keep Dictate stage mounted so switching back never rebuilds NSTextView or glass layers
            dictateStage
                .opacity(appState.studioTab == .dictate ? 1 : 0)
                .allowsHitTesting(appState.studioTab == .dictate)
                .accessibilityHidden(appState.studioTab != .dictate)

            if appState.studioTab == .models {
                ModelsManagerView(appState: appState)
                    .transition(.opacity)
            }

            if appState.studioTab == .settings {
                SettingsView(appState: appState)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.14), value: appState.studioTab)
    }

    // MARK: - Dictation Studio Stage

    private var dictateStage: some View {
        VStack(spacing: 14) {
            topToolbar

            if let err = appState.errorMessage {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(GlassTokens.auraAmber)
                    Text(err)
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                    Button { appState.errorMessage = nil } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .glassEffect(.regular.tint(GlassTokens.auraAmber.opacity(0.18)), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            transcriptCanvas
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            bottomControlDock
        }
    }

    private var topToolbar: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 8) {
                GlassPillButton(
                    "Auto",
                    systemImage: "sparkles",
                    accent: GlassTokens.auraIceDeep,
                    isSelected: appState.selectedLanguageMode == "auto"
                ) {
                    appState.selectedLanguageMode = "auto"
                }

                ForEach(quickLanguages) { lang in
                    GlassPillButton(
                        lang.nativeName,
                        accent: GlassTokens.auraLilacDeep,
                        isSelected: appState.selectedLanguageMode == lang.id
                    ) {
                        appState.selectedLanguageMode = lang.id
                        appState.activeLanguageCode = lang.id
                    }
                }

                if appState.modelManager.installedLanguages.count > quickLanguages.count {
                    Menu {
                        ForEach(appState.modelManager.installedLanguages) { lang in
                            Button("\(lang.nativeName) (\(lang.name))") {
                                appState.selectedLanguageMode = lang.id
                                appState.activeLanguageCode = lang.id
                            }
                        }
                    } label: {
                        Image(systemName: "globe")
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 32, height: 32)
                            .glassEffect(.regular.interactive(), in: .circle)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }

                // Single clean Smart Bilingual FA+EN Code-Switching Pill
                GlassPillButton(
                    "FA+EN",
                    systemImage: "textformat.abc",
                    accent: GlassTokens.auraRoseDeep,
                    isSelected: appState.bilingualPersianEnglish
                ) {
                    appState.bilingualPersianEnglish.toggle()
                    appState.showToast(
                        appState.bilingualPersianEnglish
                            ? "Smart English-in-Persian (FA+EN) enabled"
                            : "Smart FA+EN disabled"
                    )
                }
                .help("Automatically keep English words in Latin script inside Persian speech")

                Spacer()

                // Live Status Pill
                if appState.isTranscribingFile {
                    GlassStatusBadge(
                        "Transcribing \(Int(appState.fileProgress * 100))%",
                        dotColor: GlassTokens.auraAmber,
                        pulse: true
                    )
                } else if appState.isRecording {
                    LiveRecordingStatusBadge(
                        meter: appState.meter,
                        languageLabel: ModelCatalog.languageInfo(for: appState.activeLanguageCode).native
                    )
                } else if let speed = appState.lastSpeedMultiplier ?? appState.displayedTranscriptItem?.speedMultiplier {
                    GlassStatusBadge(String(format: "%.0f× Realtime", speed), dotColor: GlassTokens.auraMint)
                } else {
                    GlassStatusBadge("Ready · Offline", dotColor: GlassTokens.auraMint)
                }

                GlassIconButton(
                    systemImage: "clock",
                    size: 34,
                    isActive: showTimestamps,
                    help: "Toggle Word Timestamps"
                ) {
                    withAnimation(GlassTokens.snappyGlass) {
                        showTimestamps.toggle()
                    }
                }

                GlassIconButton(
                    systemImage: "macwindow.on.rectangle",
                    size: 34,
                    isActive: appState.isHUDVisible,
                    help: "Toggle Floating Liquid Glass HUD (\(appState.hotkeyPreset.displayLabel))"
                ) {
                    appState.toggleHUDVisibility()
                }

                GlassIconButton(
                    systemImage: "doc.on.doc",
                    size: 34,
                    help: "Copy Transcript"
                ) {
                    appState.copyActiveText()
                }

                Menu {
                    Button("Export Plain Text (.txt)") { appState.exportTranscript(format: .txt) }
                    Button("Export Markdown (.md)") { appState.exportTranscript(format: .markdown) }
                    Button("Export Subtitles (.srt)") { appState.exportTranscript(format: .srt) }
                    Divider()
                    Button("Transcribe Audio / Video File…") { openAudioFilePicker() }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 13.5, weight: .semibold))
                        .frame(width: 34, height: 34)
                        .glassEffect(.regular.interactive(), in: .circle)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Export or Import File")
            }
        }
    }

    private var quickLanguages: [ASRLanguage] {
        let installed = appState.modelManager.installedLanguages
        var preferred: [ASRLanguage] = []
        for code in ["fa", "en", "ar", "fr", "de"] {
            if let match = installed.first(where: { $0.id == code }) {
                preferred.append(match)
            }
        }
        if preferred.isEmpty {
            return Array(installed.prefix(3))
        }
        return Array(preferred.prefix(3))
    }

    // MARK: - Frosted Transcript Canvas (Animated Chromatic Rim When Recording)

    private var transcriptCanvas: some View {
        GlassSurfaceCard(cornerRadius: GlassTokens.radiusXL, padding: 24, isGlowing: appState.isRecording) {
            ZStack {
                if appState.isTranscribingFile {
                    VStack(spacing: 16) {
                        LiquidProgressRing(progress: appState.fileProgress, lineWidth: 4.5, size: 62)
                        Text("Transcribing \(appState.transcribingFileName)")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                        Text("Full-context beam decoding on Apple Silicon · \(Int(appState.fileProgress * 100))%")
                            .font(.system(size: 12.5, design: .rounded))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                } else if showTimestamps && !appState.isRecording && !appState.activeWordsForExport.isEmpty {
                    timestampedTranscriptContent
                        .transition(.opacity)
                } else {
                    editableTranscriptSurface
                        .transition(.opacity)
                }

                if isDropTargeted {
                    RoundedRectangle(cornerRadius: GlassTokens.radiusLG, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [GlassTokens.auraIce, GlassTokens.auraLilac, GlassTokens.auraRose],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            style: StrokeStyle(lineWidth: 2, dash: [8, 6])
                        )
                        .background(GlassTokens.auraLilac.opacity(0.12), in: RoundedRectangle(cornerRadius: GlassTokens.radiusLG, style: .continuous))
                        .overlay {
                            VStack(spacing: 8) {
                                Image(systemName: "waveform.badge.plus")
                                    .font(.system(size: 32, weight: .semibold))
                                    .foregroundStyle(GlassTokens.auraLilacDeep)
                                    .symbolEffect(.bounce, value: isDropTargeted)
                                Text("Drop audio or video file to transcribe")
                                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                            }
                        }
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }
            }
            .animation(GlassTokens.calmSpring, value: isDropTargeted)
        }
    }

    private var editableTranscriptSurface: some View {
        let currentText = appState.editableText
        let draftText = appState.liveStreamingDraftText
        let directionSample = currentText.isEmpty ? draftText : currentText
        let isRTL = TextDirectionHelper.isRightToLeft(text: directionSample, languageCode: appState.activeLanguageCode)
        let isCompletelyEmpty = currentText.isEmpty && draftText.isEmpty && !appState.isRecording

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                let langInfo = ModelCatalog.languageInfo(for: appState.activeLanguageCode)
                Label("\(langInfo.native) · \(langInfo.name)", systemImage: "character.bubble")
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)

                if appState.bilingualPersianEnglish && appState.activeLanguageCode.lowercased() == "fa" {
                    Text("FA+EN Active")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(GlassTokens.auraRoseDeep)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(GlassTokens.auraRose.opacity(0.18), in: Capsule())
                        .transition(.scale.combined(with: .opacity))
                }

                if let conf = appState.detectedConfidence, appState.selectedLanguageMode == "auto" {
                    Text("\(Int(conf * 100))%")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(GlassTokens.auraIceDeep)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(GlassTokens.auraIce.opacity(0.18), in: Capsule())
                }

                Spacer()

                let wc = appState.activeTextForCopy.split { $0.isWhitespace || $0.isNewline }.count
                Text(wc > 0 ? "\(wc) words · Editable" : "Editable Canvas")
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }

            Divider().opacity(0.28)

            ZStack(alignment: .center) {
                // Native AppKit NSTextView with true CoreText per-paragraph RTL/LTR direction
                BilingualGlassTextEditor(
                    text: Binding(
                        get: { appState.editableText },
                        set: { appState.userDidEditText($0) }
                    ),
                    isRTL: isRTL,
                    fontSize: 18,
                    lineSpacing: 8
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Calm floating empty-state emblem (GPU CoreAnimation — 0% CPU!)
                if isCompletelyEmpty {
                    EmptyCanvasPromptView(
                        hotkeyLabel: appState.hotkeyPreset.displayLabel,
                        onImport: { openAudioFilePicker() },
                        onToggleHUD: { appState.toggleHUDVisibility() }
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .animation(GlassTokens.calmSpring, value: isCompletelyEmpty)

            // Live unfinalized streaming strip with isolated meter observation
            if appState.isRecording {
                VStack(spacing: 6) {
                    LiveWaveRibbonBridge(meter: appState.meter, height: 20)

                    HStack(spacing: 10) {
                        Circle()
                            .fill(GlassTokens.auraRoseDeep)
                            .frame(width: 8, height: 8)

                        Text(TextDirectionHelper.bidiDisplay(
                            draftText.isEmpty
                                ? (isRTL ? "در حال گوش دادن… می‌توانید متن بالا را هم‌زمان ویرایش کنید" : "Listening… you can edit text above while speaking")
                                : draftText,
                            isRTL: isRTL
                        ))
                            .font(.system(size: 14.5, weight: .medium))
                            .foregroundStyle(draftText.isEmpty ? Color.secondary : Color.primary.opacity(0.90))
                            .lineLimit(2)
                            .multilineTextAlignment(isRTL ? .trailing : .leading)
                            .frame(maxWidth: .infinity, alignment: isRTL ? .trailing : .leading)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(GlassTokens.auraLilac.opacity(colorScheme == .dark ? 0.16 : 0.14))
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(GlassTokens.chromaticEdge(active: true, colorScheme: colorScheme), lineWidth: 1.0)
                }
                .transition(.asymmetric(
                    insertion: .move(edge: .bottom).combined(with: .scale(scale: 0.96)).combined(with: .opacity),
                    removal: .move(edge: .bottom).combined(with: .opacity)
                ))
            }
        }
        .animation(.spring(response: 0.40, dampingFraction: 0.78), value: appState.isRecording)
    }

    private var timestampedTranscriptContent: some View {
        let displayText = appState.activeTextForCopy
        let isRTL = TextDirectionHelper.isRightToLeft(text: displayText, languageCode: appState.activeLanguageCode)
        let segments = groupWordsIntoTimedSegments(appState.activeWordsForExport)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                let langInfo = ModelCatalog.languageInfo(for: appState.activeLanguageCode)
                Label("\(langInfo.native) · Timestamps", systemImage: "clock")
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Back to Editor") {
                    withAnimation(GlassTokens.snappyGlass) { showTimestamps = false }
                }
                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                .buttonStyle(.plain)
                .foregroundStyle(GlassTokens.auraLilacDeep)
            }

            Divider().opacity(0.28)

            ScrollView {
                LazyVStack(alignment: isRTL ? .trailing : .leading, spacing: 10) {
                    ForEach(Array(segments.enumerated()), id: \.offset) { _, seg in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(formatShortDuration(seg.start))
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(GlassTokens.auraLilacDeep)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(GlassTokens.auraLilac.opacity(0.15), in: Capsule())

                            Text(TextDirectionHelper.bidiDisplay(seg.text, isRTL: isRTL))
                                .font(.system(size: 16.5))
                                .lineSpacing(6)
                                .textSelection(.enabled)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .environment(\.layoutDirection, isRTL ? .rightToLeft : .leftToRight)
                    }
                }
                .padding(.vertical, 6)
            }
        }
    }

    // MARK: - Bottom Floating Liquid Glass Control Dock

    private var bottomControlDock: some View {
        GlassEffectContainer(spacing: 16) {
            HStack(spacing: 20) {
                HStack(spacing: 10) {
                    GlassIconButton(systemImage: "waveform.badge.plus", size: 40, help: "Transcribe Audio/Video File") {
                        openAudioFilePicker()
                    }
                    if appState.isRecording {
                        GlassIconButton(systemImage: "xmark", size: 40, help: "Cancel Recording") {
                            appState.cancelDictation()
                        }
                        .transition(.scale.combined(with: .opacity))
                    } else if !appState.activeTextForCopy.isEmpty {
                        GlassIconButton(systemImage: "trash", size: 40, help: "Clear Canvas") {
                            withAnimation(GlassTokens.snappyGlass) {
                                appState.clearCanvas()
                            }
                        }
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .frame(width: 110, alignment: .leading)
                .animation(GlassTokens.snappyGlass, value: appState.isRecording)

                LiveVoiceOrbBridge(
                    meter: appState.meter,
                    baseState: appState.orbState,
                    isRecording: appState.isRecording,
                    diameter: 82
                ) {
                    appState.toggleDictation(fromHUD: false)
                }
                .frame(width: 118, height: 104)

                HStack(spacing: 10) {
                    GlassIconButton(
                        systemImage: "doc.on.doc",
                        size: 40,
                        accent: GlassTokens.auraMint,
                        help: "Copy Transcript"
                    ) {
                        appState.copyActiveText()
                    }
                    GlassIconButton(
                        systemImage: "text.insert",
                        size: 40,
                        accent: GlassTokens.auraIceDeep,
                        help: "Paste into Active App"
                    ) {
                        appState.pasteActiveText()
                    }
                }
                .frame(width: 110, alignment: .trailing)
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 4)
            .glassEffect(.regular, in: .capsule)
            .overlay {
                Capsule().strokeBorder(
                    appState.isRecording
                        ? GlassTokens.chromaticEdge(active: true, colorScheme: colorScheme)
                        : GlassTokens.specularRim(colorScheme: colorScheme),
                    lineWidth: appState.isRecording ? 1.2 : 1.0
                )
            }
            .shadow(
                color: appState.isRecording
                    ? GlassTokens.auraLilac.opacity(0.28)
                    : Color.black.opacity(colorScheme == .dark ? 0.30 : 0.08),
                radius: 24,
                y: 10
            )
            .animation(GlassTokens.calmSpring, value: appState.isRecording)
        }
    }

    // MARK: - Helpers

    private func openAudioFilePicker() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio, .movie, .mpeg4Audio, .mp3, .wav, .aiff]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            appState.transcribeAudioFile(url: url)
        }
    }

    private func handleFileDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            guard let data = item as? Data,
                  let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
            Task { @MainActor in
                appState.transcribeAudioFile(url: url)
            }
        }
        return true
    }

    private func formatShortDuration(_ t: TimeInterval) -> String {
        let total = max(0, Int(t))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    private func groupWordsIntoTimedSegments(_ words: [TimedWord]) -> [(start: Double, text: String)] {
        var result: [(Double, String)] = []
        var bucket: [TimedWord] = []
        func flush() {
            guard let first = bucket.first else { return }
            let txt = TranscriptFormatter.format(words: bucket).trimmingCharacters(in: .whitespacesAndNewlines)
            if !txt.isEmpty { result.append((first.start, txt)) }
            bucket.removeAll()
        }
        for w in words {
            if w.text == "\n" || w.text == "\n\n" { flush(); continue }
            bucket.append(w)
            let ends = w.text.hasSuffix(".") || w.text.hasSuffix("?") || w.text.hasSuffix("!") || w.text.hasSuffix("؟")
            if ends || bucket.count >= 14 { flush() }
        }
        flush()
        return result
    }
}

// MARK: - Isolated Leaf Views for Meter & Idle Emblem (Prevents Parent Re-renders)

public struct LiveVoiceOrbBridge: View {
    @ObservedObject var meter: LiveMeterState
    public let baseState: VoiceOrbState
    public let isRecording: Bool
    public let diameter: CGFloat
    public let action: () -> Void

    public var body: some View {
        let effectiveState: VoiceOrbState = isRecording
            ? (meter.isSpeaking ? .speaking : .listening)
            : baseState
        LiquidGlassVoiceOrb(
            state: effectiveState,
            audioLevel: meter.audioLevel,
            diameter: diameter,
            action: action
        )
    }
}

public struct LiveWaveRibbonBridge: View {
    @ObservedObject var meter: LiveMeterState
    public var height: CGFloat = 20

    public var body: some View {
        LiquidVoiceWaveRibbon(
            audioLevel: meter.audioLevel,
            isSpeaking: meter.isSpeaking,
            height: height
        )
    }
}

private struct LiveRecordingStatusBadge: View {
    @ObservedObject var meter: LiveMeterState
    let languageLabel: String

    var body: some View {
        let total = max(0, Int(meter.recordingDuration))
        let clock = String(format: "%02d:%02d", total / 60, total % 60)
        GlassStatusBadge(
            "\(languageLabel) · \(clock)",
            dotColor: meter.isSpeaking ? GlassTokens.auraRoseDeep : GlassTokens.auraIce,
            pulse: true
        )
    }
}

private struct EmptyCanvasPromptView: View {
    let hotkeyLabel: String
    let onImport: () -> Void
    let onToggleHUD: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 10) {
                ZStack {
                    Circle()
                        .stroke(
                            LinearGradient(
                                colors: [
                                    GlassTokens.auraLilac.opacity(0.75),
                                    GlassTokens.auraRose.opacity(0.75),
                                    GlassTokens.auraIce.opacity(0.75)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 2
                        )
                        .frame(width: 64, height: 64)

                    Circle()
                        .fill(GlassTokens.auraLilac.opacity(0.14))
                        .frame(width: 56, height: 56)

                    Image(systemName: "waveform")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [GlassTokens.auraLilacDeep, GlassTokens.auraRoseDeep, GlassTokens.auraIceDeep],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }

                Text("Speak in Persian, English, or 75 Languages")
                    .font(.system(size: 16.5, weight: .semibold, design: .rounded))
            }
            .allowsHitTesting(false)

            HStack(spacing: 10) {
                GlassPillButton("Import Audio File", systemImage: "waveform.badge.plus", action: onImport)
                GlassPillButton("Floating Pill (\(hotkeyLabel))", systemImage: "macwindow.on.rectangle", action: onToggleHUD)
            }
            .padding(.top, 4)
        }
    }
}
