public enum Accent: String, CaseIterable, Identifiable {
    case both, british, american, off
    public var id: String { rawValue }

    /// Longman sayfasındaki ses düğmelerinin sınıfları, çalınma sırasıyla.
    public var speakerClasses: [String] {
        switch self {
        case .both: ["brefile", "amefile"]
        case .british: ["brefile"]
        case .american: ["amefile"]
        case .off: []
        }
    }

    public var title: String {
        switch self {
        case .both: "Önce İngiliz, sonra Amerikan"
        case .british: "Yalnız İngiliz"
        case .american: "Yalnız Amerikan"
        case .off: "Kapalı"
        }
    }
}
