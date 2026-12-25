import WebKit

/// Longman penceresindeki reklam ve izleyicileri WebKit'in içerik kurallarıyla engeller.
/// Liste tutmak yerine izin listesi kullanır: sayfanın çalışması için gerekenler dışındaki
/// üçüncü taraf istekleri yüklenmez.
@MainActor
enum AdBlocker {
    /// Kurallar değişince numarayı artır; WebKit derlenmiş kuralları bu adla saklar.
    private static let identifier = "sozcuk-adblock-1"

    private static let allowedHosts = ["ldoceonline.com", "privacy-center.org", "fonts.googleapis.com", "fonts.gstatic.com"]

    // WebKit kurallarında "a|b" desteklenmez; her adres ayrı kuraldır.
    private static var rules: String {
        let allowed = allowedHosts.map { host in
            let pattern = host.replacingOccurrences(of: ".", with: #"\\."#)
            return #"{"trigger": {"url-filter": "^https://([^/]+\\.)?\#(pattern)/"}, "action": {"type": "ignore-previous-rules"}}"#
        }
        return """
        [{"trigger": {"url-filter": ".*", "load-type": ["third-party"]}, "action": {"type": "block"}},
        \(allowed.joined(separator: ",\n")),
        {"trigger": {"url-filter": ".*", "if-domain": ["*ldoceonline.com"]},
         "action": {"type": "css-display-none", "selector": "[id^='ad_'][id*='slot']"}}]
        """
    }

    /// Kurallar yüklenmeden açılan sayfa reklam gösterebilir; ilk aramadan önce beklenir.
    @discardableResult
    static func apply(_ enabled: Bool, to controller: WKUserContentController) async -> Bool {
        controller.removeAllContentRuleLists()
        guard enabled, let store = WKContentRuleListStore.default() else { return !enabled }
        do {
            guard let list = try await store.compileContentRuleList(forIdentifier: identifier, encodedContentRuleList: rules) else { return false }
            controller.add(list)
            return true
        } catch {
            NSLog("Reklam engelleyici kurulamadı: %@", error.localizedDescription)
            return false
        }
    }
}
