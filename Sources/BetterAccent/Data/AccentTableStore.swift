import Combine

/// Single shared source of truth for the live, user-editable accent table — read by
/// `AccentEngine` on every keystroke and mutated by the Settings UI when the user adds
/// a language preset. Using one shared instance means Settings changes apply immediately,
/// with no restart and no plumbing needed between AppKit and SwiftUI.
final class AccentTableStore: ObservableObject {
    static let shared = AccentTableStore()

    @Published private(set) var table: AccentTable

    private init() {
        table = AccentStore.loadOrSeed()
    }

    func merge(preset: AccentPreset) {
        table.merge(preset: preset)
        AccentStore.save(table)
    }
}
