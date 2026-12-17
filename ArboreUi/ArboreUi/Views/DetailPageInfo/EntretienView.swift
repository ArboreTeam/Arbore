import SwiftUI

struct EntretienView: View {
    @EnvironmentObject var themeManager: ThemeManager
    @Environment(\.colorScheme) private var colorScheme

    /// Infos "care" de la plante courante (hebdo, mensuel, annuel, tips)
    let care: CareInfo?

    var body: some View {
        ZStack {
            ArboreDesign.Colors.background
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {

                    headerHero

                    if let care = care, hasAnyCareInfo(care) {
                        if let weekly = care.weekly, !weekly.isEmpty {
                            routineSection(
                                icon: ArboreIcons.calendrierCoche,
                                iconColor: ArboreDesign.Colors.success,
                                title: NSLocalizedString("ENTDETAIL_SECTION_WEEKLY_TITLE", comment: ""),
                                tips: weekly
                            )
                        }

                        if let monthly = care.monthly, !monthly.isEmpty {
                            routineSection(
                                icon: ArboreIcons.calendrierMois,
                                iconColor: ArboreDesign.Colors.success,
                                title: NSLocalizedString("ENTDETAIL_SECTION_MONTHLY_TITLE", comment: ""),
                                tips: monthly
                            )
                        }

                        if let yearly = care.yearly, !yearly.isEmpty {
                            routineSection(
                                icon: ArboreIcons.calendrierSaisons,
                                iconColor: ArboreDesign.Colors.success,
                                title: NSLocalizedString("ENTDETAIL_SECTION_YEARLY_TITLE", comment: ""),
                                tips: yearly
                            )
                        }

                        if let extra = care.extraTips, !extra.isEmpty {
                            routineSection(
                                icon: ArboreIcons.ampoule,
                                iconColor: ArboreDesign.Colors.accentGold,
                                title: NSLocalizedString("ENTDETAIL_SECTION_EXTRA_TITLE", comment: ""),
                                tips: extra,
                                asTasks: false
                            )
                        }

                        creerChecklistCTA
                    } else {
                        // Aucune donnée -> message par défaut
                        CareSectionCard(
                            icon: ArboreIcons.cerveauFeuille,
                            iconColor: ArboreDesign.Colors.primaryGreen,
                            title: NSLocalizedString("ENTDETAIL_INFO_UNAVAILABLE_TITLE", comment: "")
                        ) {
                            Text(NSLocalizedString("ENTDETAIL_INFO_UNAVAILABLE_BODY", comment: ""))
                                .font(ArboreFont.scaled(size: 14))
                                .foregroundColor(secondaryTextColor)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        creerChecklistCTA
                    }
                }
                .padding(.top, 16)
                .padding(.horizontal, 16)
                .padding(.bottom, 56)
            }
        }
        .navigationTitle(NSLocalizedString("ENTDETAIL_NAV_TITLE", comment: ""))
        .navigationBarTitleDisplayMode(.inline)
        // Friction F11, corrigée sur la fiche plante (#874) puis sur la page
        // santé (#884), jamais sur les autres pages du guide : sans fond, la
        // barre d'onglets reste transparente et la dernière carte se lit à
        // travers. Même correctif, pour la même raison.
        .toolbarBackground(ArboreDesign.Colors.background, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
    }

    // MARK: - Helpers couleurs

    private var primaryTextColor: Color {
        colorScheme == .dark ? .white : .black
    }

    private var secondaryTextColor: Color {
        colorScheme == .dark ? .white.opacity(0.7) : .black.opacity(0.7)
    }

    // Sous-titre dynamique du header
    private var subtitleText: String {
        if let care = care, hasAnyCareInfo(care) {
            return NSLocalizedString("ENTDETAIL_HEADER_SUBTITLE_WITH_DATA", comment: "")
        } else {
            return NSLocalizedString("ENTDETAIL_HEADER_SUBTITLE_NO_DATA", comment: "")
        }
    }

    // MARK: - HEADER

    private var headerHero: some View {
        ZStack {
            RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous)
                .fill(ArboreDesign.Colors.card)
                .overlay(
                    RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous)
                        .stroke(ArboreDesign.Colors.border, lineWidth: 1)
                )
                .shadow(color: ArboreDesign.Colors.shadow, radius: 10, x: 0, y: 4)

            VStack(alignment: .leading, spacing: 14) {
                AccessibleHStack(alignment: .center, spacing: 14) {
                    // Icône du CSV de la DA v2, comme sur la page Santé.
                    ArboreIcon(ArboreIcons.cerveauFeuille, size: 64)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(NSLocalizedString("ENTDETAIL_HEADER_TITLE", comment: ""))
                            .font(ArboreFont.scaled(size: 24, weight: .bold))
                            .foregroundColor(ArboreDesign.Colors.textPrimary)

                        Text(subtitleText)
                            .font(ArboreFont.scaled(size: 14, weight: .medium))
                            .foregroundColor(ArboreDesign.Colors.textSecondary)
                            // Deux lignes au plus, comme sur le kit : une
                            // seule coupait la valeur en plein milieu.
                            .lineLimitHorsAccessibilite(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer()
                }

                Text(NSLocalizedString("ENTDETAIL_HEADER_DESCRIPTION", comment: ""))
                    .font(ArboreFont.scaled(size: 13))
                    .foregroundColor(ArboreDesign.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(18)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Routines (sections dynamiques)

    private func hasAnyCareInfo(_ care: CareInfo) -> Bool {
        if let w = care.weekly, !w.isEmpty { return true }
        if let m = care.monthly, !m.isEmpty { return true }
        if let y = care.yearly, !y.isEmpty { return true }
        if let e = care.extraTips, !e.isEmpty { return true }
        return false
    }

    private func routineSection(
        icon: String,
        iconColor: Color,
        title: String,
        tips: [String],
        /// Une routine est une tâche : elle garde sa coche. Une astuce n'en
        /// est pas une : elle prend la puce commune, comme sur le kit.
        asTasks: Bool = true
    ) -> some View {
        CareSectionCard(
            icon: icon,
            iconColor: iconColor,
            title: title
        ) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(tips, id: \.self) { tip in
                    if asTasks {
                        CareChecklistRow(text: tip)
                    } else {
                        GuideBulletRow(text: tip)
                    }
                }
            }
        }
    }

    // MARK: - CTA

    private var creerChecklistCTA: some View {
        Button(action: {
            // TODO: future feature : checklist d’entretien personnalisée
        }) {
            HStack(spacing: 8) {
                Image(systemName: "checklist")
                Text(NSLocalizedString("ENTDETAIL_CTA_CREATE_CHECKLIST_TITLE", comment: ""))
            }
        }
        .buttonStyle(.arborePrimary)
        .padding(.horizontal, 20)
    }
}

// MARK: - Subviews spécifiques Entretien

private struct CareSectionCard<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme

    let icon: String
    let iconColor: Color
    let title: String
    let content: Content

    init(icon: String, iconColor: Color, title: String, @ViewBuilder content: () -> Content) {
        self.icon = icon
        self.iconColor = iconColor
        self.title = title
        self.content = content()
    }

    private var cardBackgroundColor: Color {
        colorScheme == .dark
        ? Color(red: 0.11, green: 0.11, blue: 0.12)
        : Color(red: 0.95, green: 0.95, blue: 0.96)
    }

    private var titleColor: Color {
        colorScheme == .dark ? .white : .black
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ArboreIcon(icon, size: 40)

                Text(title)
                    .font(ArboreFont.scaled(size: 18, weight: .semibold))
                    .foregroundColor(titleColor)

                Spacer()
            }

            content
                .environment(\.guideSectionColor, iconColor)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(cardBackgroundColor)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(ArboreDesign.Colors.border, lineWidth: 1)
                )
        )
    }
}

private struct CareChecklistRow: View {
    @Environment(\.colorScheme) private var colorScheme
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(ArboreFont.scaled(size: 16))
                .foregroundColor(ArboreDesign.Colors.success)
                .padding(.top, 2)

            Text(text)
                .font(ArboreFont.scaled(size: 14))
                .foregroundColor(colorScheme == .dark ? .white.opacity(0.9) : .black.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
    }
}
