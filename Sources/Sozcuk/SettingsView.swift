import ServiceManagement
import SwiftUI
import WebKit
import SozcukCore

struct SettingsView: View {
    /// Kısayol kaydedilemezse false döner.
    let applyShortcut: () -> Bool
    let applyBubble: () -> Void
    let applyAdBlocker: () -> Void
    @State private var accent = Preferences.accent
    @State private var showsBubble = Preferences.showsBubble
    @State private var shortcut = Preferences.shortcut
    @State private var launchesAtLogin = SMAppService.mainApp.status == .enabled
    @State private var browser = Browser.selectedID
    private let browsers = Browser.installed
    @State private var blocksAds = Preferences.blocksAds
    @State private var opensInBrowser = Preferences.opensInBrowser
    @State private var problem: String?
    @State private var didReset = false

    var body: some View {
        Form {
            Section("Arama") {
                Picker("Kısayol", selection: $shortcut) { ForEach(Shortcut.allCases) { Text($0.title).tag($0) } }
                    .onChange(of: shortcut) {
                        Preferences.shortcut = shortcut
                        problem = applyShortcut() ? nil : "Bu kısayolu başka bir uygulama kullanıyor. Başka birini seç."
                    }
                Toggle("Kelime seçince simge göster", isOn: $showsBubble)
                    .onChange(of: showsBubble) { Preferences.showsBubble = showsBubble; applyBubble() }
            }
            Section("Longman sayfası") {
                Toggle("Reklamları engelle", isOn: $blocksAds)
                    .onChange(of: blocksAds) { Preferences.blocksAds = blocksAds; applyAdBlocker() }
                Toggle("Seçilen kelimeyi tarayıcıda aç", isOn: $opensInBrowser)
                    .onChange(of: opensInBrowser) { Preferences.opensInBrowser = opensInBrowser }
                    .help("Otomatik telaffuz yalnız Sözcük penceresinde çalışır.")
            }
            Section("Otomatik telaffuz") {
                Picker("Otomatik telaffuz", selection: $accent) {
                    ForEach(Accent.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .onChange(of: accent) { Preferences.accent = accent }
            }
            Section("Genel") {
                Picker("Tarayıcı", selection: $browser) {
                    Text("Sistem varsayılanı").tag(Browser.systemDefault)
                    ForEach(browsers) { Text($0.name).tag($0.id) }
                }.onChange(of: browser) { Browser.selectedID = browser }
                Toggle("Mac açılınca başlat", isOn: Binding(get: { launchesAtLogin }, set: setLogin))
                LabeledContent("Longman çerezleri") {
                    Button(didReset ? "Sıfırlandı" : "Sıfırla") {
                        Task {
                            await WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
                            didReset = true
                        }
                    }.disabled(didReset)
                }
            }
            if let problem { Text(problem).foregroundStyle(.red) }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            problem = SMAppService.mainApp.status == .requiresApproval ? "Sistem Ayarları > Genel > Açılış Öğeleri'nden izin ver." : nil
        } catch {
            problem = "Açılış ayarı değiştirilemedi: \(error.localizedDescription)"
        }
        launchesAtLogin = SMAppService.mainApp.status == .enabled
        Preferences.didConfigureLogin = true
    }
}
