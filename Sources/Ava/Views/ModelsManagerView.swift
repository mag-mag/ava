import SwiftUI

// MARK: - TinyASR 75-Language Model Manager (120fps Smooth Scrolling Edition)

public struct ModelsManagerView: View {
    @ObservedObject var appState: AppState
    @Environment(\.colorScheme) private var colorScheme

    private var _searchText = SwiftUI.State(initialValue: "")
    private var searchText: String {
        get { _searchText.wrappedValue }
        nonmutating set { _searchText.wrappedValue = newValue }
    }

    public init(appState: AppState) {
        self.appState = appState
    }

    private var filteredModels: [ASRModelSpec] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return ModelCatalog.models }
        return ModelCatalog.models.filter { spec in
            spec.title.localizedCaseInsensitiveContains(q) ||
            spec.subtitle.localizedCaseInsensitiveContains(q) ||
            spec.languages.contains(where: { $0.localizedCaseInsensitiveContains(q) })
        }
    }

    public var body: some View {
        VStack(spacing: 12) {
            // Top Header Card (static glass — outside ScrollView!)
            GlassSurfaceCard(cornerRadius: GlassTokens.radiusXL, padding: 16) {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Telegram TinyASR Models")
                            .font(.system(size: 17.5, weight: .bold, design: .rounded))
                        Text("INT4 quantized on-device models (~30–38 MiB each) covering 75 languages with punctuation & timestamps.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()

                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                        TextField("Filter 75 languages…", text: _searchText.projectedValue)
                            .textFieldStyle(.plain)
                            .frame(width: 170)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7.5)
                    .background(Color.primary.opacity(0.06), in: Capsule())
                }
            }

            // Core Components Row (Silero VAD, TinyLID, TinyPar)
            HStack(spacing: 10) {
                CoreComponentTile(
                    title: "Silero VAD",
                    subtitle: "Voice Activity Detection · 2.1 MB",
                    file: ModelCatalog.vadFile,
                    icon: "waveform.path.ecg",
                    modelManager: appState.modelManager
                )
                CoreComponentTile(
                    title: "TinyLID",
                    subtitle: "Auto Language ID (78 langs) · 4.2 MB",
                    file: ModelCatalog.lidFile,
                    icon: "globe.badge.chevron.backward",
                    modelManager: appState.modelManager
                )
                CoreComponentTile(
                    title: "TinyPar",
                    subtitle: "Auto Paragraphing · 0.8 MB",
                    file: ModelCatalog.paraFile,
                    icon: "text.alignleft",
                    modelManager: appState.modelManager
                )
            }

            // Smooth 120fps ScrollView — sits OVER a static frosted backdrop (NEVER inside .glassEffect!)
            let containerShape = RoundedRectangle(cornerRadius: GlassTokens.radiusXL, style: .continuous)
            ScrollView(.vertical, showsIndicators: true) {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 270), spacing: 10)],
                    spacing: 10
                ) {
                    ForEach(filteredModels) { spec in
                        ModelPackTile(
                            spec: spec,
                            isInstalled: appState.modelManager.isInstalled(spec.file),
                            downloadProgress: appState.modelManager.downloadProgress[spec.file],
                            downloadError: appState.modelManager.downloadErrors[spec.file],
                            onUseLanguage: { code in
                                appState.selectedLanguageMode = code
                                appState.activeLanguageCode = code
                                appState.studioTab = .dictate
                            },
                            onDownload: {
                                Task {
                                    do {
                                        try await appState.modelManager.downloadModel(filename: spec.file)
                                        appState.showToast("\(spec.title) ready")
                                    } catch {
                                        appState.errorMessage = error.localizedDescription
                                    }
                                }
                            },
                            onDelete: {
                                appState.modelManager.deleteModel(filename: spec.file)
                            }
                        )
                    }
                }
                .padding(14)
            }
            .background {
                containerShape
                    .fill(.ultraThinMaterial)
                    .overlay {
                        containerShape.fill(
                            colorScheme == .dark
                                ? Color.white.opacity(0.025)
                                : Color.white.opacity(0.28)
                        )
                    }
                    .overlay {
                        containerShape.strokeBorder(GlassTokens.specularRim(colorScheme: colorScheme, intensity: 0.85), lineWidth: 1)
                    }
            }
            .clipShape(containerShape)
        }
    }
}

