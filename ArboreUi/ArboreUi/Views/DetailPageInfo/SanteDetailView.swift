import SwiftUI
import Vision
import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

// MARK: - VUE SANTÉ PRINCIPALE

struct SanteDetailView: View {
    @EnvironmentObject var themeManager: ThemeManager
    @Environment(\.colorScheme) private var colorScheme
    let health: HealthInfo?
    var plantName: String?
    @State private var showScanner = false

    var body: some View {
        ZStack {
            ArboreDesign.Colors.background.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
                    headerHero

                    if let health = health {
                        if hasProblemInfo(health: health) { problemsSection(health: health) }
                        if hasPestInfo(health: health) { pestsSection(health: health) }
                        if hasPreventionInfo(health: health) { preventionSection(health: health) }
                        outilsUtilesSection
                        scanSanteCTA
                    } else {
                        HealthSectionCard(
                            icon: ArboreIcons.trousseSoin, iconColor: ArboreDesign.Colors.danger,
                            title: NSLocalizedString("HEALTHDETAIL_INFO_UNAVAILABLE_TITLE", comment: "")
                        ) {
                            Text(NSLocalizedString("HEALTHDETAIL_INFO_UNAVAILABLE_BODY", comment: ""))
                                .font(ArboreFont.scaled(size: 14)).foregroundColor(secondaryTextColor)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        outilsUtilesSection
                        scanSanteCTA
                    }
                }
                .padding(.top, 16).padding(.horizontal, 16).padding(.bottom, 56)
            }
        }
        .fullScreenCover(isPresented: $showScanner) {
            PlantHealthScannerView(plantName: plantName)
        }
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle(NSLocalizedString("HEALTHDETAIL_NAV_TITLE", comment: ""))
        // Friction F11, corrigee sur la fiche plante en #878 mais pas ici :
        // sans fond, la barre d'onglets reste transparente et la carte
        // « Parasites et traitements » se lit a travers. Meme correctif, pour
        // la meme raison : un fond opaque cache ce qui passe dessous.
        .toolbarBackground(ArboreDesign.Colors.background, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
    }

    // --- Helpers ---
    private var primaryTextColor: Color { colorScheme == .dark ? .white : .black }
    private var secondaryTextColor: Color { colorScheme == .dark ? .white.opacity(0.7) : .black.opacity(0.7) }
    private var headerSubtitle: String {
        if let first = health?.commonProblems?.first, !first.isEmpty { return first }
        if let first = health?.pests?.first, !first.isEmpty { return first }
        return NSLocalizedString("HEALTHDETAIL_HEADER_DEFAULT_SUBTITLE", comment: "")
    }

