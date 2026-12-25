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

    /// Chromium tabanlı tarayıcılar adres çubuğu olmayan sade bir pencere açabilir.
    private static let chromium: Set<String> = [brave, "com.google.Chrome", "com.microsoft.edgemac", "com.vivaldi.Vivaldi"]

    static var selectedName: String {
        installed.first { $0.id == selectedID }?.name ?? "tarayıcı"
    }

    /// Aramayı Sözcük penceresi yerine tarayıcıda açar; orada tarayıcının kendi reklam engelleyicisi çalışır.
    static func openLookup(_ url: URL) {
        guard chromium.contains(selectedID), let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: selectedID) else {
            return open(url)
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.arguments = ["--app=\(url.absoluteString)"]
        // Açık tarayıcı argümanları yok sayar; yeni süreç isteği ona iletip kapanır.
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: app, configuration: configuration) { _, error in
            if error != nil { DispatchQueue.main.async { open(url) } }
        }
    }
}
