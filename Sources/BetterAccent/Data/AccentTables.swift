import Foundation

/// A bundled, read-only starting point (e.g. "French"). Users import one or more
/// presets into their live `AccentTable`, then edit it freely — presets are just seeds.
struct AccentPreset: Decodable, Identifiable {
    let id: String
    let name: String
    let letters: [String: [String]]
}

/// The live, user-editable table the engine actually reads from.
/// Order of the array for each letter is both the default pick (index 0)
/// and the cycle order on repeated Space taps.
struct AccentTable {
    private(set) var lettersToCandidates: [Character: [Character]]

    init(lettersToCandidates: [Character: [Character]] = [:]) {
        self.lettersToCandidates = lettersToCandidates
    }

    func candidates(for letter: Character) -> [Character]? {
        let base = Character(letter.lowercased())
        return lettersToCandidates[base]
    }

    mutating func merge(preset: AccentPreset) {
        for (letterString, variants) in preset.letters {
            guard let letter = letterString.first else { continue }
            let existing = lettersToCandidates[letter] ?? []
            var merged = existing
            for variant in variants.compactMap({ $0.first }) where !merged.contains(variant) {
                merged.append(variant)
            }
            lettersToCandidates[letter] = merged
        }
    }

    mutating func setCandidates(_ candidates: [Character], for letter: Character) {
        lettersToCandidates[letter] = candidates
    }

    /// True if every character this preset defines is already present in the live table —
    /// used to show "already added" in Settings rather than tracking separate enabled state.
    func fullyContains(preset: AccentPreset) -> Bool {
        for (letterString, variants) in preset.letters {
            guard let letter = letterString.first else { continue }
            let existing = lettersToCandidates[letter] ?? []
            for variant in variants.compactMap({ $0.first }) where !existing.contains(variant) {
                return false
            }
        }
        return true
    }
}

enum PresetLoader {
    static func load(id: String) -> AccentPreset? {
        // SwiftPM's `.copy("Resources/Presets")` rule copies the "Presets" directory itself
        // into the resource bundle root — so the file ends up at "Presets/<id>.json", not
        // "Resources/Presets/<id>.json".
        guard let url = Bundle.module.url(forResource: id, withExtension: "json", subdirectory: "Presets") else {
            log.error("preset '\(id, privacy: .public)' not found in resource bundle")
            return nil
        }
        guard let data = try? Data(contentsOf: url) else {
            log.error("preset '\(id, privacy: .public)' found but unreadable at \(url.path, privacy: .public)")
            return nil
        }
        return try? JSONDecoder().decode(AccentPreset.self, from: data)
    }

    /// Every preset bundled with the app, for listing in Settings. Adding a new language
    /// is just dropping another `Resources/Presets/<code>.json` file — no code change needed.
    static func listAvailable() -> [AccentPreset] {
        guard let urls = Bundle.module.urls(forResourcesWithExtension: "json", subdirectory: "Presets") else {
            return []
        }
        return urls.compactMap { url in
            guard let data = try? Data(contentsOf: url) else { return nil }
            return try? JSONDecoder().decode(AccentPreset.self, from: data)
        }.sorted { $0.name < $1.name }
    }
}

enum AccentStore {
    private static var configURL: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BetterAccent", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("accents.json")
    }()

    /// Loads the user's saved table, or seeds it from the French preset on first launch.
    static func loadOrSeed() -> AccentTable {
        if let data = try? Data(contentsOf: configURL),
           let raw = try? JSONDecoder().decode([String: [String]].self, from: data) {
            var table = AccentTable()
            for (letterString, variants) in raw {
                guard let letter = letterString.first else { continue }
                table.setCandidates(variants.compactMap { $0.first }, for: letter)
            }
            return table
        }

        var table = AccentTable()
        if let preset = PresetLoader.load(id: "fr") {
            table.merge(preset: preset)
        }
        save(table)
        return table
    }

    static func save(_ table: AccentTable) {
        let raw: [String: [String]] = Dictionary(uniqueKeysWithValues: table.lettersToCandidates.map { letter, variants in
            (String(letter), variants.map { String($0) })
        })
        guard let data = try? JSONEncoder().encode(raw) else { return }
        try? data.write(to: configURL)
    }
}
