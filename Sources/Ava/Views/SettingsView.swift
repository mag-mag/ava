import SwiftUI
import AppKit

// MARK: - Ava Settings View (Smooth Scrolling Frosted Panels)

public struct SettingsView: View {
    @ObservedObject var appState: AppState
    @Environment(\.colorScheme) private var colorScheme

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        let outerShape = RoundedRectangle(cornerRadius: GlassTokens.radiusXL, style: .continuous)

        ScrollView(.vertical, showsIndicators: true) {
            VStack(spacing: 14) {
                // Global Dictation & Auto-Paste
                settingsSection {
                    VStack(alignment: .leading, spacing: 14) {
                        Label("Global Dictation & Floating Pill", systemImage: "command")
                            .font(.system(size: 15, weight: .bold, design: .rounded))

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Global Shortcut")
                                    .font(.system(size: 13.5, weight: .medium))
                                Text("Toggle the floating Liquid Glass HUD from any macOS app.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            HStack(spacing: 6) {
                                ForEach(HotkeyPreset.allCases) { preset in
                                    let selected = appState.hotkeyPreset == preset
                                    Button {
                                        appState.hotkeyPreset = preset
                                    } label: {
                                        Text(preset.displayLabel)
                                            .font(.system(size: 12, weight: selected ? .semibold : .medium, design: .rounded))
                                            .padding(.horizontal, 11)
                                            .padding(.vertical, 6)
                                            .background(
                                                selected
                                                    ? GlassTokens.auraLilac.opacity(colorScheme == .dark ? 0.28 : 0.26)
                                                    : Color.primary.opacity(0.06),
                                                in: Capsule()
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Divider().opacity(0.3)

                        Toggle(isOn: $appState.autoPasteOnHUDFinish) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Auto-Paste into Active App")
                                    .font(.system(size: 13.5, weight: .medium))
                                Text("Automatically insert finished Floating HUD dictation into your focused text field.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.switch)

                        HStack {
                            GlassStatusBadge(
                                appState.hasAccessibilityPermission ? "Accessibility Granted" : "Accessibility Not Granted",
                                dotColor: appState.hasAccessibilityPermission ? GlassTokens.auraMint : GlassTokens.auraAmber
                            )
                            Spacer()
                            if !appState.hasAccessibilityPermission {
                                GlassPillButton("Grant Accessibility", systemImage: "lock.open") {
                                    TextInsertionService.requestAccessibilityPermission()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                        appState.refreshAccessibilityStatus()
                                    }
                                }
                            }
                            GlassIconButton(systemImage: "arrow.clockwise", size: 30, help: "Refresh Permission Status") {
                                appState.refreshAccessibilityStatus()
                            }
                        }
                    }
                }

                // TinyASR Engine Preferences
                settingsSection {
                    VStack(alignment: .leading, spacing: 14) {
                        Label("TinyASR Speech Engine", systemImage: "cpu")
                            .font(.system(size: 15, weight: .bold, design: .rounded))

                        Toggle(isOn: $appState.highAccuracyBeam) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Full-Context Beam Search (Beam = 4)")
                                    .font(.system(size: 13.5, weight: .medium))
                                Text("Higher accuracy on second pass and file transcription. Turn off for ultra-fast greedy mode.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.switch)

                        Divider().opacity(0.3)

                        Toggle(isOn: $appState.enableParagraphing) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Automatic Paragraph Splitting (TinyPar)")
                                    .font(.system(size: 13.5, weight: .medium))
                                Text("Uses Telegram's 700 KB TinyPar model to break long dictations into clean paragraphs.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.switch)

                        Divider().opacity(0.3)

                        Toggle(isOn: $appState.bilingualPersianEnglish) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Smart English-in-Persian Recognition (FA+EN)")
                                    .font(.system(size: 13.5, weight: .medium))
                                Text("Keeps spoken English words in Latin script inside Persian speech (e.g. \"سرچ کنسول\" → \"Search Console\") using dual-model FA+EN alignment and tech glossary.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.switch)

                        Divider().opacity(0.3)

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Context Biasing Vocabulary")
                                .font(.system(size: 13.5, weight: .medium))
                            Text("English or Persian names, brands, and phrases boosted directly inside TinyASR beam search.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                            TextField("e.g. Search Console, Google Analytics, Antigravity, SwiftUI…", text: $appState.contextKeywords)
                                .textFieldStyle(.plain)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Custom Bilingual Replacements (One per line: Persian = English)")
                                .font(.system(size: 13.5, weight: .medium))
                            Text("Automatically boosts the English phrase acoustically and converts Persian transliteration live.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                            TextEditor(text: $appState.customReplacementsText)
                                .font(.system(size: 12.5, design: .monospaced))
                                .scrollContentBackground(.hidden)
                                .padding(8)
                                .frame(height: 82)
                                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(alignment: .topLeading) {
                                    if appState.customReplacementsText.isEmpty {
                                        Text("سرچ کنسول = Search Console\nتگ منیجر = Tag Manager")
                                            .font(.system(size: 12, design: .monospaced))
                                            .foregroundStyle(.secondary.opacity(0.55))
                                            .padding(13)
                                            .allowsHitTesting(false)
                                    }
                                }
                        }
                    }
                }

                // Storage & Diagnostics
                settingsSection {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("On-Device Models Folder")
                                .font(.system(size: 13.5, weight: .semibold))
                            Text(appState.modelManager.modelsDirectory.path)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        GlassPillButton("Reveal in Finder", systemImage: "folder") {
                            NSWorkspace.shared.open(appState.modelManager.modelsDirectory)
                        }
                    }
                }
            }
            .padding(16)
        }
        .background {
            outerShape
                .fill(.ultraThinMaterial)
                .overlay {
                    outerShape.fill(colorScheme == .dark ? Color.white.opacity(0.025) : Color.white.opacity(0.28))
                }
                .overlay {
                    outerShape.strokeBorder(GlassTokens.specularRim(colorScheme: colorScheme, intensity: 0.85), lineWidth: 1)
                }
        }
        .clipShape(outerShape)
        .onAppear {
            appState.refreshAccessibilityStatus()
        }
    }

    @ViewBuilder
    private func settingsSection<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: GlassTokens.radiusLG, style: .continuous)
        content()
            .padding(18)
            .background(
                colorScheme == .dark ? Color.white.opacity(0.045) : Color.white.opacity(0.48),
                in: shape
            )
            .overlay {
                shape.strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08), lineWidth: 0.85)
            }
    }
}
