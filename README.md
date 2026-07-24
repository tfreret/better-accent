# BetterAccent

A tiny, free, open-source macOS menu-bar tool for typing accented characters —
without the built-in press-and-hold-then-pick-a-number popup.

Hold a candidate letter (e.g. `e`), tap **Space twice** without releasing it to
bring up a small popup with that letter's accent variants (most frequent one
pre-selected), keep tapping Space to cycle, release the letter to commit. If
you never double-tap Space, the letter and space just type normally — the
first Space tap while holding a letter always passes straight through, so
ordinary typing (including short words like "je", "que") is never affected.

There's also an alternative single-tap "Hold Duration" trigger mode
(Settings → Trigger Method) for anyone who prefers reacting on the very first
Space tap after a brief hold, at the cost of needing to tune the delay to your
own typing speed.

## Status

Working MVP. French accents only for now (`é è ê ë`, `à â æ`, `î ï`, `ô œ`,
`ù û ü`, `ç`, `ÿ`), but presets and the underlying accent table are
already fully data-driven — see [Adding a language](#adding-a-language).

## Why

macOS's built-in accent picker requires holding a key, waiting, then pressing
a number. This mirrors the much faster PowerToys "Quick Accent" flow from
Windows, as a small native app instead of an Electron/cross-platform tool.

## First run

On first launch (or any time a required permission is missing), a setup
window walks through everything the app needs:

- **Accessibility** permission — lets BetterAccent adjust keystrokes
- **Input Monitoring** permission — a *separate* permission macOS requires to
  receive key events at all (Accessibility alone isn't enough)
- **macOS's own Press-and-Hold accent menu** should be disabled, or it can pop
  up on its own while you're holding a letter, independently of BetterAccent —
  there's a one-click "Disable it" button for this

Reopen this any time from the menu bar icon → **Setup Guide…**.

## Settings

Menu bar icon → **Settings…** lets you:
- Add a language's accents to your live, personal accent table (this only
  ever adds, never removes or reorders what you already have)
- Switch between the Double Space and Hold Duration trigger modes, and tune
  the latter's delay

## Requirements

- macOS 13+
- Accessibility + Input Monitoring permissions (see First run above). The app
  is not sandboxed and is not on the Mac App Store, since sandboxed apps
  can't use the low-level keyboard APIs this depends on.

## Building

```sh
swift build                     # debug build, run with `swift run`
./scripts/create-dev-cert.sh    # one-time: stable local signing identity,
                                 # so permission grants survive rebuilds
./scripts/build-app.sh          # packages a real BetterAccent.app into dist/
open dist/BetterAccent.app
```

`swift build` (debug) enables verbose diagnostic logging via `#if DEBUG`;
`swift build -c release` (what `build-app.sh` uses) compiles that logging out
entirely — not just filtered, actually absent from the binary — so the
shipped app has zero logging overhead. Watch logs live during development
with:

```sh
log stream --predicate 'subsystem == "com.tomfreret.betteraccent"' --style compact
```

## How it works

- `Core/EventTap.swift` — a `CGEventTap` listening for key down/up globally.
- `Core/AccentEngine.swift` — the hold/double-space (or hold-duration)/cycle/
  release state machine.
- `Core/TextInjector.swift` — synthesizes the keystrokes to type the chosen
  accented character or backspace what was already typed; tags its own
  synthetic events so the tap doesn't loop back and reprocess them.
- `Core/PermissionsChecker.swift` — Accessibility/Input Monitoring/
  Press-and-Hold status checks, shared by the onboarding window and startup.
- `Core/Preferences.swift` — user settings (trigger mode, delay), backed by
  UserDefaults.
- `Data/AccentTables.swift` / `AccentTableStore.swift` — loads bundled
  language presets (`Resources/Presets/*.json`) and merges them into the
  user's own live table, stored at
  `~/Library/Application Support/BetterAccent/accents.json`.
- `UI/OverlayPanel.swift` — a borderless, non-activating `NSPanel` so the
  popup never steals keyboard focus.
- `UI/OnboardingView.swift`, `UI/SettingsView.swift` — the two SwiftUI windows
  described above.

## Adding a language

Drop a new `Resources/Presets/<code>.json` file, e.g.:

```json
{
  "id": "es",
  "name": "Spanish",
  "letters": {
    "n": ["ñ"],
    "a": ["á"]
  }
}
```

It'll automatically show up in Settings — no code changes needed.

## Roadmap

- [ ] Launch at login (`SMAppService`)
- [ ] Signed + notarized release build (currently local-dev-cert only)
- [ ] Automated tests for the `AccentEngine` state machine
- [ ] App icon

## License

MIT — see [LICENSE](LICENSE).
