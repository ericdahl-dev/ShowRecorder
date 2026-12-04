import Foundation
import Recording
import Testing

/// ShowKit owns the Appearance wording and the stored setting since 0.7.0 (ShowKit#34). A choice ShowRecorder stored
/// before then (`"appearanceMode"` in UserDefaults, through `save()`) still reads back as the same mode, and Settings
/// shows the same words.
@Suite("A stored Appearance choice survives ShowKit owning it")
struct StoredAppearanceTests {
    func defaults() -> UserDefaults {
        let name = "StoredAppearanceTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test("A value stored the way ShowRecorder stored it reads back", arguments: [
        ("system", AppearanceMode.system), ("dark", .dark), ("sunlight", .sunlight),
    ])
    func storedValue(raw: String, mode: AppearanceMode) {
        let defaults = defaults()
        defaults.set(raw, forKey: "appearanceMode")
        #expect(AppearanceMode.load(from: defaults) == mode)
    }

    @Test("save() still writes the same key and value", arguments: AppearanceMode.allCases)
    func saveWritesTheSameKey(mode: AppearanceMode) {
        let defaults = defaults()
        mode.save(to: defaults)
        #expect(defaults.string(forKey: "appearanceMode") == mode.rawValue)
        #expect(AppearanceMode.load(from: defaults) == mode)
    }

    @Test("Nothing stored, or an unknown value, is System")
    func fallback() {
        let defaults = defaults()
        #expect(AppearanceMode.load(from: defaults) == .system)
        defaults.set("neon", forKey: "appearanceMode")
        #expect(AppearanceMode.load(from: defaults) == .system)
    }

    @Test("Settings shows the same names and footnotes as before")
    func wording() {
        #expect(AppearanceMode.allCases.map(\.title) == ["System", "Dark", "Sunlight"])
        #expect(AppearanceMode.system.footnote == "Follows the device's light or dark setting.")
        #expect(AppearanceMode.dark.footnote == "A dark screen for a dark room.")
        #expect(AppearanceMode.sunlight.footnote
            == "White background, black text and strong colors, for a bright stage or outdoors.")
    }
}
