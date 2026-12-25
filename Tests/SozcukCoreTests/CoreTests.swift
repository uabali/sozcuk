import Foundation
import Testing
@testable import SozcukCore

@Suite struct NormalizerTests {
    @Test(arguments: [
        ("Achieve,", "Achieve"), ("  give\n up ", "give up"), ("“don’t”", "don't"),
        ("achieve-\nment", "achievement"), ("well-being", "well-being"), ("(record)", "record"),
        ("take\u{00A0}into account", "take into account"), ("ach\u{00AD}ieve", "achieve"),
        ("wo\u{200B}rd", "word"), ("çalışma", "çalışma"), ("café", "café"),
    ])
    func cleans(_ raw: String, _ expected: String) {
        #expect(QueryNormalizer.normalize(raw) == .query(expected))
    }

    @Test func rejects() {
        #expect(QueryNormalizer.normalize(" \n ") == .empty)
        #expect(QueryNormalizer.normalize("...") == .empty)
        #expect(QueryNormalizer.normalize("one two three four five six") == .tooLong)
        #expect(QueryNormalizer.normalize(String(repeating: "a", count: 61)) == .tooLong)
        #expect(QueryNormalizer.normalize("someone@example.com") == .notAWord)
        #expect(QueryNormalizer.normalize("https://example.com") == .notAWord)
        #expect(QueryNormalizer.normalize("12345") == .notAWord)
    }
}

@Suite struct LongmanTests {
    @Test func buildsURL() {
        #expect(Longman.searchURL(for: "give up").absoluteString.hasSuffix("?q=give%20up"))
        #expect(Longman.searchURL(for: "a&b=c+d#e").absoluteString.hasSuffix("?q=a%26b%3Dc%2Bd%23e"))
        #expect(Longman.searchURL(for: "ç").absoluteString.hasSuffix("?q=%C3%A7"))
    }

    @Test func classifiesPages() {
        #expect(Longman.isEntryPage(URL(string: "https://www.ldoceonline.com/dictionary/give-up")))
        #expect(!Longman.isEntryPage(URL(string: "https://www.ldoceonline.com/spellcheck/english/?q=achive")))
        #expect(!Longman.isLongman(URL(string: "https://ldoceonline.com.evil.test/")))
        #expect(!Longman.isLongman(URL(string: "https://evilldoceonline.com/")))
        #expect(Longman.headword(fromTitle: "give up | meaning of give up in Longman") == "give up")
        #expect(Longman.headword(fromTitle: "Suggestions") == nil)
    }
}

@Suite struct HistoryTests {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("sozcuk-\(UUID().uuidString)/history.json")

    @Test func countsPersistsAndDeletes() throws {
        let store = HistoryStore(fileURL: url)
        try store.record("achieve", at: Date(timeIntervalSince1970: 100))
        try store.record("record", at: Date(timeIntervalSince1970: 200))
        try store.record("Achieve", at: Date(timeIntervalSince1970: 300))
        let reopened = HistoryStore(fileURL: url)
        #expect(reopened.entries.map(\.word) == ["achieve", "record"])
        #expect(reopened.entries[0].count == 2)
        #expect(reopened.entries[0].firstSeen == Date(timeIntervalSince1970: 100))
        #expect(reopened.search("REC").map(\.word) == ["record"])
        try reopened.remove("achieve")
        #expect(HistoryStore(fileURL: url).entries.map(\.word) == ["record"])
        try reopened.removeAll()
        #expect(HistoryStore(fileURL: url).entries.isEmpty)
    }

    @Test func keepsCorruptFileAside() throws {
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("{bozuk".utf8).write(to: url)
        let store = HistoryStore(fileURL: url)
        #expect(store.entries.isEmpty)
        try store.record("achieve")
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(names.contains { $0.hasPrefix("history.bozuk-") })
        #expect(HistoryStore(fileURL: url).entries.count == 1)
    }
}

@Suite struct PlacementTests {
    let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)

    @Test(arguments: [CGPoint(x: 5, y: 5), CGPoint(x: 1435, y: 5), CGPoint(x: 5, y: 895), CGPoint(x: 1435, y: 895), CGPoint(x: 700, y: 450)])
    func staysOnScreen(_ anchor: CGPoint) {
        let frame = PanelPlacement.frame(anchor: anchor, size: CGSize(width: 460, height: 600), visible: screen)
        #expect(screen.contains(frame))
        #expect(frame.size == CGSize(width: 460, height: 600))
    }

    @Test func fitsSmallScreen() {
        let small = CGRect(x: -400, y: 100, width: 400, height: 500)
        #expect(PanelPlacement.frame(anchor: CGPoint(x: -200, y: 300), size: CGSize(width: 460, height: 600), visible: small) == small)
    }
}

@Test func accentOrder() {
    #expect(Accent.both.speakerClasses == ["brefile", "amefile"])
    #expect(Accent.off.speakerClasses.isEmpty)
}
