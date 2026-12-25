import SwiftUI
import SozcukCore

@MainActor
final class HistoryModel: ObservableObject {
    @Published private(set) var revision = 0
    @Published var error: String?
    private let store: HistoryStore

    init(store: HistoryStore = HistoryStore()) {
        self.store = store
    }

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

struct RecentWords: View {
    @ObservedObject var model: HistoryModel
    let open: (String) -> Void

    var body: some View {
        if model.isEmpty {
            ContentUnavailableView("Henüz arama yok", systemImage: "character.book.closed")
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Son aramalar").font(.headline).foregroundStyle(.secondary)
                        .padding(.horizontal, 10).padding(.bottom, 6)
                    ForEach(model.entries(matching: "").prefix(8)) { entry in
                        Button { open(entry.word) } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "clock").foregroundStyle(.secondary)
                                Text(entry.word).font(.body.weight(.medium)).lineLimit(1)
                                Spacer()
                                Image(systemName: "arrow.up.left").foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 10)
                            .frame(height: 36)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(entry.word) kelimesini ara")
                    }
                }
                .padding(12)
            }
        }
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
            PanelSearchField(title: "Geçmişte ara", text: $search)
                .padding(.horizontal, 12)
            HStack {
                Text("\(entries.count) kelime").font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("Tümünü sil…", role: .destructive) { confirmsClear = true }
                    .buttonStyle(.borderless)
                    .disabled(model.isEmpty)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            if let error = model.error { Text(error).foregroundStyle(.red).font(.callout).padding(.bottom, 8) }
            Divider()
            if entries.isEmpty {
                ContentUnavailableView(model.isEmpty ? "Henüz arama yok" : "Eşleşen kelime yok", systemImage: "clock")
            } else {
                List(entries) { entry in
                    row(entry)
                }
                .listStyle(.plain)
            }
        }
        .environment(\.locale, Locale(identifier: "tr_TR"))
        .confirmationDialog("Tüm geçmiş silinsin mi?", isPresented: $confirmsClear, titleVisibility: .visible) {
            Button("Tümünü sil", role: .destructive) { model.removeAll() }
            Button("Vazgeç", role: .cancel) {}
        } message: { Text("Bu işlem geri alınamaz.") }
    }

    private func row(_ entry: HistoryEntry) -> some View {
        HStack(spacing: 12) {
            Button { open(entry.word) } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.word).font(.system(size: 15, weight: .medium)).lineLimit(1)
                        Text(entry.lastSeen, format: .dateTime.day().month().year().hour().minute())
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(entry.count) kez").monospacedDigit().foregroundStyle(.secondary).fixedSize()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button { model.remove(entry.id) } label: {
                Image(systemName: "trash").frame(width: 24, height: 24)
            }
            .buttonStyle(.borderless).help("Sil").accessibilityLabel("\(entry.word) kelimesini sil")
        }
        .padding(.vertical, 5)
    }
}
