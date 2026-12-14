import Foundation

/// Le nom d'une plante tel qu'on le montre.
///
/// Le catalogue porte parfois le nom du produit tel qu'il est vendu, en
/// capitales et suivi du code de son conteneur : « ABELIA EDWARD GOUCHER.C 5 »
/// (C 5 = pot de 5 litres). Ce code ne dit rien de la plante, et des capitales
/// se lisent comme un cri. Rien n'est réécrit en base : le nom est nettoyé au
/// moment de l'afficher, par cette seule fonction, partout dans l'app.
///
/// Un nom déjà propre n'est pas touché.
enum PlantDisplayName {

    /// Code de conteneur en fin de nom : « .C 5 », « C5 », « C 7,5L », « P 12 ».
    private static let containerCode = #"[\s.,;-]+(?:C|P)\.?\s?\d+(?:[.,]\d+)?\s?(?:L|CM)?\s*$"#

    static func clean(_ raw: String) -> String {
        var name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = name.range(of: containerCode, options: [.regularExpression, .caseInsensitive]),
           range.lowerBound > name.startIndex {
            name.removeSubrange(range)
        }
        name = name.trimmingCharacters(in: CharacterSet(charactersIn: " .,;-"))
        // Un nom réduit à rien n'en est pas un : on rend l'original.
        guard !name.isEmpty else { return raw }
        // Un nom tout en capitales reprend une casse de nom propre ; un nom
        // qui porte déjà des minuscules a été écrit à la main, on le respecte.
        let hasLowercase = name.contains { $0.isLetter && $0.isLowercase }
        return hasLowercase ? name : name.capitalized(with: Locale.current)
    }

    /// Vrai si `query` se trouve dans le nom, qu'on le cherche tel qu'il est
    /// affiché ou tel qu'il est écrit dans le catalogue : la recherche ne doit
    /// rien perdre au nettoyage.
    static func matches(_ raw: String, query: String) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return true }
        return clean(raw).localizedCaseInsensitiveContains(needle)
            || raw.localizedCaseInsensitiveContains(needle)
    }
}

extension Plant {
    /// Le nom à montrer, cf. `PlantDisplayName`.
    var displayName: String { PlantDisplayName.clean(name) }

    /// Diamètre adulte, en mètres, d'après `botanicalProfile.matureWidthCm` :
    /// la valeur haute de la plage, ou la seule borne donnée (une haie taillée
    /// n'a qu'un maximum). `nil` quand le catalogue ne le donne pas : le plan
    /// dessine alors un cercle estimé (`estimatedAdultDiameterMeters`).
    var adultDiameterMeters: Double? {
        guard let largeur = botanicalProfile?.matureWidthCm,
              let cm = largeur.maximum ?? largeur.minimum, cm > 0 else { return nil }
        return cm / 100
    }

    /// Hauteur adulte, en mètres : `matureHeightCm` (valeur haute), sinon
    /// `heightMeters`.
    /// La vignette ACTUELLE de la fiche, celle que montre le catalogue :
    /// l'adresse des vignettes du serveur, versionnée par
    /// `versions.thumbnail`. `imageURLs` porte une version figée au moment où
    /// la fiche a été écrite : une vignette refaite garde la même adresse, et
    /// le cache (appareil ou CDN) rendait l'ancienne image. Repli sur
    /// `imageURLs` seulement si l'adresse ne peut pas être construite.
    var currentThumbnailURL: URL? {
        PlantThumbnailCache.remoteURL(for: id, baseURL: AppConfig.baseURL, empreinte: versions?.thumbnail)
            ?? imageURLs.first(where: { !$0.isEmpty }).flatMap(URL.init(string:))
    }

    /// Diamètre adulte ESTIMÉ d'après la catégorie de taille du catalogue,
    /// quand `matureWidthCm` manque (voir `GardenPlanLayout.estimatedDiameter`).
    var estimatedAdultDiameterMeters: Double? {
        guard adultDiameterMeters == nil else { return nil }
        return GardenPlanLayout.estimatedDiameter(for: botanicalProfile?.size?.value)
    }

    var adultHeightMeters: Double? {
        if let haut = botanicalProfile?.matureHeightCm, let cm = haut.maximum ?? haut.minimum, cm > 0 { return cm / 100 }
        if let h = heightMeters, h > 0 { return h }
        return nil
    }
}
