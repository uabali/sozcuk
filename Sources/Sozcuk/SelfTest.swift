#if DEBUG
import AppKit
import WebKit
import SozcukCore

/// Yalnız geliştirme derlemesinde: gerçek aramaları yapar, ses sonucunu ve pencere görüntüsünü yazar.
/// swift run Sozcuk --selftest <klasör>
@MainActor
enum SelfTest {
    private static var failures = 0
    private static let lookup = LookupPanel()

    static func run(output: URL) {
        setvbuf(stdout, nil, _IONBF, 0)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        Task {
            await pasteboard()
            var recorded: [String] = []
            var played: [String]?
            lookup.onEntry = { recorded.append($0) }
            lookup.onPlayback = { played = $0 }

            for (query, entry, sounds) in [("achieved", "achieve", ["played", "played"]), ("give up", "give up", ["missing", "missing"]), ("record", "record", ["played", "played"])] {
                recorded = []; played = nil
                lookup.lookUp(query)
                await wait(20) { played != nil }
                check("\(query): madde", recorded == [entry], "\(recorded)")
                check("\(query): ses", played == sounds, "\(played ?? [])")
                check("\(query): play() geri kondu", await js("HTMLMediaElement.prototype.play.toString().includes('[native code]')") as? Bool == true, "")
                await save(query, to: output)
            }

            print("INFO çerez penceresi açık:", await js("typeof Didomi === 'undefined' ? 'yüklenmedi' : Didomi.notice.isVisible()") ?? "-")
            for cookie in await lookup.webView.configuration.websiteDataStore.httpCookieStore.allCookies()
            where cookie.domain.contains("ldoceonline") && (cookie.name.contains("didomi") || cookie.name.contains("consent")) {
                let days = cookie.expiresDate.map { String(format: "%.1f gün", $0.timeIntervalSinceNow / 86400) } ?? "oturumluk"
                print("INFO çerez", cookie.name, days)
            }

            recorded = []; played = nil
            lookup.goBack()
            await wait(10) { lookup.model.word == "give up" }
            try? await Task.sleep(for: .seconds(1))
            check("geri: kelime değişti, geçmişe yazılmadı, ses yok", lookup.model.word == "give up" && recorded.isEmpty && played == nil, "\(lookup.model.word) \(recorded)")

            // Yayın sürümündeki gibi: sonucu dinleyen yokken de ses çalmalı.
            lookup.onPlayback = nil
            lookup.lookUp("complete")
            await wait(10) { lookup.model.word == "complete" && lookup.model.hasBritish }
            var heard = false
            for _ in 0..<40 where !heard {
                heard = await js("!!window.__sozcukAudio && window.__sozcukAudio.currentTime > 0") as? Bool == true
                try? await Task.sleep(for: .milliseconds(100))
            }
            check("dinleyen yokken ses çalar", heard, "")

            recorded = []; played = nil
            lookup.lookUp("achive")
            await wait(15) { lookup.webView.url?.path.hasPrefix("/spellcheck") == true && !lookup.model.isLoading }
            check("achive: öneri sayfası, geçmişe yazılmadı", lookup.webView.url?.path.hasPrefix("/spellcheck") == true && recorded.isEmpty, "\(lookup.webView.url?.path ?? "-")")
            await save("achive", to: output)

            lookup.webView.load(URLRequest(url: URL(string: "https://yok.ldoceonline.com/")!))
            await wait(10) { lookup.model.error != nil }
            check("bağlantı hatası gösterilir", lookup.model.error != nil, lookup.model.error ?? "-")
            await save("hata", to: output)

            lookup.close()
            check("pencere kapanır", !lookup.panel.isVisible, "")
            print(failures == 0 ? "SELFTEST OK" : "SELFTEST FAILED \(failures)")
            exit(failures == 0 ? 0 : 1)
        }
    }

    private static func pasteboard() async {
        let board = NSPasteboard(name: .init("sozcuk.selftest"))
        defer { board.releaseGlobally() }
        let item = NSPasteboardItem()
        item.setString("eski", forType: .string)
        item.setData(Data([1, 2, 3]), forType: .init("sozcuk.test"))
        board.clearContents()
        board.writeObjects([item])
        let saved = PasteboardCopy.snapshot(board)
        board.clearContents()
        board.setString("yeni", forType: .string)
        PasteboardCopy.restore(saved ?? [], to: board)
        check("pano geri gelir", board.string(forType: .string) == "eski" && board.data(forType: .init("sozcuk.test")) == Data([1, 2, 3]), "")
    }

    private static func check(_ name: String, _ passed: Bool, _ detail: String) {
        if !passed { failures += 1 }
        print(passed ? "OK  " : "FAIL", name, detail)
    }

    private static func wait(_ seconds: Double, until done: () -> Bool) async {
        let end = Date().addingTimeInterval(seconds)
        while !done(), Date() < end { try? await Task.sleep(for: .milliseconds(100)) }
    }

    private static func js(_ code: String) async -> Any? { try? await lookup.webView.evaluateJavaScript(code) }

    /// Çerçeve ve sayfa ayrı çizilir: WebKit içeriği normal görünüm çizimine girmez.
    private static func save(_ name: String, to folder: URL) async {
        guard let view = lookup.panel.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        let page = lookup.model.error == nil ? try? await lookup.webView.takeSnapshot(configuration: nil) : nil
        let image = NSImage(size: view.bounds.size, flipped: false) { rect in
            rep.draw(in: rect)
            page?.draw(in: lookup.webView.convert(lookup.webView.bounds, to: nil))
            return true
        }
        guard let tiff = image.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: folder.appendingPathComponent("\(name).png"))
    }
}
#endif
