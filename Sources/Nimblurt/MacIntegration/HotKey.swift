import Carbon.HIToolbox
import Foundation

enum TalkKey: String, Codable, CaseIterable {
    case controlOptionSpace
    case optionSpace
    case optionShiftSpace
    case controlShiftSpace
    case controlShiftD

    static let standard = TalkKey.controlOptionSpace

    var title: String {
        switch self {
        case .controlOptionSpace: "⌃⌥Space"
        case .optionSpace: "⌥Space"
        case .optionShiftSpace: "⌥⇧Space"
        case .controlShiftSpace: "⌃⇧Space"
        case .controlShiftD: "⌃⇧D"
        }
    }

    fileprivate var code: UInt32 {
        UInt32(self == .controlShiftD ? kVK_ANSI_D : kVK_Space)
    }

    fileprivate var modifiers: UInt32 {
        switch self {
        case .controlOptionSpace: UInt32(controlKey | optionKey)
        case .optionSpace: UInt32(optionKey)
        case .optionShiftSpace: UInt32(optionKey | shiftKey)
        case .controlShiftSpace, .controlShiftD: UInt32(controlKey | shiftKey)
        }
    }
}

@MainActor
final class TalkShortcut {
    private var handle: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var gesture = TalkGesture(toggle: false)
    private var pendingFinish: Task<Void, Never>?
    private var perform: ((TalkGesture.Action) -> Void)?
    private let identifier = EventHotKeyID(signature: 0x4E4D_4252, id: .random(in: 1 ... .max))  // NMBR

    func register(
        _ key: TalkKey,
        toggle: Bool,
        onStart: @escaping () -> Void,
        onFinish: @escaping () -> Void,
        onLock: @escaping () -> Void
    ) throws {
        unregister()
        var events = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        let target = GetApplicationEventTarget()
        let status = InstallEventHandler(
            target, receiveHotKey, events.count, &events,
            Unmanaged.passUnretained(self).toOpaque(), &handler
        )
        guard status == noErr else { throw ShortcutError(key: key, status: status) }

        let result = RegisterEventHotKey(
            key.code, key.modifiers, identifier, target, OptionBits(kEventHotKeyExclusive), &handle
        )
        guard result == noErr else {
            unregister()
            throw ShortcutError(key: key, status: result)
        }
        gesture = TalkGesture(toggle: toggle)
        perform = { [weak self] action in
            switch action {
            case .start:
                onStart()
                if toggle { onLock() }
            case .lock: onLock()
            case .finish: onFinish()
            case .waitForSecondTap:
                self?.pendingFinish = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(300))
                    guard !Task.isCancelled, let self, let action = self.gesture.expire() else { return }
                    self.perform?(action)
                }
            }
        }
    }

    func reset() {
        pendingFinish?.cancel()
        pendingFinish = nil
        gesture.reset()
    }

    func unregister() {
        reset()
        if let handle { UnregisterEventHotKey(handle) }
        if let handler { RemoveEventHandler(handler) }
        handle = nil
        handler = nil
        perform = nil
    }

    deinit {
        MainActor.assumeIsolated { unregister() }
    }

    fileprivate func handleEvent(_ id: EventHotKeyID, down: Bool, time: TimeInterval) -> OSStatus {
        guard id.signature == identifier.signature, id.id == identifier.id else {
            return OSStatus(eventNotHandledErr)
        }
        let action = down ? gesture.press(at: time) : gesture.release(at: time)
        if let action {
            pendingFinish?.cancel()
            perform?(action)
        }
        return noErr
    }
}

private func receiveHotKey(
    _ next: EventHandlerCallRef?, _ event: EventRef?, _ context: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event, let context else { return OSStatus(eventNotHandledErr) }
    var id = EventHotKeyID()
    let status = GetEventParameter(
        event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
        nil, MemoryLayout<EventHotKeyID>.size, nil, &id
    )
    guard status == noErr else { return status }

    let shortcut = Unmanaged<TalkShortcut>.fromOpaque(context).takeUnretainedValue()
    let down = GetEventKind(event) == kEventHotKeyPressed
    let time = GetEventTime(event)
    // The application event target delivers both events synchronously on the main thread.
    return MainActor.assumeIsolated {
        shortcut.handleEvent(id, down: down, time: time)
    }
}

private struct ShortcutError: LocalizedError {
    let key: TalkKey
    let status: OSStatus

    var errorDescription: String? {
        if status == eventHotKeyExistsErr {
            return "\(key.title) is already in use. Choose another shortcut."
        }
        return "macOS couldn’t register \(key.title) (\(status)). Choose another shortcut."
    }
}
