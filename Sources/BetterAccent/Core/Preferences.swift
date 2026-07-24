import Foundation

/// How AccentEngine decides a hold-and-tap-Space is deliberate rather than normal typing.
enum TriggerMode: String, CaseIterable, Identifiable {
    /// The first Space tap while holding a letter always passes through untouched (so a
    /// normal word-ending space is never affected); only a *second* tap while still holding
    /// the same letter counts as the trigger. Nobody presses Space twice without releasing
    /// the letter in between during normal typing, so this needs no timing/calibration at all.
    case doubleSpace
    /// The original design: Space triggers immediately once the OS's own key-repeat has
    /// fired for that letter (or, as a fallback, once a tunable duration has elapsed).
    /// Reacts on the very first tap, but — being duration-based — can occasionally
    /// misfire on fast typists whose normal typing rhythm overlaps the threshold.
    case timing

    var id: String { rawValue }

    var label: String {
        switch self {
        case .doubleSpace: return "Double Space"
        case .timing: return "Hold Duration"
        }
    }

    var detail: String {
        switch self {
        case .doubleSpace: return "Tap Space twice while holding the letter. Never conflicts with normal typing, no tuning needed."
        case .timing: return "Tap Space once, after holding the letter briefly. Reacts faster, but fast typists may need to tune the delay below."
        }
    }
}

/// User-tunable settings, persisted to UserDefaults. Shared singleton so SwiftUI (Settings)
/// and the engine both read live values with no extra plumbing.
final class Preferences: ObservableObject {
    static let shared = Preferences()

    private enum Keys {
        static let fallbackHoldDuration = "fallbackHoldDuration"
        static let hasCompletedOnboarding = "hasCompletedOnboarding"
        static let triggerMode = "triggerMode"
    }

    /// Safety-net duration (seconds) for users with key-repeat disabled or very slow —
    /// see AccentEngine for the primary OS-repeat-based gate this backs up. Only used
    /// when `triggerMode == .timing`.
    @Published var fallbackHoldDuration: Double {
        didSet { UserDefaults.standard.set(fallbackHoldDuration, forKey: Keys.fallbackHoldDuration) }
    }

    @Published var hasCompletedOnboarding: Bool {
        didSet { UserDefaults.standard.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding) }
    }

    @Published var triggerMode: TriggerMode {
        didSet { UserDefaults.standard.set(triggerMode.rawValue, forKey: Keys.triggerMode) }
    }

    private init() {
        let saved = UserDefaults.standard.object(forKey: Keys.fallbackHoldDuration) as? Double
        fallbackHoldDuration = saved ?? 0.5
        hasCompletedOnboarding = UserDefaults.standard.bool(forKey: Keys.hasCompletedOnboarding)
        let savedMode = UserDefaults.standard.string(forKey: Keys.triggerMode).flatMap { TriggerMode(rawValue: $0) }
        triggerMode = savedMode ?? .doubleSpace
    }
}
