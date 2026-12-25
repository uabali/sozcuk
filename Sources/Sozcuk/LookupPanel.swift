import AppKit
import SwiftUI
import WebKit
import SozcukCore

@MainActor
final class LookupModel: ObservableObject {
    @Published var word = ""
    @Published var isLoading = false
    @Published var error: String?
    @Published var notice: String?
    @Published var isPinned = false
    @Published var canGoBack = false
    @Published var hasBritish = false
    @Published var hasAmerican = false
    @Published var focusRequest = 0
}

private final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// Bizim çerçevemiz içinde gerçek Longman sayfasını gösterir.
@MainActor
final class LookupPanel: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    let model = LookupModel()
    var onEntry: ((String) -> Void)?
    var onPlayback: (([String]) -> Void)?
    let webView: WKWebView
    let panel: NSPanel
    private var monitors: [Any] = []
    private var lastQuery = ""
    private var lastURL: URL?
    private var isBackForward = false
    private static let world = WKContentWorld.world(name: "Sozcuk")

    override init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.mediaTypesRequiringUserActionForPlayback = []
        webView = WKWebView(frame: .zero, configuration: configuration)
        panel = KeyablePanel(contentRect: CGRect(x: 0, y: 0, width: 460, height: 600),
                             styleMask: [.titled, .fullSizeContentView, .resizable, .nonactivatingPanel],
                             backing: .buffered, defer: true)
        super.init()

        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.readyScript, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: Self.world))
        webView.configuration.userContentController.add(self, contentWorld: Self.world, name: "ready")
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true

        panel.title = "Sözcük"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.minSize = CGSize(width: 360, height: 320)
        let host = NSHostingView(rootView: LookupView(model: model, webView: webView, actions: self))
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

    // MARK: Gösterme

    func lookUp(_ query: String, near anchor: CGPoint? = nil) {
        lastQuery = query
        model.word = query
        model.notice = nil
        show(near: anchor)
        load(Longman.searchURL(for: query))
    }

    /// Seçim yoksa ya da aranamıyorsa: açıklama göster, kelimeyi yazdır.
    func prompt(_ notice: String, near anchor: CGPoint? = nil) {
        PronunciationPlayer.stop(in: webView)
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
        webView.stopLoading()
        panel.orderOut(nil)
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }

    private func installMonitors() {
        guard monitors.isEmpty else { return }
        if let outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            guard let self, !self.model.isPinned else { return }
            self.close()
        }) { monitors.append(outside) }
        if let escape = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard let self, event.window === self.panel else { return event }
            let isCloseKey = event.keyCode == 53 || (event.modifierFlags.contains(.command) && event.charactersIgnoringModifiers == "w")
            guard isCloseKey else { return event }
            self.close()
            return nil
        }) { monitors.append(escape) }
    }

    private func load(_ url: URL) {
        // İlk açılışta durdurulacak ses yok; geciken durdurma komutu yeni sayfanın sesini keserdi.
        if webView.url != nil { PronunciationPlayer.stop(in: webView) }
        lastURL = url
        model.error = nil
        model.isLoading = true
        model.hasBritish = false
        model.hasAmerican = false
        webView.load(URLRequest(url: url, timeoutInterval: 20))
    }

    // MARK: Düğmeler

    func submit(_ raw: String) {
        switch QueryNormalizer.normalize(raw) {
        case .query(let query):
            lastQuery = query
            model.word = query
            model.notice = nil
            load(Longman.searchURL(for: query))
        case .empty: break
        case .tooLong: model.notice = "En çok \(QueryNormalizer.maxWords) kelime aranabilir."
        case .notAWord: model.notice = "Bu bir kelimeye benzemiyor."
        }
    }

    func submitAndShow(_ raw: String) {
        show(near: nil)
        submit(raw)
    }

    func goBack() { webView.goBack() }
    func retry() { load(lastURL ?? Longman.searchURL(for: lastQuery)) }
    func say(_ accent: Accent) {
        Task {
            // Ayrı satırda: onPlayback?(await …) yazılsaydı dinleyen yokken ses hiç çalmazdı.
            let results = await PronunciationPlayer.play(accent.speakerClasses, in: webView)
            onPlayback?(results)
        }
    }
    func openInBrowser() {
        let current = Longman.isLongman(webView.url) && model.error == nil ? webView.url : nil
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
            if let url = webView.url, let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "q" })?.value {
                model.word = query.replacingOccurrences(of: "+", with: " ")
            }
            isBackForward = false
            return
        }
        let word = Longman.headword(fromTitle: body["title"] as? String ?? "") ?? lastQuery
        model.word = word
        let wasBackForward = isBackForward
        isBackForward = false
        guard panel.isVisible, !wasBackForward else { return }
        onEntry?(word)
        say(Preferences.accent)
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        guard action.targetFrame?.isMainFrame ?? true else { return decisionHandler(.allow) }
        let url = action.request.url
        if Longman.isLongman(url) || url?.absoluteString == "about:blank" {
            if action.targetFrame != nil {
                isBackForward = action.navigationType == .backForward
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

private struct WebContainer: NSViewRepresentable {
    let webView: WKWebView
    func makeNSView(context: Context) -> WKWebView { webView }
    func updateNSView(_ view: WKWebView, context: Context) {}
}

private struct LookupView: View {
    @ObservedObject var model: LookupModel
    let webView: WKWebView
    let actions: LookupPanel
    @State private var draft = ""
    @FocusState private var isEditing: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if let notice = model.notice {
                Text(notice).font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                Divider()
            }
            ZStack {
                WebContainer(webView: webView).opacity(model.error == nil ? 1 : 0)
                if let error = model.error { failure(error) }
            }
            .overlay(alignment: .top) {
                if model.isLoading { ProgressView().progressViewStyle(.linear).controlSize(.small).offset(y: -3) }
            }
        }
        .background(.background)
        .onChange(of: model.word, initial: true) { draft = model.word }
        .onChange(of: model.focusRequest) { isEditing = true }
    }

    private var header: some View {
        HStack(spacing: 6) {
            icon("chevron.left", "Geri") { actions.goBack() }.disabled(!model.canGoBack)
            TextField("Kelime yaz", text: $draft)
                .textFieldStyle(.plain)
                .font(.system(size: 19, weight: .semibold, design: .serif))
                .focused($isEditing)
                .onSubmit { actions.submit(draft); isEditing = false }
            voice("UK", "İngiliz telaffuzu", .british).disabled(!model.hasBritish)
            voice("US", "Amerikan telaffuzu", .american).disabled(!model.hasAmerican)
            icon("safari", "Tarayıcıda aç") { actions.openInBrowser() }
            icon(model.isPinned ? "pin.fill" : "pin", model.isPinned ? "Sabitlemeyi kaldır" : "Açık tut") { model.isPinned.toggle() }
            icon("xmark", "Kapat (Esc)") { actions.close() }
        }
        .padding(.horizontal, 10)
        .frame(height: 46)
        .background { Color.clear.contentShape(Rectangle()).gesture(WindowDragGesture()) }
    }

    private func icon(_ symbol: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 26, height: 26).contentShape(Rectangle()) }
            .buttonStyle(.borderless).help(help).accessibilityLabel(help)
    }

    private func voice(_ label: String, _ help: String, _ accent: Accent) -> some View {
        Button { actions.say(accent) } label: { Label(label, systemImage: "speaker.wave.2.fill").font(.caption.weight(.semibold)) }
            .buttonStyle(.bordered).controlSize(.small).help(help).accessibilityLabel(help)
    }

    private func failure(_ message: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.exclamationmark").font(.system(size: 34)).foregroundStyle(.secondary)
            Text(message).font(.headline)
            HStack {
                Button("Tekrar dene") { actions.retry() }.keyboardShortcut(.defaultAction)
                Button("Tarayıcıda aç") { actions.openInBrowser() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
