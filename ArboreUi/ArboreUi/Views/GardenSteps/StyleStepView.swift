import SwiftUI

struct StyleStepView: View {
    @ObservedObject var state: GardenWizardState
    // Observe la config distante pour le gating premium des styles (#236).
    // En bêta `membership.enforced == false` → aucun style n'est verrouillé.
    @ObservedObject private var remoteConfig = RemoteConfigService.shared
    let onNext: () -> Void
    /// Appelé dès qu'une réponse est choisie : le questionnaire passe seul à
    /// l'étape suivante (friction F1). « Continuer » reste pour revenir sur une
    /// étape déjà répondue.
    let onChoose: () -> Void
    let onBack: () -> Void

    /// Hauteur réelle de la zone des boutons, mesurée plutôt que devinée.
    ///
    /// Elle valait 120 en dur depuis `e7ab5fc1` (décembre 2025) : assez au
    /// réglage de texte par défaut, plus du tout dès que la personne agrandit
    /// le texte, puisque les deux boutons grandissent et que la marge, elle,
    /// ne bougeait pas. « Champêtre & sauvage » et « Zen & japonais » finissent
    /// alors sous le bouton, sans qu'aucun défilement ne les en sorte.
    @State private var hauteurBoutons: CGFloat = 120

    /// Dégagement sous la grille : la zone des boutons, plus une marge.
    private var margeBasse: CGFloat { hauteurBoutons + 16 }

    /// Aux tailles de texte Accessibilité, une seule colonne de cartes, et
    /// tout l'écran défile d'un bloc, boutons compris : sur deux colonnes, le
    /// titre des cartes se coupait au milieu des mots, et le titre de l'étape
    /// était tronqué (accessibilité A14 et A15).
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var texteAgrandi: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        ZStack {
            ArboreDesign.Colors.background
                .ignoresSafeArea()

            if texteAgrandi {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        header
                        grille(colonnes: 1)
                            .padding(.bottom, 24)
                        boutons
                            .padding(.horizontal, 24)
                            .padding(.bottom, 32)
                    }
                }
            } else {
                VStack(spacing: 0) {
                    header

                    // Grid of style cards
                    ScrollView(showsIndicators: false) {
                        grille(colonnes: 2)
                            .padding(.bottom, margeBasse)
                    }
                }
            }
        }
        // Zone boutons collée au bottom, avec fond qui descend jusqu’en bas
        .safeAreaInset(edge: .bottom) {
            if !texteAgrandi {
                boutons
                    .padding(.horizontal, 24)
                    .padding(.top, 12)
                    .padding(.bottom, 32)
                    .background(
                        GeometryReader { geo in
                            // Le dégradé épouse la zone au lieu d'une hauteur fixe de
                            // 260, qui mordait d'une centaine de points sur la grille
                            // et voilait la dernière rangée de cartes.
                            LinearGradient(
                                colors: [
                                    ArboreDesign.Colors.background.opacity(0),
                                    ArboreDesign.Colors.background.opacity(0.99),
                                    ArboreDesign.Colors.background
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .ignoresSafeArea(edges: .bottom)
                            .onAppear { hauteurBoutons = geo.size.height }
                            .onChange(of: geo.size.height) { _, nouvelle in
                                hauteurBoutons = nouvelle
                            }
                        }
                    )
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.t("WIZARD_STYLE_TITLE"))
                .accessibilityAddTraits(.isHeader)
                .font(ArboreFont.scaled(size: 28, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
            
            Text(L10n.t("WIZARD_STYLE_SUBTITLE"))
                .font(ArboreFont.scaled(size: 15))
                .foregroundColor(ArboreDesign.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 24)
    }

    private func grille(colonnes: Int) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: colonnes), spacing: 16) {
            ForEach(GardenStyle.allCases) { style in
                let isLocked = remoteConfig.isStyleLocked(forKey: style.key)
                StyleCard(
                    style: style,
                    isSelected: state.style == style
                ) {
                    // Style verrouillé (premium, gating actif) : on ne
                    // sélectionne pas. Le paywall sera branché avec #4.
                    guard !isLocked else { return }
                    state.style = style
                    onChoose()
                }
                .overlay(alignment: .topTrailing) {
                    if isLocked {
                        Image(systemName: "lock.fill")
                            .font(ArboreFont.scaled(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .padding(7)
                            .background(Color.black.opacity(0.45), in: Circle())
                            .padding(10)
                    }
                }
                .opacity(isLocked ? 0.55 : 1)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 15)
    }

    private var boutons: some View {
        VStack(spacing: 12) {
            Button(action: onNext) {
                HStack {
                    Text(L10n.t("COMMON_CONTINUE"))
                    Image(systemName: "arrow.right")
                }
            }
            .buttonStyle(PrimaryWizardButtonStyle(isEnabled: state.style != nil))
            .disabled(state.style == nil)
            
            Button(L10n.t("COMMON_BACK")) { onBack() }
                .buttonStyle(SecondaryWizardButtonStyle())
        }
    }
}
