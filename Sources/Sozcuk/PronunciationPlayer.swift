import WebKit
import SozcukCore

/// Longman sayfasındaki ses düğmelerine sırayla basar; her sesin bitmesini bekler.
@MainActor
enum PronunciationPlayer {
    /// Sonuç, sınıf başına "played", "missing", "stopped", "error" ya da "timeout" döner.
    @discardableResult
    static func play(_ classes: [String], in webView: WKWebView) async -> [String] {
        guard !classes.isEmpty else { return [] }
        let result = try? await webView.callAsyncJavaScript(script, arguments: ["classes": classes], in: nil, contentWorld: .page)
        return result as? [String] ?? []
    }

    static func stop(in webView: WKWebView) {
        webView.evaluateJavaScript("window.__sozcukRun = (window.__sozcukRun || 0) + 1; window.__sozcukAudio && window.__sozcukAudio.pause(); null")
    }

    // Sayfa sesi belgeye eklenmeyen bir Audio nesnesiyle çalıyor. Bitişini yakalamak için
    // play() yalnız düğmeye basılan anda sarılır, hemen sonra eski hâline döner.
    private static let script = """
    const run = window.__sozcukRun = (window.__sozcukRun || 0) + 1;
    const alive = () => window.__sozcukRun === run;
    const sleep = ms => new Promise(r => setTimeout(r, ms));
    const proto = HTMLMediaElement.prototype;
    if (window.__sozcukUnhook) window.__sozcukUnhook();
    if (window.__sozcukAudio) window.__sozcukAudio.pause();
    const playOne = async name => {
      const button = document.querySelector('.dictentry .speaker.' + name);
      if (!button) return 'missing';
      // Sayfanın kendi kodu geç yüklenirse düğme ilk denemede yanıt vermeyebilir.
      for (let attempt = 0; attempt < 10 && alive(); attempt++) {
        let finished = null;
        const original = proto.play;
        let active = true;
        const hook = function () {
          // Reklam betikleri de aynı anda görünmez videolar oynatabiliyor; yalnız Longman sesi izlenir.
          const isLongman = (this.currentSrc || this.src).includes('ldoceonline.com/media/');
          if (!active || !isLongman) return original.apply(this, arguments);
          if (!alive()) return Promise.resolve();
          if (!finished) {
            window.__sozcukAudio = this;
            finished = new Promise(resolve => ['ended', 'error', 'pause'].forEach(e => this.addEventListener(e, () => resolve(this.ended ? 'played' : e === 'error' ? 'error' : 'stopped'), { once: true })));
          }
          return original.apply(this, arguments);
        };
        const unhook = window.__sozcukUnhook = () => { active = false; if (proto.play === hook) proto.play = original; };
        proto.play = hook;
        try {
          button.click();
          for (let i = 0; i < 8 && !finished; i++) await sleep(50);
        } finally { unhook(); }
        if (finished) {
          const result = await Promise.race([finished, sleep(8000).then(() => 'timeout')]);
          if (result === 'timeout' && alive()) window.__sozcukAudio.pause();
          return alive() ? result : 'stopped';
        }
        await sleep(300);
      }
      return alive() ? 'timeout' : 'stopped';
    };
    const results = [];
    for (const name of classes) {
      if (!alive()) break;
      results.push(await playOne(name));
      if (alive()) await sleep(250);
    }
    return results;
    """
}
