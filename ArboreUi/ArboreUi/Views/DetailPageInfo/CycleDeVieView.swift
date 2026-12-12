import SwiftUI

struct CycleDeVieView: View {
    @EnvironmentObject var themeManager: ThemeManager
    @Environment(\.colorScheme) private var colorScheme

    /// Infos "Cycle de vie" de la plante courante (vient de ta DB)
    let lifecycle: LifeCycleInfo?

    var body: some View {
        ZStack {
            ArboreDesign.Colors.background
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {

                    headerHero

                    if let lifecycle = lifecycle {
                        if hasPhaseInfo(lifecycle: lifecycle) {
                            phasesSection(lifecycle: lifecycle)
                        }

                        if hasCareInfo(lifecycle: lifecycle) {
                            careSection(lifecycle: lifecycle)
                        }

                        outilsUtilesSection
                        planifierCycleCTA
                    } else {
                        LifecycleSectionCard(
                            icon: ArboreIcons.calendrierSaisons,
                            iconColor: ArboreDesign.Colors.accentGold,
                            title: NSLocalizedString("LIFECYCLEDETAIL_INFO_UNAVAILABLE_TITLE", comment: "")
                        ) {
                            Text(NSLocalizedString("LIFECYCLEDETAIL_INFO_UNAVAILABLE_BODY", comment: ""))
                                .font(ArboreFont.scaled(size: 14))
                                .foregroundColor(secondaryTextColor)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        outilsUtilesSection
                        planifierCycleCTA
                    }
                }
                .padding(.top, 16)
                .padding(.horizontal, 16)
                .padding(.bottom, 56)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle(NSLocalizedString("LIFECYCLEDETAIL_NAV_TITLE", comment: ""))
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

    // MARK: - Sous-titre header (hors ViewBuilder)

    private var headerSubtitle: String {
        if let growth = lifecycle?.growth, !growth.isEmpty {
            let format = NSLocalizedString("LIFECYCLEDETAIL_HEADER_GROWTH_FORMAT", comment: "")
            return String(format: format, growth)
        }
        if let flowering = lifecycle?.flowering, !flowering.isEmpty {
            let format = NSLocalizedString("LIFECYCLEDETAIL_HEADER_FLOWERING_FORMAT", comment: "")
            return String(format: format, flowering)
        }
        if let dormancy = lifecycle?.dormancy, !dormancy.isEmpty {
            let format = NSLocalizedString("LIFECYCLEDETAIL_HEADER_DORMANCY_FORMAT", comment: "")
            return String(format: format, dormancy)
        }
        return NSLocalizedString("LIFECYCLEDETAIL_HEADER_DEFAULT_SUBTITLE", comment: "")
    }

    // MARK: - HEADER

    private var headerHero: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(hex: "#1E293B"), // bleu nuit
                            Color(hex: "#4C1D95")  // violet profond
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: Color.black.opacity(0.35), radius: 18, x: 0, y: 10)

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(ArboreDesign.Colors.softSurface)
                            .frame(width: 64, height: 64)
                        Image(systemName: "calendar")
                            .font(ArboreFont.scaled(size: 30))
                            .foregroundColor(ArboreDesign.Colors.accentGold)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(NSLocalizedString("LIFECYCLEDETAIL_HEADER_TITLE", comment: ""))
                            .font(ArboreFont.scaled(size: 24, weight: .bold))
                            .foregroundColor(ArboreDesign.Colors.textPrimary)

                        Text(headerSubtitle)
                            .font(ArboreFont.scaled(size: 14, weight: .medium))
                            .foregroundColor(ArboreDesign.Colors.textSecondary)
                            .lineLimit(1)
                    }

                    Spacer()
                }

