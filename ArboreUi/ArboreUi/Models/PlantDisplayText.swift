import Foundation

// MARK: - Limites des textes courts

/// Les limites des textes courts (`display`), lues dans `display-limits.json`,
/// embarqué dans l'app. C'est la seule source : le générateur de données lit le
/// même fichier.
struct DisplayLimits: Decodable, Equatable {
    struct Field: Decodable, Equatable {
        /// Chemin du texte long sous `translations.<langue>` (ex. `water.frequency`).
        let source: String
        let maxChars: Int
        let lines: Int
    }

    let version: Int
    let languages: [String]
    let fields: [String: Field]

    init(version: Int, languages: [String], fields: [String: Field]) {
        self.version = version
        self.languages = languages
        self.fields = fields
    }

    init(data: Data) throws {
        self = try JSONDecoder().decode(DisplayLimits.self, from: data)
    }

    private final class BundleToken {}

    /// Lit le fichier du bundle. Un fichier absent ou illisible donne des
    /// limites vides : le court reste affiché, seul le texte long de repli n'est
    /// plus tronqué à une limite connue.
    static let shared: DisplayLimits = {
        for bundle in [Bundle.main, Bundle(for: BundleToken.self)] {
            if let url = bundle.url(forResource: "display-limits", withExtension: "json"),
               let data = try? Data(contentsOf: url),
               let limits = try? DisplayLimits(data: data) {
                return limits
            }
        }
        return DisplayLimits(version: 0, languages: [], fields: [:])
    }()

    func maxChars(for key: String) -> Int? { fields[key]?.maxChars }
}

// MARK: - Langue demandée au serveur

enum AppLanguage {
    static let supported = ["fr", "en", "es", "de"]

    /// Code de langue (`fr`, `en`...) depuis le réglage `selectedLanguage`
    /// (`system` ou un code) et les langues préférées de l'app.
    static func code(selected: String, preferred: String?) -> String {
        func normalize(_ raw: String) -> String {
            let lower = raw.lowercased()
            if let dash = lower.firstIndex(of: "-") { return String(lower[..<dash]) }
            if let underscore = lower.firstIndex(of: "_") { return String(lower[..<underscore]) }
            return lower
        }
        if selected != "system" && !selected.isEmpty { return normalize(selected) }
        return normalize(preferred ?? Locale.current.language.languageCode?.identifier ?? "en")
    }

    /// Langue de l'app, comme les vues la lisent (`@AppStorage("selectedLanguage")`).
    static var current: String {
        code(selected: UserDefaults.standard.string(forKey: "selectedLanguage") ?? "system",
             preferred: Bundle.main.preferredLocalizations.first)
    }

    /// Valeur de `?lang=` : l'une des quatre langues du serveur, `en` à défaut.
    static func queryValue(for code: String) -> String {
        supported.contains(code) ? code : "en"
    }

    /// Ajoute `?lang=` à un chemin d'API des plantes.
    static func plantsEndpoint(_ path: String, code: String = AppLanguage.current) -> String {
        "\(path)?lang=\(queryValue(for: code))"
    }
}

// MARK: - Texte à afficher

/// Le texte à afficher pour un champ : le court s'il existe, sinon le texte long
/// ENTIER, sinon « non renseigné ». Le court d'une autre langue n'est jamais
/// utilisé (le serveur ne l'envoie pas).
///
/// Sans texte court, le long n'est pas tronqué (décision du 14/12, avant la
/// 1.1.0) : tant que le serveur ne sert pas `display` et que les textes courts
/// ne sont pas versés, les tuiles gardent le texte complet, comme avant.
/// `truncate` reste disponible et testé pour le jour où on voudra y revenir.
enum PlantDisplayText {
    private static let finDeMot = CharacterSet.whitespacesAndNewlines
    private static let ponctuationFinale = CharacterSet(charactersIn: ",;:.-")
        .union(.whitespacesAndNewlines)

    /// Texte pour une clé, ou nil s'il n'y a ni court ni long.
    static func resolve(
        key: String,
        display: [String: String]?,
        long: String?,
        limits: DisplayLimits = .shared
    ) -> String? {
        if let court = display?[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !court.isEmpty {
            return court
        }
        let long = long?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return long.isEmpty ? nil : long
    }

    /// Premier champ renseigné d'une liste de repli, sinon `unavailable`.
    static func text(
        display: [String: String]?,
        fields: [(key: String, long: String?)],
        limits: DisplayLimits = .shared,
        unavailable: @autoclosure () -> String = L10n.t("PLANTDETAIL_INFO_UNAVAILABLE")
    ) -> String {
        for field in fields {
            if let texte = resolve(key: field.key, display: display, long: field.long, limits: limits) {
                return texte
            }
        }
        return unavailable()
    }

    /// Tronque proprement, en au plus `maxChars` caractères (le « … » compris).
    ///
    /// 1. le texte tient : rendu tel quel ;
    /// 2. la première phrase tient : rendue entière ;
    /// 3. sinon dernière frontière de mot, ponctuation finale retirée, puis « … ».
    ///
    /// Jamais de chaîne vide si le texte existe. Un seul mot plus long que la
    /// limite est coupé net : c'est le seul cas qui coupe un mot.
    static func truncate(_ text: String, maxChars: Int) -> String {
        let texte = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard maxChars > 1, texte.count > maxChars else { return texte }

        if let phrase = premierePhrase(texte), phrase.count <= maxChars {
            return phrase
        }

        let ellipse = "…"
        let place = maxChars - ellipse.count
        let tete = Array(texte)
        // Le caractère suivant la coupe compte : s'il est une espace, la coupe
        // tombe déjà sur une frontière.
        var fin = place
        if !tete[fin].isWhitespace {
            while fin > 0 && !tete[fin - 1].isWhitespace { fin -= 1 }
        }
        var coupe = String(tete[0..<fin])
        if fin == 0 { coupe = String(tete[0..<place]) }
        coupe = coupe.trimmingCharacters(in: ponctuationFinale)
        if coupe.isEmpty { coupe = String(tete[0..<place]) }
        return coupe + ellipse
    }

    /// Première phrase, ponctuation comprise : se termine à `.`, `!` ou `?`
    /// suivi d'une espace puis d'une majuscule (ou de la fin du texte), ce qui
    /// évite de s'arrêter sur « env. 2 fois ».
    private static func premierePhrase(_ texte: String) -> String? {
        let car = Array(texte)
        for i in car.indices where ".!?".contains(car[i]) {
            let suivant = i + 1
            if suivant >= car.count { return String(car[0...i]) }
            guard car[suivant].isWhitespace else { continue }
            var j = suivant
            while j < car.count && car[j].isWhitespace { j += 1 }
            if j >= car.count || car[j].isUppercase { return String(car[0...i]) }
        }
        return nil
    }
}
