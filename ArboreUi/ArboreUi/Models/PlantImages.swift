import Foundation

/// Les images d'une plante À AFFICHER : le SEUL endroit de l'app qui lit
/// `imageURLs`.
///
/// `imageURLs` porte, en base, l'adresse de la vignette avec une version
/// figée au moment où la fiche a été écrite (`?v=v22`). Une vignette refaite
/// garde la même adresse, et le cache (appareil ou CDN) rendait l'ancienne
/// image : le Cactus en pot noir sur la fiche détaillée, alors que la carte du
/// catalogue, elle, montrait le pot blanc. L'adresse ACTUELLE se construit
/// avec `versions.thumbnail`, comme les cartes du catalogue le font.
///
/// Un écran qui affiche une image de plante passe par `currentThumbnailURL`
/// ou `displayImageURLs`, jamais par `imageURLs` (contrôlé par
/// `PlantImagesTests`).
extension Plant {

    /// La vignette actuelle, versionnée par `versions.thumbnail`. Repli sur la
    /// première image de `imageURLs` seulement si l'adresse ne peut pas être
    /// construite.
    var currentThumbnailURL: URL? {
        PlantThumbnailCache.remoteURL(for: id, baseURL: AppConfig.baseURL, empreinte: versions?.thumbnail)
            ?? storedPhotoURL
    }

    /// Toutes les images à montrer (en-tête et galerie) : la vignette actuelle
    /// d'abord, puis les autres photos de la fiche. Toute image de `imageURLs`
    /// qui pointe sur une vignette du serveur est remplacée par la vignette
    /// actuelle, jamais montrée avec sa version figée.
    var displayImageURLs: [URL] {
        var images: [URL] = currentThumbnailURL.map { [$0] } ?? []
        for brut in imageURLs where !brut.isEmpty && !Self.isServerThumbnail(brut) {
            if let url = URL(string: brut), !images.contains(url) { images.append(url) }
        }
        return images
    }

    /// La photo enregistrée sur la fiche, telle quelle : seulement en repli,
    /// quand la vignette du serveur ne peut pas être téléchargée (carte du
    /// catalogue).
    var storedPhotoURL: URL? {
        imageURLs.first(where: { !$0.isEmpty }).flatMap(URL.init(string:))
    }

    static func isServerThumbnail(_ adresse: String) -> Bool {
        adresse.contains("/models/thumbnails/")
    }
}