                if let lifecycle = lifecycle,
                   hasPhaseInfo(lifecycle: lifecycle) {

                    Divider()
                        .background(ArboreDesign.Colors.border)

                    HStack(spacing: 10) {
                        if let growth = lifecycle.growth, !growth.isEmpty {
                            LifecycleHeaderPill(icon: "leaf.fill", text: growth)
                        }
                        if let dormancy = lifecycle.dormancy, !dormancy.isEmpty {
                            LifecycleHeaderPill(icon: "moon.zzz.fill", text: dormancy)
                        }
                    }
                } else {
                    Text(NSLocalizedString("LIFECYCLEDETAIL_HEADER_FALLBACK_TEXT", comment: ""))
                        .font(ArboreFont.scaled(size: 13))
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(18)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Section 1 : Phases du cycle

    private func hasPhaseInfo(lifecycle: LifeCycleInfo) -> Bool {
        if let g = lifecycle.growth, !g.isEmpty { return true }
        if let f = lifecycle.flowering, !f.isEmpty { return true }
        if let d = lifecycle.dormancy, !d.isEmpty { return true }
        return false
    }

    private func phasesSection(lifecycle: LifeCycleInfo) -> some View {
        LifecycleSectionCard(
            icon: ArboreIcons.sablierSoleil,
            iconColor: ArboreDesign.Colors.accentGold,
            title: NSLocalizedString("LIFECYCLEDETAIL_SECTION_PHASES_TITLE", comment: "")
        ) {
            VStack(alignment: .leading, spacing: 12) {
                if let growth = lifecycle.growth, !growth.isEmpty {
                    LifecycleKeyValueRow(
                        label: NSLocalizedString("LIFECYCLEDETAIL_SECTION_PHASES_GROWTH_LABEL", comment: ""),
                        value: growth
                    )
                }
                if let flowering = lifecycle.flowering, !flowering.isEmpty {
                    LifecycleKeyValueRow(
                        label: NSLocalizedString("LIFECYCLEDETAIL_SECTION_PHASES_FLOWERING_LABEL", comment: ""),
                        value: flowering
                    )
                }
                if let dormancy = lifecycle.dormancy, !dormancy.isEmpty {
                    LifecycleKeyValueRow(
                        label: NSLocalizedString("LIFECYCLEDETAIL_SECTION_PHASES_DORMANCY_LABEL", comment: ""),
                        value: dormancy
                    )
                }

                let text = buildPhasesDescription(lifecycle: lifecycle)
                if !text.isEmpty {
                    Text(text)
                        .font(ArboreFont.scaled(size: 14))
                        .foregroundColor(secondaryTextColor)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                }
            }
        }
    }

    private func buildPhasesDescription(lifecycle: LifeCycleInfo) -> String {
        var parts: [String] = []

        if let growth = lifecycle.growth, !growth.isEmpty {
            let format = NSLocalizedString("LIFECYCLEDETAIL_SECTION_PHASES_GROWTH_FORMAT", comment: "")
            parts.append(String(format: format, growth.lowercased()))
        }
        if let flowering = lifecycle.flowering, !flowering.isEmpty {
            let format = NSLocalizedString("LIFECYCLEDETAIL_SECTION_PHASES_FLOWERING_FORMAT", comment: "")
            parts.append(String(format: format, flowering.lowercased()))
        }
        if let dormancy = lifecycle.dormancy, !dormancy.isEmpty {
            let format = NSLocalizedString("LIFECYCLEDETAIL_SECTION_PHASES_DORMANCY_FORMAT", comment: "")
            parts.append(String(format: format, dormancy.lowercased()))
        }

        return parts.joined(separator: " ")
    }

    // MARK: - Section 2 : Entretien lié au cycle

    private func hasCareInfo(lifecycle: LifeCycleInfo) -> Bool {
        if let f = lifecycle.fertilizer, !f.isEmpty { return true }
        if let p = lifecycle.pruning, !p.isEmpty { return true }
        return false
    }

    private func careSection(lifecycle: LifeCycleInfo) -> some View {
        LifecycleSectionCard(
            icon: ArboreIcons.semisGodetOrganique,
            iconColor: ArboreDesign.Colors.success,
            title: NSLocalizedString("LIFECYCLEDETAIL_SECTION_CARE_TITLE", comment: "")
        ) {
            VStack(alignment: .leading, spacing: 12) {
                if let fertilizer = lifecycle.fertilizer, !fertilizer.isEmpty {
                    LifecycleKeyValueRow(
                        label: NSLocalizedString("LIFECYCLEDETAIL_SECTION_CARE_FERTILIZER_LABEL", comment: ""),
                        value: fertilizer
                    )
                }
                if let pruning = lifecycle.pruning, !pruning.isEmpty {
                    LifecycleKeyValueRow(
                        label: NSLocalizedString("LIFECYCLEDETAIL_SECTION_CARE_PRUNING_LABEL", comment: ""),
                        value: pruning
                    )
                }
            }
        }
    }

    // MARK: - Outils utiles (UI fixe)

    private var outilsUtilesSection: some View {
        LifecycleSectionCard(
            icon: ArboreIcons.pulverisateur,
            iconColor: ArboreDesign.Colors.accentGold,
            title: NSLocalizedString("LIFECYCLEDETAIL_TOOLS_TITLE", comment: "")
        ) {
            VStack(alignment: .leading, spacing: 12) {
                LifecycleToolRow(
                    systemIcon: "calendar.badge.clock",
                    title: NSLocalizedString("LIFECYCLEDETAIL_TOOLS_AGENDA_TITLE", comment: ""),
                    subtitle: NSLocalizedString("LIFECYCLEDETAIL_TOOLS_AGENDA_SUBTITLE", comment: "")
                )
                LifecycleToolRow(
                    systemIcon: "bell.badge",
                    title: NSLocalizedString("LIFECYCLEDETAIL_TOOLS_REMINDERS_TITLE", comment: ""),
                    subtitle: NSLocalizedString("LIFECYCLEDETAIL_TOOLS_REMINDERS_SUBTITLE", comment: "")
                )
            }
        }
    }

    // MARK: - CTA (UI fixe)

    private var planifierCycleCTA: some View {
        Button(action: {
            // TODO: plus tard : ouvrir une vue de planning / rappels
        }) {
            HStack(spacing: 10) {
                Image(systemName: "calendar.badge.plus")
                Text(NSLocalizedString("LIFECYCLEDETAIL_CTA_PLAN_TITLE", comment: ""))
            }
        }
        .buttonStyle(.arborePrimary)
        .padding(.horizontal, 20)
    }
}

// MARK: - Subviews

private struct LifecycleSectionCard<Content: View>: View {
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

private struct LifecycleKeyValueRow: View {
    @Environment(\.colorScheme) private var colorScheme
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(ArboreFont.scaled(size: 14, weight: .semibold))
                .foregroundColor(colorScheme == .dark ? .white : .black)
            Spacer()
            Text(value)
                .font(ArboreFont.scaled(size: 14))
                .foregroundColor(colorScheme == .dark ? .white.opacity(0.8) : .black.opacity(0.8))
        }
    }
}

