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
    /// Rien à dire, ou une autre interface occupe l'écran.
    case hidden
    /// Une surface est prête et aucune plante n'est choisie : toucher ouvre le
    /// choix de la plante.
    case surfaceReadyChoosePlant

    /// Ce que la vue RA sait au moment d'afficher la consigne.
    struct Input: Equatable {
        /// Vrai quand une autre interface occupe l'écran (sélecteur ouvert,
        /// mode photo, relocalisation, message en cours...).
        var isSuppressed = false
        /// Vrai quand une surface utilisable est sous le réticule.
        var surfaceReady = false
        /// Vrai quand une plante est choisie pour être posée.
        var hasChosenPlant = false
    }

    /// Le seul endroit où se décide la consigne. Les cas sont examinés par
    /// ordre de priorité ; le premier qui s'applique l'emporte.
    static func resolve(_ input: Input) -> ReticleHintState {
        if input.isSuppressed { return .hidden }
        if input.surfaceReady, !input.hasChosenPlant { return .surfaceReadyChoosePlant }
        return .hidden
    }

    /// Le texte de la consigne ; `nil` quand il n'y a rien à afficher.
    var text: String? {
        switch self {
        case .hidden: return nil
        case .surfaceReadyChoosePlant: return L10n.t("AR_HINT_SURFACE_READY_TAP")
        }
    }

    /// Le signe devant le texte.
    var symbol: ReticleHintSymbol {
        switch self {
        case .hidden: return .none
        case .surfaceReadyChoosePlant: return .readyDot
        }
    }
}

/// Signe placé devant le texte de la consigne.
enum ReticleHintSymbol: Equatable {
    case none
    /// Pastille pleine : la surface est prête.
    case readyDot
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
                        .fill(ArboreDesign.Colors.primaryGreen)
                        .frame(width: 8, height: 8)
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
            .background(
                Capsule()
                    .fill(ArboreDesign.Colors.card.opacity(0.82))
                    .background(Capsule().fill(.ultraThinMaterial))
            )
            .overlay(Capsule().stroke(ArboreDesign.Colors.border.opacity(0.82), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.14), radius: 8, x: 0, y: 3)
            .padding(.horizontal, 24)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(text)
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
