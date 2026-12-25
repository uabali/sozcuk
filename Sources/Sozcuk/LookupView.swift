import SwiftUI
import WebKit
import SozcukCore

enum LookupTab: String, CaseIterable {
    case dictionary = "Sözlük"
    case history = "Geçmiş"
    case settings = "Ayarlar"
}

struct LookupView: View {
    @ObservedObject var model: LookupModel
    let actions: LookupPanel
    let history: HistoryModel
    let settings: () -> SettingsView

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            ZStack {
                // Sekmeler değişirken WebKit'in üst görünümü ve boyutu sabit kalır.
                dictionary
                    .opacity(model.tab == .dictionary ? 1 : 0)
                    .allowsHitTesting(model.tab == .dictionary)
                    .accessibilityHidden(model.tab != .dictionary)
                    .disabled(model.tab != .dictionary)
                switch model.tab {
                case .dictionary: EmptyView()
                case .history: HistoryView(model: history, open: actions.search)
                case .settings: settings()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(.regularMaterial)
    }

    private var toolbar: some View {
        HStack(spacing: 4) {
            Picker("Sekme", selection: Binding(get: { model.tab }, set: actions.selectTab)) {
                ForEach(LookupTab.allCases, id: \.self) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 260, alignment: .leading)
            .help("Sözlük ⌘1, Geçmiş ⌘2, Ayarlar ⌘3")
            Spacer(minLength: 6)
            if model.tab == .dictionary && !model.isEmpty {
                icon("safari", "Tarayıcıda aç", action: actions.openInBrowser)
            }
            icon(model.isPinned ? "pin.fill" : "pin", model.isPinned ? "Sabitlemeyi kaldır" : "Sabitle") {
                model.isPinned.toggle()
            }
            .foregroundStyle(model.isPinned ? Color.accentColor : .secondary)
            icon("xmark", "Kapat (Esc)", action: actions.close)
        }
        .padding(.horizontal, 12)
        .frame(height: 44)
        .background { Color.clear.contentShape(Rectangle()).gesture(WindowDragGesture()) }
    }

    private var dictionary: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                if !model.isEmpty {
                    icon("chevron.left", "Geri", action: actions.goBack).disabled(!model.canGoBack)
                }
                PanelSearchField(title: "Kelime ara", text: $model.word, focusRequest: model.focusRequest,
                                 focusChanged: { model.isEditing = $0 }) {
                    actions.submit(model.word)
                }
                .help("Kelime ara (⌘L)")
                if !model.isEmpty {
                    voice("UK", "İngiliz telaffuzu", .british).disabled(!model.hasBritish)
                    voice("US", "Amerikan telaffuzu", .american).disabled(!model.hasAmerican)
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
            if let notice = model.notice {
                Text(notice).font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14).padding(.bottom, 10)
            }
            Divider()
            ZStack {
                WebContainer(webView: actions.webView, visible: model.showsPage)
                    .accessibilityHidden(!model.showsPage)
                if model.isEmpty {
                    RecentWords(model: history, open: actions.search)
                } else if let error = model.error {
                    failure(error)
                }
            }
            .overlay(alignment: .top) {
                if model.isLoading {
                    ProgressView().progressViewStyle(.linear).controlSize(.small)
                        .accessibilityLabel("Yükleniyor")
                }
            }
        }
    }

    private func icon(_ symbol: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).frame(width: 26, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(.borderless).help(help).accessibilityLabel(help)
    }

    private func voice(_ label: String, _ help: String, _ accent: Accent) -> some View {
        Button { actions.say(accent) } label: {
            HStack(spacing: 4) {
                Image(systemName: "speaker.wave.2.fill")
                Text(label)
            }
            .font(.callout.weight(.semibold))
            .frame(height: 22)
        }
        .buttonStyle(.bordered).fixedSize().help(help).accessibilityLabel(help)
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

private struct WebContainer: NSViewRepresentable {
    let webView: WKWebView
    let visible: Bool
    func makeNSView(context: Context) -> WKWebView { webView }
    func updateNSView(_ view: WKWebView, context: Context) { view.isHidden = !visible }
}
