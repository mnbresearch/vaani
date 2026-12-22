import AppKit
import VaaniCore

/// Watches one modifier key system-wide.
///
/// Uses a listen-only event tap: it can see that the key went down or up but
/// cannot change or block any keystroke. A press that is combined with
/// another key (Option+E for "é", Cmd+Tab) is ignored, so normal shortcuts
/// keep working.
final class HotkeyMonitor {
    var key: TriggerKey
    var onPress: (() -> Void)?
    var onRelease: (() -> Void)?
    /// Called when another key is pressed while the trigger is held, so a
    /// dictation that was really a shortcut can be cancelled.
    var onChord: (() -> Void)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var isDown = false

    init(key: TriggerKey) { self.key = key }

    /// Needs Accessibility (or Input Monitoring) permission; returns false
    /// until the user grants it.
    @discardableResult
    func start() -> Bool {
        stop()
        let mask = (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let me = Unmanaged<HotkeyMonitor>.fromOpaque(refcon).takeUnretainedValue()
            me.handle(type: type, event: event)
            return Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                          options: .listenOnly, eventsOfInterest: CGEventMask(mask),
                                          callback: callback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            return false
        }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
        isDown = false
    }

    private func handle(type: CGEventType, event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return
        }
        if type == .keyDown {
            if isDown { DispatchQueue.main.async { self.onChord?() } }
            return
        }
        let code = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
        guard code == key.keyCode else { return }
        let flags = event.flags
        let pressed: Bool
        switch key {
        case .rightOption: pressed = flags.contains(.maskAlternate)
        case .rightCommand: pressed = flags.contains(.maskCommand)
        case .fn: pressed = flags.contains(.maskSecondaryFn)
        }
        guard pressed != isDown else { return }
        isDown = pressed
        DispatchQueue.main.async { pressed ? self.onPress?() : self.onRelease?() }
    }
}
