//
//  GlobalHotKeyManager.swift
//  Ice
//
//  Registers a single global keyboard shortcut via Carbon HIToolbox so it fires
//  without stealing focus or leaking keystrokes to the frontmost app.
//

import Carbon.HIToolbox
import Foundation
import OSLog

/// Registers and dispatches the global Quick Search shortcut using Carbon's EventHotKey API.
@MainActor
final class GlobalHotKeyManager {
    private static let signature: OSType = 0x4943_4532 // 'ICE2'
    private static let hotKeyID: UInt32 = 1

    private var eventHandlerRef: EventHandlerRef?
    private var hotKeyRef: EventHotKeyRef?
    private var currentHotKey: HotKey?
    private var handler: (@MainActor () -> Void)?
    private var isSuspended = false
    private let logger = Logger(category: "HotKey")

    deinit {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
        }
    }

    /// Registers `hotKey` to invoke `handler` when pressed globally, or unregisters when nil.
    func register(_ hotKey: HotKey?, handler: @escaping @MainActor () -> Void) {
        self.handler = handler
        self.currentHotKey = hotKey
        applyRegistration()
    }

    /// Temporarily suspends global firing (for example while recording a new shortcut in Settings).
    func setSuspended(_ suspended: Bool) {
        guard isSuspended != suspended else {
            return
        }
        isSuspended = suspended
        applyRegistration()
    }

    /// Unregisters any active hotkey and removes the Carbon event handler.
    func unregister() {
        currentHotKey = nil
        handler = nil
        clearHotKeyRef()
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
    }

    private func applyRegistration() {
        clearHotKeyRef()
        guard !isSuspended, let hotKey = currentHotKey, hotKey.isValid else {
            return
        }
        installHandlerIfNeeded()
        let carbonID = EventHotKeyID(signature: Self.signature, id: Self.hotKeyID)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            hotKey.keyCode,
            hotKey.modifiers,
            carbonID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr, let ref {
            hotKeyRef = ref
        } else {
            logger.error("Failed to register global hotkey (status \(status, privacy: .public))")
        }
    }

    private func clearHotKeyRef() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
    }

    private func installHandlerIfNeeded() {
        guard eventHandlerRef == nil else {
            return
        }
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let callback: EventHandlerUPP = { _, event, userData in
            guard let event, let userData else {
                return OSStatus(eventNotHandledErr)
            }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            guard status == noErr,
                  hotKeyID.signature == GlobalHotKeyManager.signature,
                  hotKeyID.id == GlobalHotKeyManager.hotKeyID else {
                return OSStatus(eventNotHandledErr)
            }
            let manager = Unmanaged<GlobalHotKeyManager>.fromOpaque(userData).takeUnretainedValue()
            MainActor.assumeIsolated {
                manager.handlePressed()
            }
            return noErr
        }
        let userData = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventSpec,
            userData,
            &eventHandlerRef
        )
        if status != noErr {
            logger.error("Failed to install global hotkey handler (status \(status, privacy: .public))")
        }
    }

    private func handlePressed() {
        guard !isSuspended else {
            return
        }
        handler?()
    }
}
