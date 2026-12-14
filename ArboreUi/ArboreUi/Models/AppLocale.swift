import Foundation

/// La `Locale` de l'interface, d'après le réglage de langue de l'app.
///
/// Le réglage vaut `"system"` tant que l'utilisateur n'a pas choisi de langue.
/// `Locale(identifier: "system")` n'est pas une langue : les dates et les
/// sélecteurs retombaient alors sur un format anglais (« Dec 14, 2026 » dans
/// une app en français). « Système » doit donner la locale de l'appareil.
enum AppLocale {
    static func resolve(_ selectedLanguage: String) -> Locale {
        let choix = selectedLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !choix.isEmpty, choix != "system" else { return .autoupdatingCurrent }
        return Locale(identifier: choix)
    }
}
