import SwiftUI
import UIKit

// Repères de la vue RA (UI Kit v0.16, « Vue RA · repères »).
//
// Un seul réticule, trois états, et chaque état se lit aussi en mots : la
// couleur seule ne suffit ni devant une pelouse, ni pour qui distingue mal le
// vert de l'ambre (audit A1). Les couleurs viennent des jetons du design
// system : plus de vert vif ni d'ambre en dur.

/// Ce que le cercle de visée dit à l'utilisateur.
enum ARReticleState: Equatable {
    /// Aucune surface utilisable sous le cercle, ou surface encore instable.
    case searching
    /// La surface convient : toucher pose la plante.
    case ready
    /// Une surface est là, mais on ne peut pas y planter dans ce mode.
    case impossible

    /// Décide de l'état à partir de ce que le suivi sait de la surface visée.
    static func resolve(
        hasSurface: Bool,
        surfaceAccepted: Bool,
        reason: PlacementReliabilityReason,
        isPlaceable: Bool
    ) -> ARReticleState {
        guard hasSurface else { return .searching }
        if reason == .incompatibleSurface || !surfaceAccepted { return .impossible }
        // Suivi limité, surface instable ou peu sûre : continuer à balayer
        // suffit, ce n'est pas un refus.
        return (reason == .ready && isPlaceable) ? .ready : .searching
    }

    /// La consigne en mots, selon le mode de pose.
    ///
    /// Pendant le retracé d'un jardin rouvert, on ne plante pas : toucher
    /// ajoute un coin au contour, toujours au sol, et la consigne le dit.
    func message(for mode: ARPlacementMode, tracing: Bool = false) -> String {
        if tracing {
            switch self {
            case .ready: return L10n.t("AR_RETICLE_READY_TRACE")
            case .searching: return L10n.t("AR_RETICLE_SEARCHING_FLOOR")
            case .impossible: return L10n.t("AR_RETICLE_IMPOSSIBLE_FLOOR")
            }
        }
        switch (self, mode) {
        case (.ready, _):
            return L10n.t("AR_RETICLE_READY")
        case (.searching, .floor):
            return L10n.t("AR_RETICLE_SEARCHING_FLOOR")
        case (.searching, .wall):
            return L10n.t("AR_RETICLE_SEARCHING_WALL")
        case (.searching, .ceiling):
            return L10n.t("AR_RETICLE_SEARCHING_CEILING")
        case (.impossible, .floor):
            return L10n.t("AR_RETICLE_IMPOSSIBLE_FLOOR")
        case (.impossible, .wall):
            return L10n.t("AR_PLACEMENT_SURFACE_NEEDS_WALL")
        case (.impossible, .ceiling):
            return L10n.t("AR_PLACEMENT_SURFACE_NEEDS_HANGING_SUPPORT")
        }
    }
}

extension L10n {
    /// Texte accordé en nombre, lu dans `Localizable.stringsdict` : « 1 point »,
    /// « 3 points ». Les règles de pluriel sont celles de chaque langue, pas un
    /// « (s) » collé au mot.
    static func plural(_ key: String, _ count: Int) -> String {
        String.localizedStringWithFormat(NSLocalizedString(key, comment: ""), count)
    }
}

/// Ce que le coordinateur de la RA fait remonter pour l'habillage : l'état du
/// cercle, la plante sélectionnée et le nombre de plantes replacées.
struct ARVisualState: Equatable {
    var reticle: ARReticleState = .searching
    /// Identifiant catalogue de la plante sélectionnée, pour sa carte.
    var selectedPlantId: String? = nil
    /// Nombre de plantes du jardin, relevé à la fin d'un replacement.
    var plantCount: Int = 0
    /// Les plantes de l'aperçu du replacement, avec leur état et leur place.
    var replacedPlants: [ReplacedPlantItem] = []
}

/// Couleurs de la scène 3D, tirées des jetons du design system.
enum ARKitPalette {
    /// Cercle de visée prêt.
    static var ready: UIColor { UIColor(ArboreDesign.Colors.secondaryGreen) }
    /// Tracé du jardin et points de ses coins : trait plein, vert de marque
    /// (UI Kit, « RA · rouvrir un jardin, retracer »). La teinte la plus
    /// claire du vert de marque, pour rester lisible sur un sol sombre.
    static var outline: UIColor { UIColor(ArboreDesign.Colors.primaryGreenDark) }
    /// Cercle en recherche ou sur une surface refusée : neutre, l'état est
    /// dit par la consigne.
    static var neutral: UIColor { UIColor(ArboreDesign.Colors.cardLight) }
    /// Anneau au pied de la plante sélectionnée.
    static var selectionRing: UIColor { UIColor(ArboreDesign.Colors.cardLight) }
    static var selectionRingEdge: UIColor { UIColor(ArboreDesign.Colors.primaryGreenDark) }
    /// Repère d'une plante replacée, et repère à vérifier.
    /// Ancien tracé, en pointillés gris.
    static var formerOutline: UIColor { UIColor(ArboreDesign.Colors.textMutedDark) }
    static var marker: UIColor { UIColor(ArboreDesign.Colors.accentGold) }
    static var markerWarning: UIColor { UIColor(ArboreDesign.Colors.danger) }

    static func reticle(_ state: ARReticleState) -> UIColor {
        state == .ready ? ready : neutral
    }
}

/// Fond « verre clair » des consignes et panneaux de la RA : texte foncé,
/// lisible sur un mur blanc comme sur une pelouse (friction 51).
struct ARLightGlass<S: InsettableShape>: ViewModifier {
    let shape: S

    func body(content: Content) -> some View {
        content
            .background(
                shape
                    .fill(ArboreDesign.Colors.card.opacity(0.82))
                    .background(shape.fill(.ultraThinMaterial))
            )
            .overlay(shape.strokeBorder(ArboreDesign.Colors.border.opacity(0.82), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.14), radius: 8, x: 0, y: 3)
    }
}

extension View {
    func arLightGlass<S: InsettableShape>(_ shape: S) -> some View {
        modifier(ARLightGlass(shape: shape))
    }
}

/// L'état du cercle de visée, en mots, sous le cercle.
struct ARReticleStatusHint: View {
    let state: ARReticleState
    let mode: ARPlacementMode
    /// Vrai pendant le retracé du contour : la consigne parle de coins.
    var tracing: Bool = false

    var body: some View {
        HStack(spacing: 7) {
            switch state {
            case .ready:
                Circle()
                    .fill(ArboreDesign.Colors.primaryGreen)
                    .frame(width: 8, height: 8)
            case .impossible:
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(ArboreDesign.Colors.dangerText)
            case .searching:
                EmptyView()
            }
            Text(state.message(for: mode, tracing: tracing))
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(ArboreDesign.Colors.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .arLightGlass(Capsule())
        .padding(.horizontal, 24)
        .accessibilityElement(children: .combine)
        .allowsHitTesting(false)
    }
}
