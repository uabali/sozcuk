import Combine
import SwiftUI

enum Installation {
    static var isInApplications: Bool { Bundle.main.bundlePath.hasPrefix("/Applications/") }
}

struct OnboardingView: View {
    let done: () -> Void
    @State private var isTrusted = SelectionReader.isTrusted
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Sözcük'e hoş geldin").font(.system(.largeTitle, design: .serif).bold())
            Text("Herhangi bir uygulamada İngilizce bir kelime seç, Longman'daki anlamı, telaffuzu ve örnekleri hemen yanında açılsın.")
                .foregroundStyle(.secondary)
            if !Installation.isInApplications {
                step("folder", "Önce Applications'a taşı", "DMG penceresinde Sözcük'ü Applications klasörüne sürükle ve oradan aç.")
            }
            step(isTrusted ? "checkmark.circle.fill" : "hand.raised.fill", isTrusted ? "Erişilebilirlik izni verildi" : "Erişilebilirlik izni ver",
                 "Seçtiğin kelimeyi okumak için gerekli. Kelime, sen simgeye tıklayana ya da \(Preferences.shortcut.title) tuşlarına basana kadar gönderilmez.")
            step("cursorarrow.click.2", "Dene", "Bir kelimeye çift tıkla ve çıkan simgeye bas; ya da seçip \(Preferences.shortcut.title) kullan.")
            HStack {
                Spacer()
                if isTrusted {
                    Button("Başla", action: done).keyboardShortcut(.defaultAction)
                } else {
                    Button("İzin penceresini aç") { SelectionReader.requestTrust() }.keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(28)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .onReceive(timer) { _ in isTrusted = SelectionReader.isTrusted }
    }

    private func step(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.title2).foregroundStyle(.tint).frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
