import AppKit

/// "Tarayıcıda aç" ve dış bağlantılar için kullanılacak tarayıcı.
struct Browser: Identifiable, Hashable {
    static let systemDefault = "system"
    private static let brave = "com.brave.Browser"
    let id: String
    let name: String

    static var installed: [Browser] {
        var seen = Set<String>()
        return NSWorkspace.shared.urlsForApplications(toOpen: URL(string: "https://example.com")!).compactMap { url in
            guard let id = Bundle(url: url)?.bundleIdentifier, seen.insert(id).inserted else { return nil }
            return Browser(id: id, name: FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: ""))
        }.sorted { $0.name < $1.name }
    }

    /// Seçim yapılmadıysa Brave kuruluysa Brave, değilse sistemin varsayılanı.
    static var selectedID: String {
        get {
            if let saved = UserDefaults.standard.string(forKey: "browser") {
                return NSWorkspace.shared.urlForApplication(withBundleIdentifier: saved) == nil ? systemDefault : saved
            }
            return NSWorkspace.shared.urlForApplication(withBundleIdentifier: brave) == nil ? systemDefault : brave
        }
        set { UserDefaults.standard.set(newValue, forKey: "browser") }
    }

    static func open(_ url: URL) {
        guard selectedID != systemDefault, let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: selectedID) else {
            NSWorkspace.shared.open(url)
            return
        }
        NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }
}
