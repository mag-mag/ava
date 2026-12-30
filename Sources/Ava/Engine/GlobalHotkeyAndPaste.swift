import Foundation
import AppKit
import Carbon.HIToolbox

// MARK: - Global Hotkey Presets (Carbon RegisterEventHotKey — no Input Monitoring permission needed)

public enum HotkeyPreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case optionSpace = "option_space"
    case controlSpace = "control_space"
    case commandShiftSpace = "cmd_shift_space"
    case optionD = "option_d"

    public var id: String { rawValue }

    public var displayLabel: String {
        switch self {
        case .optionSpace: return "⌥ Space"
        case .controlSpace: return "⌃ Space"
        case .commandShiftSpace: return "⌘⇧ Space"
        case .optionD: return "⌥ D"
        }
    }

    var keyCode: UInt32 {
        switch self {
        case .optionSpace, .controlSpace, .commandShiftSpace: return UInt32(kVK_Space)
        case .optionD: return UInt32(kVK_ANSI_D)
        }
    }

    var modifiers: UInt32 {
        switch self {
        case .optionSpace, .optionD: return UInt32(optionKey)
        case .controlSpace: return UInt32(controlKey)
        case .commandShiftSpace: return UInt32(cmdKey | shiftKey)
        }
    }
}

@MainActor
public final class GlobalHotkeyManager {
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var onTrigger: (() -> Void)?

    public init() {}

    public func register(preset: HotkeyPreset, handler: @escaping () -> Void) {
        unregister()
        self.onTrigger = handler

        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData -> OSStatus in
                guard let userData else { return noErr }
                let mgr = Unmanaged<GlobalHotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                Task { @MainActor in
                    mgr.onTrigger?()
                }
                return noErr
            },
            1,
            &eventSpec,
            selfPtr,
            &eventHandlerRef
        )

        let hotKeyID = EventHotKeyID(signature: OSType(0x4156415F), id: 1) // 'AVA_'
        RegisterEventHotKey(
            preset.keyCode,
            preset.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    public func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
    }

    isolated deinit {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let eventHandlerRef { RemoveEventHandler(eventHandlerRef) }
    }
}

// MARK: - Smart Clipboard & Paste-into-Active-App Helper

@MainActor
public enum TextInsertionService {
    public static var hasAccessibilityPermission: Bool {
        AXIsProcessTrusted()
    }

    public static func requestAccessibilityPermission() {
        let key = "AXTrustedCheckOptionPrompt" as CFString
        let options = [key: kCFBooleanTrue!] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    public static func copyToClipboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    /// Copies text to clipboard and — if Accessibility is granted — pastes it directly into the currently focused app via Cmd+V.
    /// Returns true if auto-paste was triggered, false if only copied to clipboard.
    @discardableResult
    public static func pasteIntoFrontmostApp(_ text: String) -> Bool {
        copyToClipboard(text)
        guard hasAccessibilityPermission else { return false }

        // Dispatch synthetic Cmd+V after brief delay so pasteboard settles
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            let source = CGEventSource(stateID: .hidSystemState)
            let vKey = CGKeyCode(kVK_ANSI_V)
            if let keyDown = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: true),
               let keyUp = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: false) {
                keyDown.flags = .maskCommand
                keyUp.flags = .maskCommand
                keyDown.post(tap: .cghidEventTap)
                keyUp.post(tap: .cghidEventTap)
            }
        }
        return true
    }
}
