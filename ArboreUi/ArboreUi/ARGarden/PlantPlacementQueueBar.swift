import SwiftUI

/// La file « à placer », au-dessus du dock de la RA (UI Kit v0.19,
/// « RA · plantes à placer »).
///
/// Verre clair, texte foncé : le compteur (« À placer · 1/7 »), le nom de la
/// plante en tête, les vignettes des suivantes et « Passer ». Les vignettes sont
/// les photos des plantes, les mêmes que sur les cartes du jardin suggéré ; une
/// plante encore en téléchargement porte un anneau et ne peut pas passer en
/// tête.
struct PlantPlacementQueueBar: View {

    /// Identifiant d'accessibilité, pour les tests d'interface.
    static let accessibilityIdentifier = "ar.placementQueue"
    /// Nombre de vignettes montrées après la tête ; au-delà, « +N ».
    static let visibleFollowers = 2

    let queue: PlantPlacementQueue
    let onSkip: () -> Void
    let onPromote: (String) -> Void

    var body: some View {
        if let tete = queue.head {
            let suivantes = queue.entries.filter { $0.id != tete.id }
            HStack(spacing: 10) {
                Thumbnail(entry: tete, size: 40)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.f("AR_QUEUE_COUNTER_FORMAT", queue.headPosition, queue.total))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(ArboreDesign.Colors.textSecondary)
                    Text(tete.plant.displayName)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(ArboreDesign.Colors.textPrimary)
                        .lineLimit(1)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L10n.f("AR_QUEUE_ACCESSIBILITY_FORMAT",
                                           queue.headPosition, queue.total, tete.plant.displayName))
                // Un rôle : sans trait, VoiceOver lisait « À placer… » sans
                // dire ce que c'était (A30). Texte qui change à chaque pose.
                .accessibilityAddTraits([.isStaticText, .updatesFrequently])
                .accessibilityIdentifier(Self.accessibilityIdentifier)

                Spacer(minLength: 4)

                HStack(spacing: -6) {
                    ForEach(suivantes.prefix(Self.visibleFollowers)) { entree in
                        Button { onPromote(entree.id) } label: {
                            Thumbnail(entry: entree, size: 30)
                        }
                        .buttonStyle(.plain)
                        .disabled(!entree.isReady)
                        .accessibilityLabel(L10n.f("AR_QUEUE_PROMOTE_ACCESSIBILITY_FORMAT", entree.plant.displayName))
                    }
                    if suivantes.count > Self.visibleFollowers {
                        Text("+\(suivantes.count - Self.visibleFollowers)")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(ArboreDesign.Colors.textPrimary)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(ArboreDesign.Colors.softSurface))
                            .overlay(Circle().stroke(ArboreDesign.Colors.card, lineWidth: 2))
                            .accessibilityHidden(true)
                    }
                }

                if !suivantes.isEmpty {
                    Button(action: onSkip) {
                        Text(L10n.t("AR_QUEUE_SKIP"))
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(ArboreDesign.Colors.primaryGreen)
                            .padding(.horizontal, 10)
                            .frame(height: 32)
                            // Même dessin, mais 44 pt qui réagissent (A32).
                            .zoneDeToucherMinimale()
                    }
                    .accessibilityHint(L10n.t("AR_QUEUE_SKIP_HINT"))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .arLightGlass(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .opacity(queue.isSuspended ? 0.55 : 1)
            .allowsHitTesting(!queue.isSuspended)
        }
    }

    /// La photo de la plante, avec un anneau tant que son modèle se télécharge.
    private struct Thumbnail: View {
        let entry: PlantPlacementQueue.Entry
        let size: CGFloat

        var body: some View {
            ZStack {
                Circle().fill(ArboreDesign.Colors.softSurface)
                if let lien = entry.plant.currentThumbnailURL {
                    AsyncImage(url: lien) { phase in
                        if case .success(let image) = phase {
                            image.resizable().aspectRatio(contentMode: .fill)
                        } else {
                            Image(systemName: "leaf.fill")
                                .font(.system(size: size * 0.4, weight: .semibold))
                                .foregroundStyle(ArboreDesign.Colors.primaryGreen)
                        }
                    }
                } else {
                    Image(systemName: "leaf.fill")
                        .font(.system(size: size * 0.4, weight: .semibold))
                        .foregroundStyle(ArboreDesign.Colors.primaryGreen)
                }
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay(Circle().stroke(ArboreDesign.Colors.card, lineWidth: 2))
            .overlay {
                if !entry.isReady {
                    ProgressView()
                        .controlSize(.mini)
                        .frame(width: size, height: size)
                        .background(Circle().fill(ArboreDesign.Colors.card.opacity(0.6)))
                }
            }
        }
    }
}
