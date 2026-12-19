import SwiftUI

enum L10n {
    static func t(_ key: String, comment: String = "") -> String {
        NSLocalizedString(key, comment: comment)
    }

    static func f(_ key: String, _ arguments: CVarArg..., comment: String = "") -> String {
        // La langue de l'app, pas celle de l'appareil : un « %.2f » s'écrit
        // « 1,64 » dans une app en français sur un iPhone réglé en anglais.
        String(format: t(key, comment: comment), locale: AppLocale.current, arguments: arguments)
    }

    static func displayGardenName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = trimmed
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()

        let defaultNames: Set<String> = [
            "mon jardin",
            "my garden",
            "mi jardin",
            "mein garten"
        ]

        return defaultNames.contains(normalized) ? t("MY_GARDEN_TITLE") : name
    }
}

// Les modificateurs de couleur du thème (`themedForeground`, `themedBackground`,
// `themedTint`…) et les couleurs système ajustées ont été retirés : aucun
// n'était appelé, et ils formaient un troisième vocabulaire de couleurs à côté
// d'`ArboreDesign.Colors` et des accesseurs de `ThemeManager`. Il n'en reste
// qu'un : `ArboreDesign.Colors`.

// Environment key for ThemeManager
struct ThemeManagerKey: EnvironmentKey {
    static let defaultValue: ThemeManager = ThemeManager()
}

extension EnvironmentValues {
    var themeManager: ThemeManager {
        get { self[ThemeManagerKey.self] }
        set { self[ThemeManagerKey.self] = newValue }
    }
}
