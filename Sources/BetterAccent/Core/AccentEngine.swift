import Cocoa

/// kVK_Space — physical space bar, same virtual keycode across every layout.
private let spaceKeyCode: CGKeyCode = 0x31

protocol AccentEngineOverlay: AnyObject {
    func showOverlay(candidates: [Character], selectedIndex: Int)
    func updateOverlay(selectedIndex: Int)
    func hideOverlay()
}

/// The gesture state machine: a candidate letter always types normally, with zero
/// delay. Depending on `Preferences.shared.triggerMode`, either a second Space tap
/// while still holding the letter (count-based, no timing at all) or Space landing
/// after the letter has been "held long enough" (duration-based) switches into accent
/// mode: what was already typed gets retroactively backspaced, a popup shows the
/// candidates, further Space taps cycle, and releasing the letter commits the pick.
final class AccentEngine {
    private enum State {
        case idle
        /// Letter is currently down and has been typed normally `typedCount` times
        /// (>1 if the OS's own key-repeat kicked in before Space was tapped).
        /// `since` backs the `.timing` trigger mode; `spaceTapsWhileHeld` backs `.doubleSpace`.
        case held(letter: Character, keyCode: CGKeyCode, flags: CGEventFlags, typedCount: Int, since: CFTimeInterval, spaceTapsWhileHeld: Int)
        case accentMode(letter: Character, keyCode: CGKeyCode, uppercase: Bool, candidates: [Character], index: Int)
    }

    private var state: State = .idle
    private var table: AccentTable { AccentTableStore.shared.table }
    weak var overlay: AccentEngineOverlay?
    var isEnabled = true

    /// Returns true if the event should be swallowed (not delivered to the focused app).
    func handleKeyDown(_ event: CGEvent) -> Bool {
        guard isEnabled else { return false }

        let keyCode = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
        let flags = event.flags

        if keyCode == spaceKeyCode {
            return handleSpaceDown()
        }

        switch state {
        case .idle:
            guard flags.isPlainTyping, let letter = event.typedCharacter(), let candidates = table.candidates(for: letter), !candidates.isEmpty else {
                return false
            }
            state = .held(letter: letter, keyCode: keyCode, flags: flags, typedCount: 1, since: CACurrentMediaTime(), spaceTapsWhileHeld: 0)
            return false // let it type normally — no delay, no suppression

        case .held(let letter, let heldKeyCode, let flags, let typedCount, let since, let spaceTaps):
            if keyCode == heldKeyCode {
                // OS auto-repeat of the same held letter — still just normal typing.
                state = .held(letter: letter, keyCode: heldKeyCode, flags: flags, typedCount: typedCount + 1, since: since, spaceTapsWhileHeld: spaceTaps)
                return false
            }
            // A different key was pressed — the previous letter was just normal typing, forget it.
            state = .idle
            return handleKeyDown(event)

        case .accentMode(_, let activeKeyCode, _, _, _):
            if keyCode == activeKeyCode {
                // Auto-repeat of the held letter while picking — swallow, don't re-type it.
                return true
            }
            commitAccentSelection()
            return handleKeyDown(event)
        }
    }

    /// Returns true if the event should be swallowed.
    func handleKeyUp(_ event: CGEvent) -> Bool {
        guard isEnabled else { return false }
        let keyCode = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))

        switch state {
        case .held(_, let heldKeyCode, _, _, _, _) where keyCode == heldKeyCode:
            state = .idle
            return false

        case .accentMode(_, let activeKeyCode, _, _, _) where keyCode == activeKeyCode:
            commitAccentSelection()
            return true

        default:
            return false
        }
    }

    private func handleSpaceDown() -> Bool {
        switch state {
        case .held(let letter, let keyCode, let flags, let typedCount, let since, let spaceTaps):
            switch Preferences.shared.triggerMode {
            case .doubleSpace:
                let newSpaceTaps = spaceTaps + 1
                guard newSpaceTaps >= 2 else {
                    // First tap while held: could just be a normal word-ending space.
                    // Let it type through untouched — only a second tap while still
                    // holding the same letter is unambiguous.
                    state = .held(letter: letter, keyCode: keyCode, flags: flags, typedCount: typedCount, since: since, spaceTapsWhileHeld: newSpaceTaps)
                    return false
                }
                // The first space already typed through, so undo it along with the letter(s).
                return enterAccentMode(letter: letter, keyCode: keyCode, flags: flags, undoCount: typedCount + 1)

            case .timing:
                let heldDuration = CACurrentMediaTime() - since
                let osRepeatFired = typedCount > 1
                guard osRepeatFired || heldDuration >= Preferences.shared.fallbackHoldDuration else {
                    #if DEBUG
                    log.notice("space arrived only \(heldDuration)s after \(String(letter), privacy: .public), no repeat yet — normal typing, not a gesture")
                    #endif
                    return false // let Space type normally; the letter already typed normally too
                }
                return enterAccentMode(letter: letter, keyCode: keyCode, flags: flags, undoCount: typedCount)
            }

        case .accentMode(let letter, let keyCode, let uppercase, let candidates, let index):
            let next = (index + 1) % candidates.count
            #if DEBUG
            log.notice("cycling to index \(next)")
            #endif
            state = .accentMode(letter: letter, keyCode: keyCode, uppercase: uppercase, candidates: candidates, index: next)
            overlay?.updateOverlay(selectedIndex: next)
            return true

        case .idle:
            return false
        }
    }

    private func enterAccentMode(letter: Character, keyCode: CGKeyCode, flags: CGEventFlags, undoCount: Int) -> Bool {
        let candidates = table.candidates(for: letter) ?? []
        guard !candidates.isEmpty else {
            state = .idle
            return false
        }
        #if DEBUG
        log.notice("entering accent mode for \(String(letter), privacy: .public), undoing \(undoCount) char(s)")
        #endif
        TextInjector.backspace(count: undoCount)
        let uppercase = flags.contains(.maskShift) || flags.contains(.maskAlphaShift)
        state = .accentMode(letter: letter, keyCode: keyCode, uppercase: uppercase, candidates: candidates, index: 0)
        overlay?.showOverlay(candidates: candidates, selectedIndex: 0)
        return true
    }

    private func commitAccentSelection() {
        guard case .accentMode(_, _, let uppercase, let candidates, let index) = state else { return }
        var chosen = candidates[index]
        if uppercase {
            chosen = Character(String(chosen).uppercased())
        }
        #if DEBUG
        log.notice("committing \(String(chosen), privacy: .public)")
        #endif
        TextInjector.insert(chosen)
        overlay?.hideOverlay()
        state = .idle
    }

    /// Called when the app loses track of key state (e.g. disabled mid-gesture) to avoid getting stuck.
    func reset() {
        overlay?.hideOverlay()
        state = .idle
    }
}

private extension CGEventFlags {
    /// No Cmd/Ctrl/Option — i.e. this looks like plain text entry, not a shortcut.
    var isPlainTyping: Bool {
        !contains(.maskCommand) && !contains(.maskControl) && !contains(.maskAlternate)
    }
}

private extension CGEvent {
    /// The character this keyDown would type, respecting the current keyboard layout — so this
    /// works correctly on AZERTY, QWERTY, etc. without hardcoding virtual keycodes per letter.
    func typedCharacter() -> Character? {
        var length = 0
        var chars = [UniChar](repeating: 0, count: 4)
        keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &length, unicodeString: &chars)
        guard length > 0, let scalar = Unicode.Scalar(chars[0]) else { return nil }
        return Character(scalar)
    }
}
