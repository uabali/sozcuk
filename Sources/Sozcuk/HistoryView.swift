import SwiftUI
import SozcukCore

@MainActor
final class HistoryModel: ObservableObject {
    @Published private(set) var revision = 0
    @Published var error: String?
    private let store = HistoryStore()

    func entries(matching text: String) -> [HistoryEntry] { store.search(text) }
    var isEmpty: Bool { store.entries.isEmpty }
    func record(_ word: String) { perform { try store.record(word) } }
    func remove(_ id: String) { perform { try store.remove(id) } }
    func removeAll() { perform { try store.removeAll() } }

    private func perform(_ work: () throws -> Void) {
        do { try work(); error = nil } catch { self.error = "Geçmiş kaydedilemedi: \(error.localizedDescription)" }
        revision += 1
    }
}

struct HistoryView: View {
    @ObservedObject var model: HistoryModel
    let open: (String) -> Void
    @State private var search = ""
    @State private var confirmsClear = false

    var body: some View {
        let entries = model.entries(matching: search)
        VStack(spacing: 0) {
            HStack {
                TextField("Geçmişte ara", text: $search).textFieldStyle(.roundedBorder)
                Button("Tümünü sil…", role: .destructive) { confirmsClear = true }.disabled(model.isEmpty)
            }.padding(12)
            if let error = model.error { Text(error).foregroundStyle(.red).font(.callout).padding(.bottom, 8) }
            Divider()
            if entries.isEmpty {
                ContentUnavailableView(model.isEmpty ? "Henüz kelime yok" : "Eşleşen kelime yok", systemImage: "character.book.closed",
                                       description: Text(model.isEmpty ? "Baktığın kelimeler burada birikir." : "Başka bir arama dene."))
            } else {
                List(entries) { entry in
                    HStack {
                        Button { open(entry.word) } label: {
                            HStack {
                                Text(entry.word).font(.system(.title3, design: .serif))
                                Spacer()
                                if entry.count > 1 { Text("\(entry.count) kez").foregroundStyle(.orange) }
                                Text(entry.lastSeen, format: .dateTime.day().month().hour().minute()).foregroundStyle(.secondary)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        Button { model.remove(entry.id) } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless).help("Sil").accessibilityLabel("\(entry.word) kelimesini sil")
                    }.padding(.vertical, 3)
                }
            }
        }
        .environment(\.locale, Locale(identifier: "tr_TR"))
        .frame(minWidth: 420, minHeight: 360)
        .confirmationDialog("Tüm kelime geçmişi silinsin mi?", isPresented: $confirmsClear) {
            Button("Tümünü sil", role: .destructive) { model.removeAll() }
            Button("Vazgeç", role: .cancel) {}
        } message: { Text("Bu işlem geri alınamaz.") }
    }
}