    // HEADER
    private var headerHero: some View {
        // Gabarit « Pages du guide » : en-tête en `AppCard`, comme les
        // sections. Le dégradé rouge sang (#7F1D1D → #450A0A) était le seul
        // de l'app et ne suivait aucun jeton ; il disparaît. La page reste
        // identifiée par la couleur de sa ligne dans le guide — `danger` — et
        // par son icône, pas par un aplat qui lui était propre.
        AppCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 14) {
                    ArboreIcon(ArboreIcons.trousseSoin, size: 64)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(NSLocalizedString("HEALTHDETAIL_HEADER_TITLE", comment: "")).font(ArboreDesign.Typography.pageTitle).foregroundColor(ArboreDesign.Colors.textPrimary)
                        // Friction n°37 : `lineLimit(1)` coupait le nom du
                        // probleme principal, seule information utile de ce
                        // sous-titre. Deux lignes au plus, sans rognage.
                        Text(headerSubtitle).font(ArboreDesign.Typography.bodySmall).foregroundColor(ArboreDesign.Colors.textSecondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                }
                if let health = health, hasProblemInfo(health: health) || hasPestInfo(health: health) {
                    Divider().background(ArboreDesign.Colors.border)
                    // Friction n°37 : « 4 probleme(s) frequent(s) » ne tient
                    // pas a cote de « 4 parasite(s) ». Le texte repliait DANS
                    // sa pastille, qui devenait deux fois plus haute que sa
                    // voisine : deux gelules de tailles differentes, dont une
                    // au texte casse en plein milieu.
                    //
                    // `ViewThatFits` garde la rangee tant qu'elle tient — ce
                    // qui reste le cas en anglais, en espagnol et a texte
                    // court — et passe en colonne des qu'elle deborde, plutot
                    // que de replier a l'interieur des pastilles.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) { headerPills(health: health) }
                        VStack(alignment: .leading, spacing: 8) { headerPills(health: health) }
                    }
                } else {
                    Text(NSLocalizedString("HEALTHDETAIL_HEADER_FALLBACK_TEXT", comment: "")).font(ArboreFont.scaled(size: 13)).foregroundColor(.white.opacity(0.85))
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// Les deux pastilles de comptage, posees une fois pour les deux
    /// dispositions que `ViewThatFits` compare.
    @ViewBuilder
    private func headerPills(health: HealthInfo) -> some View {
        if let count = health.commonProblems?.count, count > 0 {
            let txt = String(format: NSLocalizedString("HEALTHDETAIL_HEADER_PROBLEMS_COUNT_FORMAT", comment: ""), count)
            HealthHeaderPill(icon: ArboreIcons.fleurFanee, text: txt)
        }
        if let count = health.pests?.count, count > 0 {
            let txt = String(format: NSLocalizedString("HEALTHDETAIL_HEADER_PESTS_COUNT_FORMAT", comment: ""), count)
            HealthHeaderPill(icon: ArboreIcons.coccinelle, text: txt)
        }
    }

    // SECTIONS
    private func hasProblemInfo(health: HealthInfo) -> Bool { (health.commonProblems?.count ?? 0) > 0 || (health.symptomsAndCauses?.count ?? 0) > 0 }
    private func problemsSection(health: HealthInfo) -> some View {
        HealthSectionCard(icon: ArboreIcons.fleurFanee, iconColor: ArboreDesign.Colors.danger, title: NSLocalizedString("HEALTHDETAIL_SECTION_PROBLEMS_TITLE", comment: "")) {
            VStack(alignment: .leading, spacing: 12) {
                if let problems = health.commonProblems {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(NSLocalizedString("HEALTHDETAIL_SECTION_PROBLEMS_COMMON_TITLE", comment: "")).font(ArboreFont.scaled(size: 15, weight: .semibold)).foregroundColor(primaryTextColor)
                        ForEach(problems, id: \.self) { HealthBulletRow(text: $0) }
                    }
                }
                if let symptoms = health.symptomsAndCauses {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(NSLocalizedString("HEALTHDETAIL_SECTION_PROBLEMS_SYMPTOMS_TITLE", comment: "")).font(ArboreFont.scaled(size: 15, weight: .semibold)).foregroundColor(primaryTextColor)
                        ForEach(symptoms, id: \.self) { HealthBulletRow(text: $0) }
                    }.padding(.top, 6)
                }
            }
        }
    }

    private func hasPestInfo(health: HealthInfo) -> Bool { (health.pests?.count ?? 0) > 0 || (health.treatments?.count ?? 0) > 0 }
    private func pestsSection(health: HealthInfo) -> some View {
        HealthSectionCard(icon: ArboreIcons.coccinelle, iconColor: ArboreDesign.Colors.success, title: NSLocalizedString("HEALTHDETAIL_SECTION_PESTS_TITLE", comment: "")) {
            VStack(alignment: .leading, spacing: 12) {
                if let pests = health.pests {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(NSLocalizedString("HEALTHDETAIL_SECTION_PESTS_COMMON_TITLE", comment: "")).font(ArboreFont.scaled(size: 15, weight: .semibold)).foregroundColor(primaryTextColor)
                        WrapTagCloud(items: pests)
                    }
                }
                if let treatments = health.treatments {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(NSLocalizedString("HEALTHDETAIL_SECTION_PESTS_TREATMENTS_TITLE", comment: "")).font(ArboreFont.scaled(size: 15, weight: .semibold)).foregroundColor(primaryTextColor)
                        ForEach(treatments, id: \.self) { HealthBulletRow(text: $0) }
                    }.padding(.top, 8)
                }
            }
        }
    }

    private func hasPreventionInfo(health: HealthInfo) -> Bool { (health.prevention?.count ?? 0) > 0 }
    private func preventionSection(health: HealthInfo) -> some View {
        HealthSectionCard(icon: ArboreIcons.bouclierCheck, iconColor: ArboreDesign.Colors.success, title: NSLocalizedString("HEALTHDETAIL_SECTION_PREVENTION_TITLE", comment: "")) {
            if let prevention = health.prevention { ForEach(prevention, id: \.self) { HealthBulletRow(text: $0) } }
        }
    }

    private var outilsUtilesSection: some View {
        HealthSectionCard(icon: ArboreIcons.pulverisateur, iconColor: ArboreDesign.Colors.accentGold, title: NSLocalizedString("HEALTHDETAIL_TOOLS_TITLE", comment: "")) {
            VStack(alignment: .leading, spacing: 12) {
                HealthToolRow(systemIcon: "magnifyingglass", title: NSLocalizedString("HEALTHDETAIL_TOOLS_MAGNIFIER_TITLE", comment: ""), subtitle: NSLocalizedString("HEALTHDETAIL_TOOLS_MAGNIFIER_SUBTITLE", comment: ""))
                HealthToolRow(systemIcon: "camera.viewfinder", title: NSLocalizedString("HEALTHDETAIL_TOOLS_PHOTOS_TITLE", comment: ""), subtitle: NSLocalizedString("HEALTHDETAIL_TOOLS_PHOTOS_SUBTITLE", comment: ""))
            }
        }
    }

    /// Bouton primaire du design system, à la place du dégradé vert d'origine
    /// — qui ne suivait aucun jeton et portait un texte noir sur fond clair,
    /// seul de son espèce dans l'app.
    private var scanSanteCTA: some View {
        Button(action: { showScanner = true }) {
            HStack(spacing: 10) {
                Image(systemName: "camera.viewfinder")
                Text(NSLocalizedString("HEALTHDETAIL_CTA_SCAN_TITLE", comment: ""))
            }
        }
        .buttonStyle(.arborePrimary)
        .padding(.horizontal, ArboreDesign.Spacing.screenHorizontal)
    }
}

