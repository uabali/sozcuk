import AppKit
import ServiceManagement
import SwiftUI
import SozcukCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let monitor = SelectionMonitor()
    private lazy var lookup: LookupPanel = LookupPanel(history: HistoryModel()) { [weak self] in
        SettingsView(applyShortcut: { [weak self] in
            guard let self else { return false }
            hotKeyWorks = hotKey.register(Preferences.shortcut)
            return hotKeyWorks
        }, applyBubble: { [weak self] in self?.applyBubble() },
           applyAdBlocker: { [weak self] in self?.lookup.applyAdBlocker(reload: true) })
    }
    private lazy var hotKey = HotKey()
    private var statusItem: NSStatusItem?
    private var onboarding: NSWindow?
    private var hotKeyWorks = true
    private var isReading = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if let index = CommandLine.arguments.firstIndex(of: "--selftest") {
            return SelfTest.run(output: URL(fileURLWithPath: CommandLine.arguments[index + 1]))
        }
        #endif
        // İki kopya aynı geçmiş dosyasını ezebilir ve kısayolu paylaşamaz.
        if let id = Bundle.main.bundleIdentifier,
           let other = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { $0 != .current }) {
            other.activate()
            return NSApp.terminate(nil)
        }
        NSApp.mainMenu = makeMainMenu()
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "character.book.closed", accessibilityDescription: "Sözcük")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item

        monitor.onLookup = { [weak self] in self?.lookup.lookUp($0, near: $1) }
        hotKey.onPress = { [weak self] in self?.lookUpSelection() }
        hotKeyWorks = hotKey.register(Preferences.shortcut)
        applyBubble()
        configureLoginOnce()

        if !SelectionReader.isTrusted || !Installation.isInApplications { showOnboarding() }
        // Geliştirme ve deneme için: open -a Sozcuk --args --lookup achieve
        if let index = CommandLine.arguments.firstIndex(of: "--lookup"), index + 1 < CommandLine.arguments.count {
            lookup.submitAndShow(CommandLine.arguments[index + 1])
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if SelectionReader.isTrusted { lookup.prompt() } else { showOnboarding() }
        return false
    }

    private func lookUpSelection() {
        guard !isReading else { return }
        guard SelectionReader.isTrusted else { return showOnboarding() }
        isReading = true
        let anchor = NSEvent.mouseLocation
        monitor.hide()
        Task {
            defer { isReading = false }
            let result: SelectionResult
            if let inside = await lookup.selectionIfKey() {
                result = inside.isEmpty ? .none : .text(inside)
            } else {
                result = await SelectionReader.readForShortcut()
            }
            switch result {
            case .secure: lookup.prompt("Parola alanları okunmaz.", near: anchor)
            case .none: lookup.prompt("Seçili metin bulunamadı.", near: anchor)
            case .text(let raw):
                switch QueryNormalizer.normalize(raw) {
                case .query(let query): lookup.lookUp(query, near: anchor)
                case .tooLong: lookup.prompt("Seçim çok uzun. En çok \(QueryNormalizer.maxWords) kelime seç.", near: anchor)
                case .empty, .notAWord: lookup.prompt("Seçim bir kelimeye benzemiyor.", near: anchor)
                }
            }
        }
    }

    private func applyBubble() { Preferences.showsBubble ? monitor.start() : monitor.stop() }

    /// Açılışta başlama yalnız bir kez, uygulama kalıcı yerindeyken açılır; sonrası kullanıcının ayarıdır.
    private func configureLoginOnce() {
        guard Installation.isInApplications, !Preferences.didConfigureLogin else { return }
        do {
            try SMAppService.mainApp.register()
            Preferences.didConfigureLogin = true
        } catch { NSLog("Açılışta başlatma ayarlanamadı: %@", error.localizedDescription) }
    }

    // MARK: Menü

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if !SelectionReader.isTrusted {
            menu.addItem(makeItem("Erişilebilirlik izni gerekli…", #selector(showOnboarding)))
            menu.addItem(.separator())
        }
        menu.addItem(makeItem("Kelime ara…", #selector(typeWord)))
        let hint = NSMenuItem(title: hotKeyWorks ? "Seçimi ara: \(Preferences.shortcut.title)" : "\(Preferences.shortcut.title) kullanımda",
                              action: nil, keyEquivalent: "")
        hint.isEnabled = false
        menu.addItem(hint)
        menu.addItem(.separator())
        menu.addItem(makeItem("Kelime geçmişi", #selector(showHistory)))
        menu.addItem(makeItem("Ayarlar…", #selector(showSettings), ","))
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Sözcük'ten Çık", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
    }

    private func makeItem(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    /// Dock'ta görünmeyen uygulamada kopyala/yapıştır kısayolları bu menüden çalışır.
    private func makeMainMenu() -> NSMenu {
        let edit = NSMenu(title: "Düzen")
        edit.addItem(withTitle: "Geri Al", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Kes", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Kopyala", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Yapıştır", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Tümünü Seç", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let window = NSMenu(title: "Pencere")
        window.addItem(withTitle: "Kapat", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let main = NSMenu()
        for submenu in [NSMenu(title: "Sözcük"), edit, window] {
            let item = NSMenuItem()
            item.submenu = submenu
            main.addItem(item)
        }
        return main
    }

    // MARK: Pencereler

    @objc private func typeWord() { lookup.prompt() }

    @objc private func showHistory() { lookup.showTab(.history) }
    @objc private func showSettings() { lookup.showTab(.settings) }

    @objc private func showOnboarding() {
        if onboarding?.isVisible != true {
            let view = OnboardingView { [weak self] in self?.onboarding?.close() }
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.styleMask = [.titled, .closable]
            window.title = "Sözcük"
            window.isReleasedWhenClosed = false
            window.center()
            onboarding = window
        }
        NSApp.activate()
        onboarding?.makeKeyAndOrderFront(nil)
    }
}
