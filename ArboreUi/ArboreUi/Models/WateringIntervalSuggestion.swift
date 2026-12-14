import Foundation

/// L'intervalle d'arrosage proposé à la création d'un rappel.
///
/// Il vient de la donnée STRUCTURÉE de la fiche,
/// `botanicalProfile.wateringIntervalDays`, et jamais du texte traduit : lire
/// « Tous les 2–3 jours » par mots-clés donnait « tous les jours » (le mot
/// « jour » suffisait), et une fiche en espagnol ou en allemand ne donnait
/// rien. Sans donnée, on propose l'intervalle choisi dans Réglages ›
/// Notifications (7 jours tant qu'on n'y a pas touché) ; l'utilisateur le
/// modifie dans le formulaire.
///
/// Rien ici ne dépend de l'écran : tout se teste hors appareil.
enum WateringIntervalSuggestion {

    /// Intervalle proposé quand ni la fiche ni les réglages n'en donnent un.
    static let defaultDays = 7
    /// Clé du réglage « intervalle par défaut » (Réglages › Notifications).
    static let settingsKey = "wateringFrequency"
    /// Bornes du réglage et du formulaire.
    static let range = 1...365

    /// L'intervalle à proposer : la borne basse de la plage de la fiche (on
    /// rappelle de vérifier la plante au plus tôt de sa fourchette), sinon la
    /// borne haute, sinon `fallback`.
    static func days(from fact: PlantRangeFact?, fallback: Int = defaultDays) -> Int {
        guard let brut = fact?.minimum ?? fact?.maximum, brut.isFinite, brut > 0 else {
            return clamp(fallback)
        }
        return clamp(Int(brut.rounded()))
    }

    /// L'intervalle par défaut des réglages, `defaultDays` s'il n'a jamais été
    /// réglé.
    static func settingsDefault(_ defaults: UserDefaults = .standard) -> Int {
        guard defaults.object(forKey: settingsKey) != nil else { return defaultDays }
        return clamp(Int(defaults.double(forKey: settingsKey).rounded()))
    }

    /// La fréquence du formulaire qui correspond exactement à `days`, sinon
    /// « personnalisé » avec ce nombre de jours.
    static func frequency(for days: Int) -> (frequency: WateringFrequency, customDays: Int) {
        let jours = clamp(days)
        for f in [WateringFrequency.daily, .weekly, .biweekly, .monthly] where f.days == jours {
            return (f, jours)
        }
        return (.custom, jours)
    }

    private static func clamp(_ jours: Int) -> Int {
        min(max(jours, range.lowerBound), range.upperBound)
    }
}
