import AppKit
import SwiftUI
import WebKit
import SozcukCore

@MainActor
final class LookupModel: ObservableObject {
    @Published var tab: LookupTab = .dictionary
    @Published var isEmpty = true
    var showsDictionaryPage: Bool { !isEmpty && error == nil }
    var showsPage: Bool { tab == .dictionary && showsDictionaryPage }
    @Published var word = ""
    /// Kullanıcı yazarken sayfa başlığı arama alanını ezmesin.
    var isEditing = false
    @Published var isLoading = false
    @Published var error: String?
    @Published var notice: String?
    @Published var isPinned = false
    @Published var canGoBack = false
    @Published var hasBritish = false
    @Published var hasAmerican = false
    @Published var focusRequest = 0
}

/// Bizim çerçevemiz içinde gerçek Longman sayfasını gösterir.
@MainActor
final class LookupPanel: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    let model = LookupModel()
    private let history: HistoryModel
    var onEntry: ((String) -> Void)?
    var onPlayback: (([String]) -> Void)?
    let webView: WKWebView
    let panel: NSPanel
    private var monitors: [Any] = []
    private var lastQuery = ""
    private var lastURL: URL?
    /// Geri gitme ve yenileme: geçmişe yazılmaz, ses çalınmaz.
    private var isRevisit = false
    private var adBlocking: Task<Void, Never>?
    private var loadGeneration = 0
    private static let world = WKContentWorld.world(name: "Sozcuk")

    init(history: HistoryModel, defaults: UserDefaults? = .standard, settings: @escaping () -> SettingsView) {
        self.history = history
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.mediaTypesRequiringUserActionForPlayback = []
        webView = WKWebView(frame: .zero, configuration: configuration)
        panel = KeyablePanel(defaults: defaults)
        super.init()

        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.readyScript, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: Self.world))
        webView.configuration.userContentController.add(self, contentWorld: Self.world, name: "ready")
        applyAdBlocker()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true

        let host = NSHostingView(rootView: LookupView(model: model, actions: self, history: history, settings: settings))
        host.sizingOptions = []
        host.safeAreaRegions = []
        panel.contentView = host
    }

    /// Maddeyi başa kaydırır ve hangi seslerin olduğunu bildirir. İçerik okunmaz, yalnız başlık alınır.
    private static let readyScript = """
    (() => {
      let touched = false;
      ['wheel', 'keydown', 'mousedown', 'touchstart'].forEach(e => addEventListener(e, () => { touched = true; }, { passive: true, capture: true }));
      const scroll = () => {
        const entry = document.querySelector('.dictentry') || document.querySelector('.didyoumean');
        if (entry && !touched) window.scrollTo(0, Math.max(0, entry.getBoundingClientRect().top + scrollY - 12));
      };
      scroll();
      addEventListener('load', () => { scroll(); setTimeout(scroll, 600); });
      const report = () => webkit.messageHandlers.ready.postMessage({
        title: document.title,
        british: !!document.querySelector('.dictentry .speaker.brefile'),
        american: !!document.querySelector('.dictentry .speaker.amefile')
      });
      report();
      // Geri gidince sayfa bellekten gelir ve bu betik yeniden çalışmaz.
      addEventListener('pageshow', e => { if (e.persisted) report(); });
    })();
    """

    /// Ayar değişince kuralları yeniler; açık sayfa varsa yeniden yükler.
    func applyAdBlocker(reload: Bool = false) {
        let controller = webView.configuration.userContentController
        let previous = adBlocking
        adBlocking = Task {
            await previous?.value
            await AdBlocker.apply(Preferences.blocksAds, to: controller)
            if reload, model.showsDictionaryPage { webView.reload() }
        }
    }

    // MARK: Gösterme

    func selectTab(_ tab: LookupTab) {
        guard model.tab != tab else { return }
        panel.makeFirstResponder(nil)
        model.tab = tab
    }

    func showTab(_ tab: LookupTab) {
        selectTab(tab)
        show(near: nil)
    }

    func lookUp(_ query: String, near anchor: CGPoint? = nil) {
        if Preferences.opensInBrowser {
            if !model.isPinned { close() }
            history.record(query)
            return Browser.openLookup(Longman.searchURL(for: query))
        }
        show(near: anchor)
        search(query)
    }

    func search(_ query: String) {
        selectTab(.dictionary)
        panel.makeFirstResponder(nil)
        lastQuery = query
        model.word = query
        model.notice = nil
        model.isEmpty = false
        load(Longman.searchURL(for: query))
    }

    /// Seçim yoksa ya da aranamıyorsa: açıklama göster, kelimeyi yazdır.
    func prompt(_ notice: String? = nil, near anchor: CGPoint? = nil) {
        selectTab(.dictionary)
        model.isEmpty = true
        PronunciationPlayer.stop(in: webView)
        loadGeneration += 1
        webView.stopLoading()
        model.word = ""
        model.error = nil
        model.isLoading = false
        model.hasBritish = false
        model.hasAmerican = false
        model.notice = notice
        show(near: anchor)
        model.focusRequest += 1
    }

    /// Longman penceresinin içinde seçilen metin.
    func selectionIfKey() async -> String? {
        guard panel.isVisible, panel.isKeyWindow else { return nil }
        guard model.showsPage else { return "" }
        return try? await webView.evaluateJavaScript("String(getSelection())") as? String
    }

    private func show(near anchor: CGPoint?) {
        let wasVisible = panel.isVisible
        if !(wasVisible && model.isPinned) {
            let point = anchor ?? NSEvent.mouseLocation
            let visible = (NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main)?.visibleFrame ?? .zero
            if !(wasVisible && panel.frame.contains(point)) {
                panel.setFrame(PanelPlacement.frame(anchor: point, size: panel.frame.size, visible: visible), display: true)
            }
        }
        panel.makeKeyAndOrderFront(nil)
        installMonitors()
    }

    func close() {
        PronunciationPlayer.stop(in: webView)
        loadGeneration += 1
        webView.stopLoading()
        if model.isLoading {
            // Yarım kalan arama yeniden açılışta takılı görünmesin.
            model.isLoading = false
            model.isEmpty = true
            model.word = ""
        }
        panel.orderOut(nil)
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }

    private func installMonitors() {
        guard monitors.isEmpty else { return }
        if let outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            guard let self, !self.model.isPinned, self.panel.attachedSheet == nil else { return }
            self.close()
        }) { monitors.append(outside) }
        if let keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard let self, event.window === self.panel, self.panel.attachedSheet == nil else { return event }
            if event.keyCode == 53 {
                self.close()
                return nil
            }
            guard event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command else { return event }
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "1": self.selectTab(.dictionary)
            case "2": self.selectTab(.history)
            case "3": self.selectTab(.settings)
            case "l":
                self.selectTab(.dictionary)
                self.model.focusRequest += 1
            case "w": self.close()
            default: return event
            }
            return nil
        }) { monitors.append(keys) }
    }

    private func load(_ url: URL) {
        // İlk açılışta durdurulacak ses yok; geciken durdurma komutu yeni sayfanın sesini keserdi.
        if webView.url != nil { PronunciationPlayer.stop(in: webView) }
        lastURL = url
        model.error = nil
        model.isLoading = true
        model.hasBritish = false
        model.hasAmerican = false
        loadGeneration += 1
        let current = loadGeneration
        webView.stopLoading()
        Task {
            // Kurallar hazır olmadan açılan ilk sayfa reklam gösterirdi.
            await adBlocking?.value
            guard current == loadGeneration else { return }
            webView.load(URLRequest(url: url, timeoutInterval: 20))
        }
    }

    // MARK: Düğmeler

    func submit(_ raw: String) {
        switch QueryNormalizer.normalize(raw) {
        case .query(let query): search(query)
        case .empty: break
        case .tooLong: model.notice = "En çok \(QueryNormalizer.maxWords) kelime aranabilir."
        case .notAWord: model.notice = "Bu bir kelimeye benzemiyor."
        }
    }

    func submitAndShow(_ raw: String) {
        showTab(.dictionary)
        submit(raw)
    }

    func goBack() {
        loadGeneration += 1
        webView.goBack()
    }
    func retry() { load(lastURL ?? Longman.searchURL(for: lastQuery)) }
    func say(_ accent: Accent) {
        Task {
            // Ayrı satırda: onPlayback?(await …) yazılsaydı dinleyen yokken ses hiç çalmazdı.
            let results = await PronunciationPlayer.play(accent.speakerClasses, in: webView)
            onPlayback?(results)
        }
    }
    func openInBrowser() {
        let current = Longman.isLongman(webView.url) && model.error == nil && !model.isLoading ? webView.url : nil
        Browser.open(current ?? lastURL ?? Longman.home)
        if !model.isPinned { close() }
    }

    // MARK: Sayfa olayları

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard Longman.isLongman(message.frameInfo.request.url), let body = message.body as? [String: Any] else { return }
        model.hasBritish = body["british"] as? Bool ?? false
        model.hasAmerican = body["american"] as? Bool ?? false
        model.canGoBack = webView.canGoBack
        guard Longman.isEntryPage(webView.url) else {
            // Öneri sayfası: aranan kelimeyi adresten geri koy.
            if !model.isEditing, let url = webView.url, let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "q" })?.value {
                model.word = query.replacingOccurrences(of: "+", with: " ")
            }
            isRevisit = false
            return
        }
        let word = Longman.headword(fromTitle: body["title"] as? String ?? "") ?? lastQuery
        if !model.isEditing { model.word = word }
        let wasRevisit = isRevisit
        isRevisit = false
        guard panel.isVisible, !wasRevisit else { return }
        history.record(word)
        onEntry?(word)
        say(Preferences.accent)
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        guard action.targetFrame?.isMainFrame ?? true else { return decisionHandler(.allow) }
        let url = action.request.url
        if Longman.isLongman(url) || url?.absoluteString == "about:blank" {
            if action.targetFrame != nil {
                isRevisit = [.backForward, .reload].contains(action.navigationType)
                if Longman.isLongman(url) { lastURL = url }
            }
            return decisionHandler(.allow)
        }
        // Dış bağlantılar tarayıcıda açılır; kullanıcının tıklamadığı yönlendirmeler durdurulur.
        if action.navigationType == .linkActivated { openExternally(url) }
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse, decisionHandler: @escaping @MainActor (WKNavigationResponsePolicy) -> Void) {
        if response.isForMainFrame, let http = response.response as? HTTPURLResponse, http.statusCode >= 500 || http.statusCode == 403 || http.statusCode == 429 {
            decisionHandler(.cancel)
            fail("Longman şu an yanıt vermiyor (hata \(http.statusCode)).")
        } else {
            decisionHandler(.allow)
        }
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if Longman.isLongman(action.request.url) {
            webView.load(action.request)
        } else if action.navigationType == .linkActivated {
            openExternally(action.request.url)
        }
        return nil
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        model.isLoading = true
        model.error = nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        model.isLoading = false
        model.canGoBack = webView.canGoBack
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { handle(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { handle(error) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { fail("Sayfa beklenmedik biçimde kapandı.") }

    private func handle(_ error: Error) {
        let error = error as NSError
        // İptal edilen ya da bizim durdurduğumuz gezinme hata sayılmaz.
        if error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled { return }
        if error.domain == "WebKitErrorDomain" && error.code == 102 { return }
        let offline = [NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed]
        fail(offline.contains(error.code) ? "İnternete bağlanılamadı." : "Longman sayfası açılamadı.")
    }

    private func fail(_ message: String) {
        model.isLoading = false
        model.error = message
    }

    private func openExternally(_ url: URL?) {
        guard let url, ["http", "https"].contains(url.scheme) else { return }
        Browser.open(url)
    }
}
