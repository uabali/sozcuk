import Foundation

/// Seçilen ham metni sözlük sorgusuna çevirir; sözlükte aranmayacak metni eler.
public enum QueryNormalizer {
    public static let maxWords = 5
    public static let maxCharacters = 60

    public enum Outcome: Equatable {
        case query(String)
        case empty
        case tooLong
        /// Adres, e-posta ya da harf içermeyen metin.
        case notAWord
    }

    public static func normalize(_ raw: String) -> Outcome {
        var text = raw.replacingOccurrences(of: "\r\n", with: "\n")
        text = text.replacingOccurrences(of: "\u{00AD}", with: "")
        // PDF'lerde satır sonunda bölünen kelime: "achieve-\nment"
        text = text.replacingOccurrences(of: "(?<=\\p{L})-[ \\t]*\\n[ \\t]*(?=\\p{Ll})", with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: "[\u{2018}\u{2019}\u{02BC}]", with: "'", options: .regularExpression)
        text = text.replacingOccurrences(of: "[\u{2010}\u{2011}]", with: "-", options: .regularExpression)
        // Görünmez biçim karakterleri (sıfır genişlikli boşluk, BOM vb.)
        text = text.replacingOccurrences(of: "\\p{Cf}", with: "", options: .regularExpression)
        text = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        text = text.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)

        if text.isEmpty { return .empty }
        if text.count > maxCharacters || text.split(separator: " ").count > maxWords { return .tooLong }
        if text.contains("@") || text.contains("://") { return .notAWord }
        if text.rangeOfCharacter(from: .letters) == nil { return .notAWord }
        return .query(text)
    }
}

public enum Longman {
    public static let home = URL(string: "https://www.ldoceonline.com/")!

    public static func searchURL(for query: String) -> URL {
        // URLQueryItem '+' işaretini kodlamadığı için elle kodlanıyor.
        var allowed = CharacterSet(charactersIn: "a"..."z")
        allowed.formUnion(CharacterSet(charactersIn: "A"..."Z"))
        allowed.formUnion(CharacterSet(charactersIn: "0123456789-._~"))
        let encoded = query.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        return URL(string: "https://www.ldoceonline.com/search/english/direct/?q=\(encoded)")!
    }

    public static func isLongman(_ url: URL?) -> Bool {
        guard let url, url.scheme == "https", let host = url.host?.lowercased() else { return false }
        return host == "ldoceonline.com" || host.hasSuffix(".ldoceonline.com")
    }

    /// Yalnız gerçek madde sayfaları geçmişe yazılır; öneri ve arama sayfaları yazılmaz.
    public static func isEntryPage(_ url: URL?) -> Bool {
        guard let url, isLongman(url) else { return false }
        return url.path.hasPrefix("/dictionary/") && url.path.count > "/dictionary/".count
    }

    /// "achieve | meaning of achieve in ..." → "achieve"
    public static func headword(fromTitle title: String) -> String? {
        guard let bar = title.range(of: " | ") else { return nil }
        let word = title[..<bar.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
        return word.isEmpty || word.count > QueryNormalizer.maxCharacters ? nil : word
    }
}