private struct LifecycleBulletRow: View {
    @Environment(\.colorScheme) private var colorScheme
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "circle.fill")
                .font(ArboreFont.scaled(size: 6))
                .foregroundColor(ArboreDesign.Colors.accentGold)
                .padding(.top, 5)

            Text(text)
                .font(ArboreFont.scaled(size: 13))
                .foregroundColor(colorScheme == .dark ? .white.opacity(0.8) : .black.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
    }
}

private struct LifecycleToolRow: View {
    @Environment(\.colorScheme) private var colorScheme
    let systemIcon: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemIcon)
                .font(ArboreFont.scaled(size: 18))
                .foregroundColor(ArboreDesign.Colors.accentGold)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(ArboreFont.scaled(size: 15, weight: .semibold))
                    .foregroundColor(colorScheme == .dark ? .white : .black)
                Text(subtitle)
                    .font(ArboreFont.scaled(size: 13))
                    .foregroundColor(colorScheme == .dark ? .white.opacity(0.7) : .black.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}

private struct LifecycleHeaderPill: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(ArboreFont.scaled(size: 13, weight: .semibold))
            Text(text)
                .font(ArboreFont.scaled(size: 13, weight: .medium))
        }
        .foregroundColor(ArboreDesign.Colors.textPrimary)
        .padding(.vertical, 5)
        .padding(.horizontal, 10)
        .background(ArboreDesign.Colors.softSurface)
        .clipShape(Capsule())
    }
}
