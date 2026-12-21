import SwiftUI

// La consigne sous le réticule : une seule capsule dans toute la RA, pilotée
// par un seul état, calculé à un seul endroit.
//
// Chaque évolution de la RA ajoute ses cas ICI, dans `ReticleHintState`, au
// lieu de poser sa propre capsule : deux consignes ne peuvent donc pas se
// superposer, par construction. La vue RA ne fait que rassembler ce qu'elle
// sait (`Input`) et afficher `ReticleHint`.

/// Ce que dit la capsule sous le réticule.
enum ReticleHintState: Equatable {
    /// Une autre interface occupe l'écran.
    case hidden
    /// Une plante a été sélectionnée volontairement : toucher ailleurs la relâche.
    case releaseSelection
    /// Le réticule est sur une plante posée : toucher la sélectionne.
    case editPlant
    /// Une surface est prête et aucune plante n'est choisie : toucher ouvre le
    /// choix de la plante.
    case surfaceReadyChoosePlant
    /// Une surface est prête et une plante est choisie : toucher la pose.
    case readyToPlant
    /// Une surface est prête et la plante en tête de la file « à placer »
    /// attend : la consigne la nomme (UI Kit v0.19).
    case readyToPlantQueued(String)
    /// Aucune surface utilisable sous le réticule, ou surface encore instable.
    case searching(ARPlacementMode)
    /// Une surface est là, mais on ne peut pas y planter dans ce mode.
    case impossible(ARPlacementMode)
    /// On retrace le contour d'un jardin : toucher ajoute un coin.
    case traceCorner

    /// Ce que la vue RA sait au moment d'afficher la consigne.
    struct Input: Equatable {
        /// Vrai quand une autre interface occupe l'écran (sélecteur ouvert,
        /// mode photo, relocalisation, message en cours...).
        var isSuppressed = false
        /// L'état du cercle de visée.
        var reticle: ARReticleState = .searching
        /// Le mode de pose : la recherche nomme la surface cherchée.
        var mode: ARPlacementMode = .floor
        /// Vrai pendant le retracé du contour d'un jardin rouvert.
        var isTracing = false
        /// Vrai quand une plante est choisie pour être posée.
        var hasChosenPlant = false
        /// Le nom de la plante en tête de la file « à placer », si la file est
        /// active.
        var queueHeadName: String? = nil
        /// Vrai quand une plante posée a été sélectionnée par un geste de
        /// l'utilisateur. Celle que la pose sélectionne d'office ne compte
        /// pas : le toucher suivant pose la plante suivante.
        var hasVoluntarySelection = false
        /// Vrai quand le réticule est sur une plante posée.
        var aimsAtPlant = false
    }

    /// Le seul endroit où se décide la consigne. Les cas sont examinés par
    /// ordre de priorité ; le premier qui s'applique l'emporte.
    ///
    /// 1. le retracé, où l'on ne plante pas : toucher ajoute un coin ;
    /// 2. une plante sélectionnée volontairement : toucher ailleurs la relâche ;
    /// 3. une plante visée : toucher la sélectionne (elle prime sur la
    ///    surface qui est derrière elle) ;
    /// 4. une surface prête sans plante choisie : toucher ouvre le choix ;
    /// 5. une surface prête avec une plante choisie : toucher la pose ;
    /// 6. la recherche, ou une surface refusée.
    static func resolve(_ input: Input) -> ReticleHintState {
        if input.isSuppressed { return .hidden }
        if input.isTracing {
            // Le contour se trace au sol, quel que soit le mode de pose.
            switch input.reticle {
            case .ready: return .traceCorner
            case .searching: return .searching(.floor)
            case .impossible: return .impossible(.floor)
            }
        }
        if input.hasVoluntarySelection { return .releaseSelection }
        if input.aimsAtPlant { return .editPlant }
        switch input.reticle {
        case .ready:
            guard input.hasChosenPlant else { return .surfaceReadyChoosePlant }
            if let nom = input.queueHeadName { return .readyToPlantQueued(nom) }
            return .readyToPlant
        case .searching: return .searching(input.mode)
        case .impossible: return .impossible(input.mode)
        }
    }

    /// Le texte de la consigne ; `nil` quand il n'y a rien à afficher.
    var text: String? {
        switch self {
        case .hidden: return nil
        case .releaseSelection: return L10n.t("AR_HINT_TAP_ELSEWHERE_TO_RELEASE")
        case .editPlant: return L10n.t("AR_HINT_TAP_TO_EDIT")
        case .surfaceReadyChoosePlant: return L10n.t("AR_HINT_SURFACE_READY_TAP")
        case .readyToPlant: return ARReticleState.ready.message(for: .floor)
        case .readyToPlantQueued(let nom): return L10n.f("AR_HINT_TAP_TO_PLANT_NAMED", nom)
        case .searching(let mode): return ARReticleState.searching.message(for: mode)
        case .impossible(let mode): return ARReticleState.impossible.message(for: mode)
        case .traceCorner: return ARReticleState.ready.message(for: .floor, tracing: true)
        }
    }

    /// Le signe devant le texte.
    var symbol: ReticleHintSymbol {
        switch self {
        case .hidden, .searching, .releaseSelection: return .none
        case .editPlant: return .systemImage("pencil")
        case .surfaceReadyChoosePlant, .readyToPlant, .readyToPlantQueued, .traceCorner: return .readyDot
        case .impossible: return .refused
        }
    }
}

/// Signe placé devant le texte de la consigne.
enum ReticleHintSymbol: Equatable {
    case none
    /// Pastille pleine : la surface est prête.
    case readyDot
    /// Croix : la surface est refusée.
    case refused
    case systemImage(String)
}

/// La capsule sous le réticule. Il n'y en a qu'une dans la vue RA.
///
/// Texte foncé sur verre clair, jamais du blanc sur gris : la consigne doit
/// rester lisible devant un mur blanc comme devant une pelouse (UI Kit, « Vue
/// RA · repères », friction 51).
struct ReticleHint: View {
    /// Identifiant d'accessibilité de la capsule, pour vérifier qu'il n'y en a
    /// jamais plus d'une à l'écran.
    static let accessibilityIdentifier = "ar.reticleHint"

    let state: ReticleHintState

    var body: some View {
        if let text = state.text {
            HStack(spacing: 7) {
                switch state.symbol {
                case .none:
                    EmptyView()
                case .readyDot:
                    Circle()
                        .fill(Color(ArboreDesign.ARGuideStyle.guide))
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)
                case .refused:
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(ArboreDesign.Colors.dangerText)
                        .accessibilityHidden(true)
                case .systemImage(let name):
                    Image(systemName: name)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(ArboreDesign.Colors.textPrimary)
                        .accessibilityHidden(true)
                }
                Text(text)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(ArboreDesign.Colors.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    // Le texte change d'un coup : un fondu enchaîné laisserait
                    // l'ancien et le nouveau lisibles l'un sur l'autre.
                    .contentTransition(.identity)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .arLightGlass(Capsule())
            .padding(.horizontal, 24)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(text)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(Self.accessibilityIdentifier)
            .allowsHitTesting(false)
            // Quand la consigne change, tout le contenu de la capsule (signe,
            // texte, largeur) change immédiatement, sans animation. Seules
            // l'apparition et la disparition de la capsule entière sont fondues.
            .animation(nil, value: state)
            .transition(.opacity)
        }
    }
}
