import SwiftUI
import AppKit

// MARK: - Non-Activating Floating Liquid Glass Dictation HUD Panel

@MainActor
public final class FloatingHUDPanelController {
    private var panel: NSPanel?
    private weak var appState: AppState?

    public init(appState: AppState) {
        self.appState = appState
    }

    public func show() {
        if panel == nil {
            createPanel()
        }
        guard let panel else { return }
        positionBottomCenter(panel)
        panel.orderFrontRegardless()
    }

    public func hide() {
        panel?.orderOut(nil)
    }

    private func createPanel() {
        guard let appState else { return }
        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 108),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.isMovableByWindowBackground = true
        p.hidesOnDeactivate = false

        let hosting = NSHostingView(rootView: FloatingHUDView(appState: appState))
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        p.contentView = hosting
        self.panel = p
    }

    private func positionBottomCenter(_ panel: NSPanel) {
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let frame = screen?.visibleFrame else { return }
        let width: CGFloat = 520
        let height: CGFloat = 108
        let x = frame.midX - width / 2
        let y = frame.minY + 34
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
    }
}

// MARK: - Floating Liquid Glass HUD SwiftUI View

public struct FloatingHUDView: View {
    @ObservedObject var appState: AppState
    @Environment(\.colorScheme) private var colorScheme

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        let currentText = appState.liveFullText
        let isRTL = TextDirectionHelper.isRightToLeft(text: currentText, languageCode: appState.activeLanguageCode)

        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 14) {
                // Hero compact Liquid Glass Voice Orb (isolated meter observer)
                LiveVoiceOrbBridge(
                    meter: appState.meter,
                    baseState: appState.orbState,
                    isRecording: appState.isRecording,
                    diameter: 50
                ) {
                    appState.toggleDictation(fromHUD: true)
                }
                .frame(width: 68, height: 68)

                // Live streaming text + language / timer row
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        GlassStatusBadge(
                            statusText,
                            dotColor: statusDotColor,
                            pulse: appState.isRecording
                        )

                        Text(appState.activeLanguageDisplay)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.primary.opacity(0.06), in: Capsule())

                        Spacer(minLength: 4)

                        if appState.isRecording {
                            HUDDurationLabel(meter: appState.meter)
                        } else {
                            Text(appState.hotkeyPreset.displayLabel)
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Color.primary.opacity(0.07), in: Capsule())
                        }
                    }

                    // Live streaming caption line
                    Group {
                        if !currentText.isEmpty {
                            Text(TextDirectionHelper.bidiDisplay(currentText, isRTL: isRTL))
                                .font(.system(size: 14.5, weight: .medium))
                                .foregroundStyle(Color.primary)
                                .lineLimit(2)
                                .truncationMode(.head)
                                .multilineTextAlignment(isRTL ? .trailing : .leading)
                                .frame(maxWidth: .infinity, alignment: isRTL ? .trailing : .leading)
                        } else if appState.isRecording {
                            LiveWaveRibbonBridge(meter: appState.meter, height: 22)
                                .transition(.opacity)
                        } else if let toast = appState.toastMessage {
                            Text(toast)
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(GlassTokens.auraMint)
                                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        } else {
                            Text("Ready — press \(appState.hotkeyPreset.displayLabel) or tap orb")
                                .font(.system(size: 13, weight: .regular, design: .rounded))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(height: 36, alignment: isRTL && !currentText.isEmpty ? .trailing : .leading)
                }

                // Right quick glass controls
                HStack(spacing: 6) {
                    if appState.isRecording {
                        GlassIconButton(systemImage: "xmark", size: 32, help: "Cancel") {
                            appState.cancelDictation()
                        }
                    } else if !currentText.isEmpty {
                        GlassIconButton(systemImage: "doc.on.doc", size: 32, accent: GlassTokens.auraMint, help: "Copy text") {
                            appState.copyActiveText()
                        }
                    }

                    GlassIconButton(systemImage: "macwindow", size: 32, help: "Open Studio") {
                        appState.onOpenStudioWindow?()
                    }

                    GlassIconButton(systemImage: "chevron.down", size: 32, help: "Hide Floating HUD") {
                        appState.toggleHUDVisibility()
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background {
                Capsule()
                    .fill(colorScheme == .dark ? Color.black.opacity(0.28) : Color.white.opacity(0.45))
                LinearGradient(
                    colors: [
                        GlassTokens.auraLilac.opacity(appState.isRecording ? 0.16 : 0.08),
                        GlassTokens.auraRose.opacity(appState.orbState == .speaking ? 0.18 : 0.06),
                        GlassTokens.auraIce.opacity(0.10)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .clipShape(Capsule())
            }
            .glassEffect(.regular.interactive(), in: .capsule)
            .overlay {
                Capsule().strokeBorder(
                    appState.isRecording
                        ? GlassTokens.chromaticEdge(active: true, colorScheme: colorScheme)
                        : GlassTokens.specularRim(colorScheme: colorScheme),
                    lineWidth: 1.2
                )
            }
            .shadow(color: GlassTokens.auraLilac.opacity(appState.isRecording ? 0.34 : 0.14), radius: appState.isRecording ? 28 : 22, y: 10)
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.42 : 0.14), radius: 18, y: 8)
            .animation(GlassTokens.calmSpring, value: appState.isRecording)
        }
        .padding(14)
        .frame(width: 520, height: 108)
    }

    private var statusText: String {
        switch appState.orbState {
        case .idle: return "Ava"
        case .listening: return "Listening"
        case .speaking: return "Speaking"
        case .refining: return "Refining"
        case .completed: return "Done"
        }
    }

    private var statusDotColor: Color {
        switch appState.orbState {
        case .idle: return GlassTokens.auraLilac
        case .listening: return GlassTokens.auraIce
        case .speaking: return GlassTokens.auraRoseDeep
        case .refining: return GlassTokens.auraAmber
        case .completed: return GlassTokens.auraMint
        }
    }

    private func formattedDuration(_ t: TimeInterval) -> String {
        let mins = Int(t) / 60
        let secs = Int(t) % 60
        return String(format: "%02d:%02d", mins, secs)
    }
}

private struct HUDDurationLabel: View {
    @ObservedObject var meter: LiveMeterState

    var body: some View {
        let mins = Int(meter.recordingDuration) / 60
        let secs = Int(meter.recordingDuration) % 60
        Text(String(format: "%02d:%02d", mins, secs))
            .font(.system(size: 11.5, weight: .medium, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.secondary)
    }
}