// MARK: - Isolated Lightweight Core Component Tile

private struct CoreComponentTile: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    let subtitle: String
    let file: String
    let icon: String
    @ObservedObject var modelManager: ModelManager

    var body: some View {
        let installed = modelManager.isInstalled(file)
        let progress = modelManager.downloadProgress[file]
        let shape = RoundedRectangle(cornerRadius: GlassTokens.radiusMD, style: .continuous)

        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(installed ? GlassTokens.auraMint : GlassTokens.auraLilacDeep)
                .frame(width: 28, height: 28)
                .background((installed ? GlassTokens.auraMint : GlassTokens.auraLilac).opacity(0.16), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if let progress {
                LiquidProgressRing(progress: progress, size: 22)
            } else if installed {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(GlassTokens.auraMint)
            } else {
                Button {
                    Task { try? await modelManager.downloadModel(filename: file) }
                } label: {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(GlassTokens.auraLilacDeep)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .background {
            shape
                .fill(.ultraThinMaterial)
                .overlay {
                    shape.fill(colorScheme == .dark ? Color.white.opacity(0.03) : Color.white.opacity(0.32))
                }
        }
        .overlay {
            shape.strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.14 : 0.45), lineWidth: 0.8)
        }
    }
}

// MARK: - Isolated Lightweight Model Card (Zero Parent Re-renders During Scroll!)

private struct ModelPackTile: View {
    @Environment(\.colorScheme) private var colorScheme
    let spec: ASRModelSpec
    let isInstalled: Bool
    let downloadProgress: Double?
    let downloadError: String?
    let onUseLanguage: (String) -> Void
    let onDownload: () -> Void
    let onDelete: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: GlassTokens.radiusMD, style: .continuous)
        let fillTint: Color = {
            if isInstalled {
                return GlassTokens.auraMint.opacity(colorScheme == .dark ? 0.10 : 0.12)
            } else if spec.isFeatured {
                return GlassTokens.auraLilac.opacity(colorScheme == .dark ? 0.10 : 0.11)
            } else {
                return colorScheme == .dark ? Color.white.opacity(0.045) : Color.white.opacity(0.46)
            }
        }()
        let borderColor: Color = isInstalled
            ? GlassTokens.auraMint.opacity(colorScheme == .dark ? 0.35 : 0.50)
            : Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08)

        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(spec.title)
                        .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                    Text(spec.subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .frame(minHeight: 28, alignment: .topLeading)
                }
                Spacer(minLength: 4)

                if let progress = downloadProgress {
                    LiquidProgressRing(progress: progress, size: 26)
                } else if isInstalled {
                    Menu {
                        ForEach(spec.languages, id: \.self) { code in
                            Button("Use \(ModelCatalog.languageInfo(for: code).native)") {
                                onUseLanguage(code)
                            }
                        }
                        Divider()
                        Button("Delete Model", role: .destructive) {
                            onDelete()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(GlassTokens.auraMint)
                            Text("Ready")
                                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(GlassTokens.auraMint.opacity(0.16), in: Capsule())
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                } else {
                    Button(action: onDownload) {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.down.circle")
                                .font(.system(size: 11.5, weight: .semibold))
                            Text("Get")
                                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(GlassTokens.auraLilac.opacity(colorScheme == .dark ? 0.24 : 0.22), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 5) {
                ForEach(spec.languages.prefix(4), id: \.self) { code in
                    Text(code)
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                }
                if spec.languages.count > 4 {
                    Text("+\(spec.languages.count - 4)")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(String(format: "%.1f MB", spec.downloadMB))
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            if let error = downloadError {
                Text(error)
                    .font(.system(size: 10.5))
                    .foregroundStyle(GlassTokens.auraRoseDeep)
                    .lineLimit(2)
            }
        }
        .padding(13)
        .background(fillTint, in: shape)
        .overlay {
            shape.strokeBorder(borderColor, lineWidth: 0.85)
        }
    }
}
