import SwiftUI
import AppKit

// MARK: - Menu Bar Liquid Glass Control Center

public struct MenuBarPopoverView: View {
    @ObservedObject var appState: AppState
    @Environment(\.colorScheme) private var colorScheme

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        let liveText = appState.liveFullText
        let isRTL = TextDirectionHelper.isRightToLeft(text: liveText, languageCode: appState.activeLanguageCode)

        ZStack {
            LiquidAmbientBackdrop(isRecording: appState.isRecording)

            VStack(spacing: 14) {
                // Header Row
                HStack {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [GlassTokens.auraLilac, GlassTokens.auraRose],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 10, height: 10)
                        Text("Ava")
                            .font(.system(size: 14.5, weight: .bold, design: .rounded))
                    }
                    Spacer()
                    Text(appState.hotkeyPreset.displayLabel)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .glassEffect(.regular, in: .capsule)
                }

                // Language quick pills
                GlassEffectContainer(spacing: 6) {
                    HStack(spacing: 6) {
                        GlassPillButton("Auto", isSelected: appState.selectedLanguageMode == "auto") {
                            appState.selectedLanguageMode = "auto"
                        }
                        if appState.modelManager.isInstalled("fa.tzf") {
                            GlassPillButton("فارسی", isSelected: appState.selectedLanguageMode == "fa") {
                                appState.selectedLanguageMode = "fa"
                                appState.activeLanguageCode = "fa"
                            }
                        }
                        if appState.modelManager.isInstalled("en-ru-uk.tzf") {
                            GlassPillButton("English", isSelected: appState.selectedLanguageMode == "en") {
                                appState.selectedLanguageMode = "en"
                                appState.activeLanguageCode = "en"
                            }
                        }
                    }
                }

                // Medium Hero Liquid Glass Voice Orb (isolated meter observer)
                LiveVoiceOrbBridge(
                    meter: appState.meter,
                    baseState: appState.orbState,
                    isRecording: appState.isRecording,
                    diameter: 68
                ) {
                    appState.toggleDictation(fromHUD: false)
                }
                .frame(height: 92)

                // Live Preview Box
                if !liveText.isEmpty || appState.isRecording {
                    GlassSurfaceCard(cornerRadius: GlassTokens.radiusMD, padding: 12) {
                        Text(TextDirectionHelper.bidiDisplay(liveText.isEmpty ? (isRTL ? "در حال گوش دادن…" : "Listening…") : liveText, isRTL: isRTL))
                            .font(.system(size: 13.5))
                            .lineLimit(3)
                            .multilineTextAlignment(isRTL ? .trailing : .leading)
                            .frame(maxWidth: .infinity, alignment: isRTL ? .trailing : .leading)
                    }
                }

                // Recent Transcripts (Top 3)
                if !appState.historyStore.items.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Recent")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 2)

                        ForEach(appState.historyStore.items.prefix(3)) { item in
                            let itemRTL = TextDirectionHelper.isRightToLeft(text: item.text, languageCode: item.languageCode)
                            Button {
                                TextInsertionService.copyToClipboard(item.text)
                                appState.showToast("Copied")
                            } label: {
                                HStack(spacing: 8) {
                                    Text(TextDirectionHelper.bidiDisplay(item.preview, isRTL: itemRTL))
                                        .font(.system(size: 12.5))
                                        .lineLimit(1)
                                        .multilineTextAlignment(itemRTL ? .trailing : .leading)
                                        .frame(maxWidth: .infinity, alignment: itemRTL ? .trailing : .leading)
                                    Image(systemName: "doc.on.doc")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Divider().opacity(0.35)

                // Footer Actions
                HStack(spacing: 8) {
                    GlassPillButton("Studio", systemImage: "macwindow") {
                        appState.onOpenStudioWindow?()
                    }
                    GlassPillButton(appState.isHUDVisible ? "Hide Pill" : "Floating Pill", systemImage: "macwindow.on.rectangle") {
                        appState.toggleHUDVisibility()
                    }
                    Spacer()
                    GlassIconButton(systemImage: "power", size: 30, help: "Quit Ava") {
                        NSApplication.shared.terminate(nil)
                    }
                }
            }
            .padding(16)
        }
        .frame(width: 332)
    }
}
