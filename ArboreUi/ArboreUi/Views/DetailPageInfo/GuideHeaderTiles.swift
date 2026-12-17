import SwiftUI

/// Un fait clé de l'en-tête d'une page du guide : une icône, un libellé, une
/// valeur.
struct GuideHeaderTile: Identifiable {
    let icon: String
    let title: String
    let value: String

    var id: String { title }
}

/// Les faits clés de l'en-tête des pages du guide (Santé, Lumière, Eau,
/// Substrat et pot, Cycle de vie), au gabarit du UI Kit : deux tuiles plates
/// `EssentialPlantInfoCard` côte à côte, au lieu des capsules sans libellé.
///
/// Une capsule ne tenait qu'une ligne : « Tous les 7 à 14 jours en été,
/// presque jamais en hiver » y finissait en points de suspension, et rien ne
/// disait ce que la valeur mesurait. La tuile nomme la donnée et grandit avec
/// elle.
///
/// Deux tuiles au plus : au-delà, l'en-tête redirait la carte du dessous.
struct GuideHeaderTiles: View {
    let tiles: [GuideHeaderTile]

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Deux tuiles côte à côte ; l'une sous l'autre aux tailles Accessibilité,
    /// où « Problèmes fréquents » se coupait au milieu des mots
    /// (accessibilité A15).
    private var columns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: 10, alignment: .top),
            count: dynamicTypeSize.isAccessibilitySize ? 1 : 2
        )
    }

    var body: some View {
        if !tiles.isEmpty {
            // `LazyVGrid` donne aux deux tuiles la hauteur de la plus haute,
            // comme sur la fiche plante.
            LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                ForEach(tiles.prefix(2)) { tile in
                    EssentialPlantInfoCard(icon: tile.icon, title: tile.title, value: tile.value, minHeight: 0)
                }
            }
        }
    }
}
