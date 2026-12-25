import Foundation
import SozcukCore

enum Preferences {
    private static let store = UserDefaults.standard

    /// Otomatik telaffuz. Varsayılan kapalı: ses yalnız düğmeye basılınca çalar.
    static var accent: Accent {
        get { Accent(rawValue: store.string(forKey: "accent") ?? "") ?? .off }
        set { store.set(newValue.rawValue, forKey: "accent") }
    }
    static var showsBubble: Bool {
        get { store.object(forKey: "showsBubble") as? Bool ?? true }
        set { store.set(newValue, forKey: "showsBubble") }
    }
    static var blocksAds: Bool {
        get { store.object(forKey: "blocksAds") as? Bool ?? true }
        set { store.set(newValue, forKey: "blocksAds") }
    }
    /// Seçilen kelime Sözcük penceresi yerine tarayıcıda açılır.
    static var opensInBrowser: Bool {
        get { store.bool(forKey: "opensInBrowser") }
        set { store.set(newValue, forKey: "opensInBrowser") }
    }
    static var shortcut: Shortcut {
        get { Shortcut(rawValue: store.string(forKey: "shortcut") ?? "") ?? .optionD }
        set { store.set(newValue.rawValue, forKey: "shortcut") }
    }
    static var didConfigureLogin: Bool {
        get { store.bool(forKey: "didConfigureLogin") }
        set { store.set(newValue, forKey: "didConfigureLogin") }
    }
}