// MARK: - Subviews
private struct HealthSectionCard<Content: View>: View {
    let icon: String; let iconColor: Color; let title: String; let content: Content
    init(icon: String, iconColor: Color, title: String, @ViewBuilder content: () -> Content) { self.icon = icon; self.iconColor = iconColor; self.title = title; self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ArboreIcon(icon, size: 40)
                Text(title).font(ArboreDesign.Typography.sectionTitle).foregroundColor(ArboreDesign.Colors.textPrimary); Spacer()
            }
            content
        }
        .padding(ArboreDesign.Spacing.cardPadding)
        .background(ArboreDesign.Colors.card)
        .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous)
                .stroke(ArboreDesign.Colors.border, lineWidth: 1)
        )
        .shadow(color: ArboreDesign.Colors.shadow, radius: 10, x: 0, y: 4)
    }
}
private struct HealthBulletRow: View {
    @Environment(\.colorScheme) private var cs; let text: String
    var body: some View { HStack(alignment: .top, spacing: 8) { Image(systemName: "circle.fill").font(ArboreFont.scaled(size: 6)).foregroundColor(ArboreDesign.Colors.dangerText).padding(.top, 5); Text(text).font(ArboreFont.scaled(size: 13)).foregroundColor(ArboreDesign.Colors.textSecondary).fixedSize(horizontal: false, vertical: true); Spacer(minLength: 0) } }
}
private struct HealthToolRow: View {
    @Environment(\.colorScheme) private var cs; let systemIcon: String; let title: String; let subtitle: String
    var body: some View { HStack(alignment: .top, spacing: 12) { Image(systemName: systemIcon).font(ArboreFont.scaled(size: 18)).foregroundColor(ArboreDesign.Colors.accentGold).frame(width: 24); VStack(alignment: .leading, spacing: 3) { Text(title).font(ArboreFont.scaled(size: 15, weight: .semibold)).foregroundColor(ArboreDesign.Colors.textPrimary); Text(subtitle).font(ArboreFont.scaled(size: 13)).foregroundColor(ArboreDesign.Colors.textSecondary).fixedSize(horizontal: false, vertical: true) }; Spacer(minLength: 0) } }
}
private struct HealthHeaderPill: View { let icon: String; let text: String; var body: some View { HStack(spacing: 6) { ArboreIcon(icon, size: 18); Text(text).font(ArboreFont.scaled(size: 13, weight: .medium)) }.foregroundColor(ArboreDesign.Colors.textSecondary).padding(.vertical, 5).padding(.horizontal, 10).background(ArboreDesign.Colors.softSurface).clipShape(Capsule()) } }
private struct WrapTagCloud: View {
    @Environment(\.colorScheme) private var cs; let items: [String]
    var body: some View { LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 8) { ForEach(items, id: \.self) { item in Text(item).font(ArboreFont.scaled(size: 12, weight: .medium)).foregroundColor(ArboreDesign.Colors.textSecondary).padding(.vertical, 5).padding(.horizontal, 10).background(Capsule().fill(ArboreDesign.Colors.softSurface)) } } }
}
