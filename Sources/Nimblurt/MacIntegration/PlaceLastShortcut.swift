import Carbon.HIToolbox
import Foundation

@MainActor
final class PlaceLastShortcut {
    struct PressState {
        private var held = false

        mutating func shouldFire(down: Bool) -> Bool {
            defer { held = down }
            return down && !held
        }
    }

    private let identifier = EventHotKeyID(signature: 0x4E4D_5056, id: 1)  // NMPV
    private var handle: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var state = PressState()
    private var onPress: (() -> Void)?

    func register(onPress: @escaping () -> Void) throws {
        unregister()
        let target = GetApplicationEventTarget()
        var events = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        let status = InstallEventHandler(
            target, receivePlaceLast, events.count, &events, Unmanaged.passUnretained(self).toOpaque(),
            &handler
        )
        guard status == noErr else { throw RegistrationError(status: status) }
        let result = RegisterEventHotKey(
            UInt32(kVK_ANSI_V), UInt32(controlKey | optionKey), identifier,
            target, OptionBits(kEventHotKeyExclusive), &handle
        )
        guard result == noErr else {
            unregister()
            throw RegistrationError(status: result)
        }
        self.onPress = onPress
    }

    func unregister() {
        if let handle { UnregisterEventHotKey(handle) }
        if let handler { RemoveEventHandler(handler) }
        handle = nil
        handler = nil
        onPress = nil
        state = PressState()
    }

    isolated deinit { unregister() }

    fileprivate func receive(_ id: EventHotKeyID, down: Bool) -> OSStatus {
        guard id.signature == identifier.signature, id.id == identifier.id else {
            return OSStatus(eventNotHandledErr)
        }
        if state.shouldFire(down: down) { onPress?() }
        return noErr
    }

    private struct RegistrationError: LocalizedError {
        let status: OSStatus

        var errorDescription: String? {
            if status == eventHotKeyExistsErr { return "⌃⌥V is already in use by another app." }
            return "macOS couldn’t register ⌃⌥V (\(status))."
        }
    }
}

private func receivePlaceLast(
    _ next: EventHandlerCallRef?, _ event: EventRef?, _ context: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event, let context else { return OSStatus(eventNotHandledErr) }
    var id = EventHotKeyID()
    let status = GetEventParameter(
        event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
        nil, MemoryLayout<EventHotKeyID>.size, nil, &id
    )
    guard status == noErr else { return status }
    let shortcut = Unmanaged<PlaceLastShortcut>.fromOpaque(context).takeUnretainedValue()
    let down = GetEventKind(event) == kEventHotKeyPressed
    return MainActor.assumeIsolated { shortcut.receive(id, down: down) }
}
