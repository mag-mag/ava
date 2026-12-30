import SwiftUI
import AppKit

// MARK: - Ava Native macOS App Entrypoint

@main
struct AvaApp: App {
    @NSApplicationDelegateAdaptor(AvaAppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState()

    var body: some Scene {
        Window("Ava — Liquid Glass Voice Studio", id: "studio") {
            StudioWindowView(appState: appState)
                .onAppear {
                    appDelegate.attach(appState: appState)
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unifiedCompact)
        .defaultSize(width: 1020, height: 680)

        MenuBarExtra {
            MenuBarPopoverView(appState: appState)
                .onAppear {
                    appDelegate.attach(appState: appState)
                }
        } label: {
            Image(systemName: appState.isRecording ? "waveform.circle.fill" : "waveform")
                .symbolRenderingMode(.hierarchical)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AvaAppDelegate: NSObject, NSApplicationDelegate {
    private var hudController: FloatingHUDPanelController?
    private weak var appState: AppState?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func attach(appState: AppState) {
        guard self.appState !== appState else { return }
        self.appState = appState
        let hud = FloatingHUDPanelController(appState: appState)
        self.hudController = hud

        appState.onShowHUD = { [weak hud] in
            hud?.show()
        }
        appState.onHideHUD = { [weak hud] in
            hud?.hide()
        }
        appState.onOpenStudioWindow = {
            NSApp.activate(ignoringOtherApps: true)
            if let window = NSApp.windows.first(where: { !($0 is NSPanel) && $0.canBecomeMain }) {
                window.makeKeyAndOrderFront(nil)
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep running in the menu bar & listening to global hotkey when Studio window is closed!
        false
    }
}
