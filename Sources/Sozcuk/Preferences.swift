import Foundation
import SozcukCore

enum Preferences {
    private static let store = UserDefaults.standard

    static var accent: Accent {
        get { Accent(rawValue: store.string(forKey: "accent") ?? "") ?? .both }
        set { store.set(newValue.rawValue, forKey: "accent") }
    }
    static var showsBubble: Bool {
        get { store.object(forKey: "showsBubble") as? Bool ?? true }
        set { store.set(newValue, forKey: "showsBubble") }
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
