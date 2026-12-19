import SwiftUI

struct EauDetailView: View {
    @EnvironmentObject var themeManager: ThemeManager
    @Environment(\.colorScheme) private var colorScheme

    /// Infos "Eau" de la plante courante
    let water: WaterInfo?
    let plantName: String
    /// Textes courts de la langue demandée ; nil = texte long seul.
    var display: [String: String]? = nil
    /// Intervalle d'arrosage structuré de la fiche, pour pré-remplir le rappel.
    var wateringIntervalDays: PlantRangeFact? = nil
    
    @State private var showingRoutineCreation = false

    var body: some View {
        ZStack {
            ArboreDesign.Colors.background
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {

                    headerHero

                    if let water = water {
                        arrosageSection(water: water)

                        if hasHumidityInfo(water: water) {
                            humiditySection(water: water)
                        }

                        if hasSignsInfo(water: water) {
                            signsSection(water: water)
                        }

                        outilsUtilesSection
                        testerEauCTA
                    } else {
                        // Aucune donnée → message neutre + outils génériques
                        WaterSectionCard(
                            icon: ArboreIcons.gouttesDuo,
                            iconColor: ArboreDesign.Colors.primaryGreen,
                            title: NSLocalizedString("WATERDETAIL_INFO_UNAVAILABLE_TITLE", comment: "")
                        ) {
                            Text(NSLocalizedString("WATERDETAIL_INFO_UNAVAILABLE_BODY", comment: ""))
                                .font(ArboreFont.scaled(size: 14))
                                .foregroundColor(secondaryTextColor)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        outilsUtilesSection
                        testerEauCTA
                    }
                }
                .padding(.top, 16)
                .padding(.horizontal, 16)
                .padding(.bottom, 56)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle(NSLocalizedString("WATERDETAIL_NAV_TITLE", comment: ""))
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

    private var cardBackgroundColor: Color {
        colorScheme == .dark
        ? Color(red: 0.11, green: 0.11, blue: 0.12)
        : Color(red: 0.95, green: 0.95, blue: 0.96)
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
                    ArboreIcon(ArboreIcons.gouttesDuo, size: 64)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(NSLocalizedString("WATERDETAIL_HEADER_TITLE", comment: ""))
                            .font(ArboreFont.scaled(size: 24, weight: .bold))
                            .foregroundColor(ArboreDesign.Colors.textPrimary)

                        let subtitle = PlantDisplayText.resolve(key: "waterFrequency", display: display, long: water?.frequency) ?? NSLocalizedString("WATERDETAIL_HEADER_DEFAULT_SUBTITLE", comment: "")
                        Text(subtitle)
                            .font(ArboreFont.scaled(size: 14, weight: .medium))
                            .foregroundColor(ArboreDesign.Colors.textSecondary)
                            // Deux lignes au plus, comme sur le kit : une
                            // seule coupait la valeur en plein milieu.
                            .lineLimitHorsAccessibilite(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer()
                }

                if let water = water {
                    Divider()
                        .background(ArboreDesign.Colors.border)

                    GuideHeaderTiles(tiles: headerTiles(water: water))
                } else {
                    Text(NSLocalizedString("WATERDETAIL_HEADER_FALLBACK_TEXT", comment: ""))
                        .font(ArboreFont.scaled(size: 13))
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(18)
        }
        .frame(maxWidth: .infinity)
    }

    private func headerTiles(water: WaterInfo) -> [GuideHeaderTile] {
        var tiles: [GuideHeaderTile] = []
        if let method = PlantDisplayText.resolve(key: "waterMethod", display: display, long: water.method) {
            tiles.append(GuideHeaderTile(
                icon: ArboreIcons.rosee,
                title: NSLocalizedString("WATERDETAIL_FIELD_METHOD", comment: ""),
                value: method
            ))
        }
        if let amount = PlantDisplayText.resolve(key: "waterAmount", display: display, long: water.amount) {
            tiles.append(GuideHeaderTile(
                icon: ArboreIcons.fleurFanee,
                title: NSLocalizedString("WATERDETAIL_FIELD_AMOUNT", comment: ""),
                value: amount
            ))
        }
        return tiles
    }

    // MARK: - Section 1 : Arrosage

    private func arrosageSection(water: WaterInfo) -> some View {
        WaterSectionCard(
            icon: ArboreIcons.arrosoir,
            iconColor: ArboreDesign.Colors.primaryGreen,
            title: NSLocalizedString("WATERDETAIL_WATERING_SECTION_TITLE", comment: "")
        ) {
            VStack(alignment: .leading, spacing: 12) {

                if let freq = water.frequency, !freq.isEmpty {
                    WaterFieldRow(
                        label: NSLocalizedString("WATERDETAIL_FIELD_FREQUENCY", comment: ""),
                        value: freq
                    )
                }

                if let amount = water.amount, !amount.isEmpty {
                    WaterFieldRow(
                        label: NSLocalizedString("WATERDETAIL_FIELD_AMOUNT", comment: ""),
                        value: amount
                    )
                }

                if let method = water.method, !method.isEmpty {
                    WaterFieldRow(
                        label: NSLocalizedString("WATERDETAIL_FIELD_METHOD", comment: ""),
                        value: method
                    )
                }

                if let type = water.recommendedWater, !type.isEmpty {
                    WaterFieldRow(
                        label: NSLocalizedString("WATERDETAIL_FIELD_WATERTYPE", comment: ""),
                        value: type
                    )
                }

                // Pas de paragraphe recomposé sous les lignes : les champs du
                // catalogue sont des phrases entières, pas des fragments. Les
                // couler dans un gabarit (« Verse de l’eau jusqu’à %@. ») donnait
                // des phrases recollées, en minuscules, qui répétaient la ligne
                // du dessus.
            }
        }
    }

    // MARK: - Section 2 : Humidité & environnement

    // L'eau recommandée a sa ligne dans la section Arrosage : elle n'est plus
    // redite ici ni dans l'en-tête.
    private func hasHumidityInfo(water: WaterInfo) -> Bool {
        if let h = water.humidity, !h.isEmpty { return true }
        return false
    }

    private func humiditySection(water: WaterInfo) -> some View {
        WaterSectionCard(
            icon: ArboreIcons.gouttesVagues,
            iconColor: ArboreDesign.Colors.primaryGreen,
            title: NSLocalizedString("WATERDETAIL_HUMIDITY_SECTION_TITLE", comment: "")
        ) {
            VStack(alignment: .leading, spacing: 10) {
                if let humidity = water.humidity, !humidity.isEmpty {
                    WaterFieldRow(
                        label: NSLocalizedString("WATERDETAIL_FIELD_IDEAL_HUMIDITY", comment: ""),
                        value: humidity
                    )
                }
            }
        }
    }

    // MARK: - Section 3 : Signes à surveiller

    private func hasSignsInfo(water: WaterInfo) -> Bool {
        if let lack = water.signsLack, !lack.isEmpty { return true }
        if let excess = water.signsExcess, !excess.isEmpty { return true }
        return false
    }

    private func signsSection(water: WaterInfo) -> some View {
        WaterSectionCard(
            icon: ArboreIcons.fleurFanee,
            iconColor: ArboreDesign.Colors.danger,
            title: NSLocalizedString("WATERDETAIL_SIGNS_SECTION_TITLE", comment: "")
        ) {
            VStack(alignment: .leading, spacing: 12) {
                if let lack = water.signsLack, !lack.isEmpty {
                    WarningBlock(
                        title: NSLocalizedString("WATERDETAIL_SIGNS_LACK_TITLE", comment: ""),
                        icon: ArboreIcons.alerteOctogone,
                        iconColor: ArboreDesign.Colors.danger,
                        text: lack
                    )
                }

                if let excess = water.signsExcess, !excess.isEmpty {
                    WarningBlock(
                        title: NSLocalizedString("WATERDETAIL_SIGNS_EXCESS_TITLE", comment: ""),
                        icon: ArboreIcons.potDeborde,
                        iconColor: ArboreDesign.Colors.danger,
                        text: excess
                    )
                }
            }
        }
    }

    // MARK: - Outils utiles

    private var outilsUtilesSection: some View {
        WaterSectionCard(
            icon: ArboreIcons.pulverisateur,
            iconColor: ArboreDesign.Colors.accentGold,
            title: NSLocalizedString("WATERDETAIL_TOOLS_TITLE", comment: "")
        ) {
            VStack(alignment: .leading, spacing: 12) {
                WaterToolRow(
                    icon: ArboreIcons.arrosoir,
                    title: NSLocalizedString("WATERDETAIL_TOOLS_WATERINGCAN_TITLE", comment: ""),
                    subtitle: NSLocalizedString("WATERDETAIL_TOOLS_WATERINGCAN_SUBTITLE", comment: "")
                )
                WaterToolRow(
                    icon: ArboreIcons.thermometre,
                    title: NSLocalizedString("WATERDETAIL_TOOLS_MOISTUREMETER_TITLE", comment: ""),
                    subtitle: NSLocalizedString("WATERDETAIL_TOOLS_MOISTUREMETER_SUBTITLE", comment: "")
                )
            }
        }
    }

    // MARK: - CTA

    private var testerEauCTA: some View {
        Button(action: {
            showingRoutineCreation = true
        }) {
            HStack(spacing: 8) {
                Image(systemName: "drop.circle.fill")
                Text(NSLocalizedString("WATERDETAIL_CTA_CREATE_ROUTINE", comment: ""))
            }
        }
        .buttonStyle(.arborePrimary)
        .accessibilityIdentifier("water.createRoutine")
        .padding(.horizontal, 20)
        .sheet(isPresented: $showingRoutineCreation) {
            CreateWateringRoutineView(
                plantName: plantName,
                waterInfo: water,
                wateringIntervalDays: wateringIntervalDays
            )
            .environmentObject(themeManager)
        }
    }
}

// MARK: - Subviews spécifiques Eau

private struct WaterSectionCard<Content: View>: View {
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

private struct WaterFieldRow: View {
    @Environment(\.colorScheme) private var colorScheme
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(ArboreFont.scaled(size: 13, weight: .semibold))
                .foregroundColor(colorScheme == .dark ? .white : .black)

            Text(value)
                .font(ArboreFont.scaled(size: 14))
                .foregroundColor(colorScheme == .dark ? .white.opacity(0.8) : .black.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct WarningBlock: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    let icon: String
    let iconColor: Color
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            // `icon` est un nom du catalogue DA (`ArboreIcons`), pas un
            // symbole SF.
            ArboreIcon(icon, size: 32)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(ArboreFont.scaled(size: 14, weight: .semibold))
                    .foregroundColor(colorScheme == .dark ? .white : .black)
                Text(text)
                    .font(ArboreFont.scaled(size: 13))
                    .foregroundColor(colorScheme == .dark ? .white.opacity(0.7) : .black.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
    }
}

private struct WaterToolRow: View {
    @Environment(\.colorScheme) private var colorScheme
    /// Icône de la DA v2 (`ArboreIcons`), celle que le CSV donne à la ligne.
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ArboreIcon(icon, size: 30)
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
