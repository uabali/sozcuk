import Foundation

public struct HistoryEntry: Codable, Equatable, Identifiable {
    public var word: String
    public var firstSeen: Date
    public var lastSeen: Date
    public var count: Int
    public var id: String { HistoryStore.key(word) }
}

/// Bakılan kelimeleri yalnız bu Mac'te tutar. Sözlük içeriği saklanmaz.
public final class HistoryStore {
    public private(set) var entries: [HistoryEntry] = []
    private let fileURL: URL

    public static func key(_ word: String) -> String { word.lowercased() }

    public static var defaultURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Sozcuk/history.json")
    }

    public init(fileURL: URL = HistoryStore.defaultURL) {
        self.fileURL = fileURL
        load()
    }

    public func record(_ word: String, at date: Date = Date()) throws {
        if let index = entries.firstIndex(where: { $0.id == Self.key(word) }) {
            var entry = entries.remove(at: index)
            entry.count += 1
            entry.lastSeen = date
            entries.insert(entry, at: 0)
        } else {
            entries.insert(HistoryEntry(word: word, firstSeen: date, lastSeen: date, count: 1), at: 0)
        }
        try save()
    }

    public func remove(_ id: String) throws {
        entries.removeAll { $0.id == id }
        try save()
    }

    public func removeAll() throws {
        entries = []
        try save()
    }

    public func search(_ text: String) -> [HistoryEntry] {
        let needle = Self.key(text.trimmingCharacters(in: .whitespaces))
        return needle.isEmpty ? entries : entries.filter { $0.id.contains(needle) }
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([HistoryEntry].self, from: data) {
            entries = decoded.sorted { $0.lastSeen > $1.lastSeen }
        } else {
            // Bozuk dosyanın üstüne yazmak yerine kenara al.
            let name = "history.bozuk-\(Int(Date().timeIntervalSince1970)).json"
            try? FileManager.default.moveItem(at: fileURL, to: fileURL.deletingLastPathComponent().appendingPathComponent(name))
        }
    }

    private func save() throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(entries).write(to: fileURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }
}
