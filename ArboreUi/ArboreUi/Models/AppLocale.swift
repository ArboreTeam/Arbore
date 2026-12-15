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

    /// La locale de l'interface en ce moment, lue dans le réglage de langue.
    /// Pour le code qui n'a pas accès à l'environnement SwiftUI.
    static var current: Locale {
        resolve(UserDefaults.standard.string(forKey: "selectedLanguage") ?? "system")
    }
}

/// Les nombres montrés à l'utilisateur, au format de la langue de l'app :
/// « 1,64 m² » en français et en allemand, « 1.64 m² » en anglais (friction 38).
///
/// `String(format: "%.2f")` écrit toujours un point, quelle que soit la langue.
enum MeasureFormat {
    static func decimal(_ value: Double, digits: Int, locale: Locale = AppLocale.current) -> String {
        value.formatted(.number.precision(.fractionLength(digits)).grouping(.never).locale(locale))
    }

    static func squareMeters(_ value: Double, locale: Locale = AppLocale.current) -> String {
        "\(decimal(value, digits: 2, locale: locale)) m²"
    }

    static func meters(_ value: Double, digits: Int = 2, locale: Locale = AppLocale.current) -> String {
        "\(decimal(value, digits: digits, locale: locale)) m"
    }

    static func centimeters(_ value: Double, locale: Locale = AppLocale.current) -> String {
        "\(decimal(value, digits: 1, locale: locale)) cm"
    }

    static func liters(_ value: Double, locale: Locale = AppLocale.current) -> String {
        "\(decimal(value, digits: 1, locale: locale)) L"
    }
}
