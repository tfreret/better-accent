import Cocoa

enum TextInjector {
    private static let source = CGEventSource(stateID: .hidSystemState)

    /// Arbitrary tag stamped on every event we synthesize, so our own CGEventTap can
    /// recognize and ignore them. Without this, injected keystrokes (backspace, the
    /// accented character) loop right back through the same global event stream we're
    /// listening on and get misread as real user input — e.g. a synthetic Backspace
    /// looks like "a different key was pressed," which force-commits the accent pick
    /// almost instantly, before the user has any chance to cycle.
    static let injectedMarker: Int64 = 0xACE0_1234

    private static func tagAsInjected(_ event: CGEvent) {
        event.setIntegerValueField(.eventSourceUserData, value: injectedMarker)
    }

    /// Injects an arbitrary unicode character directly (used for the accented
    /// character, which has no dedicated key on the keyboard).
    static func insert(_ character: Character) {
        let units = Array(String(character).utf16)
        guard
            let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
            let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false)
        else { return }

        down.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
        up.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
        tagAsInjected(down)
        tagAsInjected(up)
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    /// kVK_Delete — physical Backspace/Delete key.
    private static let deleteKeyCode: CGKeyCode = 0x33

    /// Sends `count` Backspace presses, to undo the plain letter(s) that were already
    /// typed before the user tapped Space to switch into accent mode.
    static func backspace(count: Int) {
        guard count > 0 else { return }
        for _ in 0..<count {
            guard
                let down = CGEvent(keyboardEventSource: source, virtualKey: deleteKeyCode, keyDown: true),
                let up = CGEvent(keyboardEventSource: source, virtualKey: deleteKeyCode, keyDown: false)
            else { continue }
            tagAsInjected(down)
            tagAsInjected(up)
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        }
    }
}

extension CGEvent {
    var isBetterAccentSynthesized: Bool {
        getIntegerValueField(.eventSourceUserData) == TextInjector.injectedMarker
    }
}
