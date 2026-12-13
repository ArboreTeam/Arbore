import Foundation

/// Le libellé affiché pour un niveau de compatibilité.
///
/// Le calcul ne connaît que trois niveaux, et il n'est pas modifié ici. Mais
/// le niveau intermédiaire recouvre deux situations que l'utilisateur ne lit
/// pas de la même façon : une plante un peu moins adaptée, et une plante dont
/// il nous manque une donnée ou qui porte une réserve. Un seul libellé
/// (« Probablement compatible ») disait mal l'une comme l'autre, et se
/// retrouvait coupé sur les cartes.
enum PlantSuitabilityLabel: Equatable {
    case suitable
    /// Niveau intermédiaire, toutes les données connues et aucune réserve :
    /// seule la moyenne est en retrait.
    case mostlySuitable
    /// Niveau intermédiaire avec une donnée manquante ou une réserve.
    case toConfirm
    case unsuitable

    init(_ suitability: PlantSuitability) {
        switch suitability.level {
        case .suitable:
            self = .suitable
        case .unsuitable:
            self = .unsuitable
        case .needsReview:
            let complete = suitability.missingDataKeys.isEmpty && suitability.warningReasonKeys.isEmpty
            self = complete ? .mostlySuitable : .toConfirm
        }
    }

    var title: String {
        switch self {
        case .suitable: return L10n.t("AR_CATALOG_SUITABILITY_GOOD")
        case .mostlySuitable: return L10n.t("AR_CATALOG_SUITABILITY_MOSTLY")
        case .toConfirm: return L10n.t("AR_CATALOG_SUITABILITY_TO_CONFIRM")
        case .unsuitable: return L10n.t("AR_CATALOG_SUITABILITY_UNSUITABLE")
        }
    }
}
