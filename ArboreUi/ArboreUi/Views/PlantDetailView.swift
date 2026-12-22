import SwiftUI

struct PlantDetailView: View {
    let plantID: String
    let previewPlant: Plant?

    @State private var plant: Plant?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var showFullDescription = false
    @State private var showGallery = false
    @State private var galleryStartIndex = 0
    @State private var scrollOffset: CGFloat = 0
    @AppStorage("selectedLanguage") private var selectedLanguage = "system"
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @EnvironmentObject var themeManager: ThemeManager

    init(plantID: String, previewPlant: Plant? = nil) {
        self.plantID = plantID
        self.previewPlant = previewPlant
    }

    // MARK: - Langue effective (UI + traductions)
    private var effectiveLanguageCode: String {
        AppLanguage.code(selected: selectedLanguage, preferred: Bundle.main.preferredLocalizations.first)
    }

    private func translation(for plant: Plant) -> PlantTranslation? {
        let lang = effectiveLanguageCode

        if let t = plant.translations[lang] {
            return t
        } else if let en = plant.translations["en"] {
            return en
        } else {
            return plant.translations.values.first
        }
    }

    private var displayPlant: Plant? {
        plant ?? previewPlant
    }

    private var displayedPlantType: String? {
        guard let plant = displayPlant else { return nil }

        let rawType = PlantDisplayText.resolve(
            key: "plantType",
            display: plant.display,
            long: translation(for: plant)?.plantType ?? plant.type
        ) ?? ""

        let cleanType = rawType.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanType.isEmpty else { return nil }

        let lowered = cleanType.lowercased()
        if lowered.contains("unknown") || lowered.contains("inconnu") {
            return nil
        }
        // Seule l'initiale est relevée. `.capitalized` mettait une majuscule à
        // chaque mot et abaissait le reste : le type est une phrase du
        // catalogue, pas un titre.
        return cleanType.prefix(1).uppercased() + cleanType.dropFirst()
    }

    var body: some View {
        ZStack(alignment: .top) {
            ArboreDesign.Colors.background.ignoresSafeArea()

            if let errorMessage = errorMessage, displayPlant == nil {
                Text(errorMessage)
                    .font(ArboreDesign.Typography.body)
                    .foregroundColor(ArboreDesign.Colors.danger)
                    .multilineTextAlignment(.center)
                    .padding()
            } else {
                plantContent(displayPlant, isShowingSkeleton: plant == nil)
            }

            topBar
        }
        .navigationBarBackButtonHidden(true)
        .swipeBackEnabled()
        .onAppear(perform: fetchPlantDetails)
        // Les courts sont servis dans une seule langue : un changement de langue
        // impose de recharger la fiche.
        .onChange(of: selectedLanguage) { _, _ in fetchPlantDetails() }
        .fullScreenCover(isPresented: $showGallery) {
            galleryOverlay
        }
        .toolbar(showGallery ? .hidden : .visible, for: .tabBar)
        // Friction F11 : sans fond, la barre d'onglets restait transparente et
        // les dernières cartes du Care guide se lisaient à travers ; en séance,
        // on tapait dans « Jardin » ou « Catalogue » en croyant ouvrir une carte.
        // Un fond opaque cache ce qui passe dessous, et la marge en bas du
        // contenu laisse la dernière carte s'arrêter au-dessus de la barre.
        .toolbarBackground(ArboreDesign.Colors.background, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
    }

    // MARK: - TOP BAR

    private var topBar: some View {
        HStack {
            Button(action: { dismiss() }) {
                Image(systemName: "chevron.left")
                    .foregroundColor(ArboreDesign.Colors.primaryGreen)
                    .font(.headline)
                    // Cible de 44 × 44 pt (UI Kit §9) ; le chevron reste à la
                    // même place, la marge de la barre passe de 18 à 10 pt.
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.t("COMMON_BACK"))

            Spacer()

            VStack(spacing: 2) {
                if let name = displayPlant?.displayName, !name.isEmpty {
                    Text(name)
                        .font(ArboreFont.scaled(size: 19, weight: .bold))
                        .foregroundColor(ArboreDesign.Colors.textPrimary)
                        .multilineTextAlignment(.center)
                        .lineLimitHorsAccessibilite(1)
                } else {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(ArboreDesign.Colors.textMuted.opacity(0.28))
                        .frame(width: 118, height: 17)
                }

                if let displayedPlantType {
                    Text(displayedPlantType)
                        .font(ArboreDesign.Typography.caption)
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineLimitHorsAccessibilite(1)
                } else {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(ArboreDesign.Colors.textMuted.opacity(0.18))
                        .frame(width: 82, height: 10)
                }
            }

            Spacer()

            // Même largeur que le bouton retour : le titre reste centré.
            Color.clear
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
        // La barre suit la hauteur du titre au lieu de 64 pt fixes : aux
        // tailles Accessibilité, le nom passe à la ligne au lieu d'être
        // coupé (« Lavande v… », accessibilité A14). Elle plafonne à la
        // première de ces tailles, comme une barre de navigation d'iOS.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .frame(minHeight: 64, alignment: .bottom)
        .background(alignment: .bottom) {
            ZStack {
                ArboreDesign.Colors.background

                Rectangle()
                    .fill(.ultraThinMaterial)
                    .opacity(scrollOffset < 58 ? 1 : 0)
                    .animation(.easeInOut(duration: 0.2), value: scrollOffset)
            }
            .ignoresSafeArea(edges: .top)
        }
    }

    // MARK: - CONTENT

    private func plantContent(_ displayPlant: Plant?, isShowingSkeleton: Bool) -> some View {
        let t = plant.flatMap { translation(for: $0) }

        return ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                Color.clear
                    .frame(height: 64)

                plantHeaderImage(for: displayPlant)

                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: 32, style: .continuous)
                        .fill(ArboreDesign.Colors.background)
                        .padding(.top, -32)

                    VStack(alignment: .leading, spacing: 24) {
                        if isShowingSkeleton {
                            descriptionSkeleton
                            essentialsSkeleton
                            guideSkeleton
                        } else if let plant = displayPlant {
                            descriptionSection(t: t, plant: plant)

                            essentialsSection(t: t, display: plant.display)

                            GeneralInfoGridView(
                                translation: t,
                                plantName: plant.displayName,
                                botanicalProfile: plant.botanicalProfile,
                                flags: plant.flags,
                                display: plant.display
                            )

                            gallerySection(for: plant)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 48)
                    .padding(.top, 5)
                }
            }
        }
        .coordinateSpace(name: "scroll")
    }

    // MARK: - HEADER IMAGE

    private func plantHeaderImage(for displayPlant: Plant?) -> some View {
        ZStack(alignment: .bottom) {
            GeometryReader { geo in
                let offset = geo.frame(in: .named("scroll")).minY

                ZStack {
                    if let imageURL = displayPlant?.currentThumbnailURL {
                        AsyncImage(url: imageURL) { image in
                            image
                                .resizable()
                                .scaledToFill()
                                .frame(
                                    width: UIScreen.main.bounds.width,
                                    height: offset > 0 ? 320 + offset : 320
                                )
                                .clipped()
                                .offset(y: offset > 0 ? -offset : 0)
                        } placeholder: {
                            heroSkeleton
                        }
                    } else {
                        heroSkeleton
                    }

                    Color.clear
                        .onChange(of: offset) { _, newValue in
                            scrollOffset = newValue
                        }
                }
            }
            .frame(height: 320)
        }
        .frame(height: 320)
    }

    private var heroSkeleton: some View {
        SkeletonBlock(cornerRadius: 0)
            .frame(height: 320)
    }

    // MARK: - DESCRIPTION

    private func descriptionSection(t: PlantTranslation?, plant: Plant) -> some View {
        let descriptionText = t?.description ?? plant.description

        return HStack {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image("description_icon")
                        .resizable()
                        .renderingMode(.template)
                        .foregroundColor(ArboreDesign.Colors.primaryGreen)
                        .frame(width: 25, height: 25)

                    Text(L10n.t("PLANTDETAIL_SECTION_DESCRIPTION"))
                        .font(ArboreDesign.Typography.sectionTitle)
                        .foregroundColor(ArboreDesign.Colors.textPrimary)

                    Spacer()
                }

                Text(descriptionText)
                    .font(ArboreDesign.Typography.body)
                    .foregroundColor(ArboreDesign.Colors.textSecondary)
                    .lineSpacing(3)
                    .lineLimit(showFullDescription ? nil : 3)
                    .fixedSize(horizontal: false, vertical: true)

                if shouldShowReadMore(for: descriptionText) {
                    Button(action: {
                        withAnimation { showFullDescription.toggle() }
                    }) {
                        Text(
                            showFullDescription
                            ? L10n.t("PLANTDETAIL_READ_LESS")
                            : L10n.t("PLANTDETAIL_READ_MORE")
                        )
                        .font(ArboreDesign.Typography.bodySmall.weight(.semibold))
                        .foregroundColor(ArboreDesign.Colors.primaryGreen)
                        // 44 pt de haut au moins (A32).
                        .zoneDeToucherMinimale()
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
            .background(ArboreDesign.Colors.card)
            .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous)
                    .stroke(ArboreDesign.Colors.border, lineWidth: 1)
            )
            .shadow(color: ArboreDesign.Colors.shadow, radius: 8, x: 0, y: 4)
        }
        .frame(maxWidth: 380)
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
    }

    private func shouldShowReadMore(for text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).count > 110
    }

    // MARK: - ESSENTIALS

    private func essentialsSection(t: PlantTranslation?, display: [String: String]?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "sparkle.magnifyingglass")
                    .foregroundColor(ArboreDesign.Colors.primaryGreen)
                    // Décorative : le texte voisin porte le sens. Sans ça, VoiceOver lit le nom du symbole (A25).
                    .accessibilityHidden(true)
                Text(L10n.t("PLANTDETAIL_ESSENTIALS_TITLE"))
                    .font(ArboreDesign.Typography.sectionTitle)
                    .foregroundColor(ArboreDesign.Colors.textPrimary)
            }
            .padding(.horizontal)

            // Une colonne aux tailles Accessibilité : à deux, « Entretien »
            // se coupait en « Entretie/n » (A33), comme les grilles de A14 et A15.
            LazyVGrid(
                columns: Array(
                    repeating: GridItem(.flexible(), spacing: 10),
                    count: dynamicTypeSize.isAccessibilitySize ? 1 : 2
                ),
                spacing: 10
            ) {
                EssentialPlantInfoCard(
                    icon: ArboreIcons.soleilBadge,
                    title: L10n.t("PLANTDETAIL_SUN_TITLE"),
                    value: PlantDisplayText.text(display: display, fields: [
                        ("sunLightType", t?.sun?.lightType), ("sunDurationPerDay", t?.sun?.durationPerDay)
                    ])
                )

                EssentialPlantInfoCard(
                    icon: ArboreIcons.gouttesDuo,
                    title: L10n.t("PLANTDETAIL_WATER_TITLE"),
                    value: PlantDisplayText.text(display: display, fields: [
                        ("waterFrequency", t?.water?.frequency), ("waterAmount", t?.water?.amount)
                    ])
                )

                EssentialPlantInfoCard(
                    icon: ArboreIcons.semisPousse,
                    title: L10n.t("PLANTDETAIL_CARE_TITLE"),
                    value: firstAvailable(t?.care?.difficulty)
                )

                EssentialPlantInfoCard(
                    icon: ArboreIcons.semisTroisAges,
                    title: L10n.t("PLANTDETAIL_GROWTH_TITLE"),
                    value: PlantDisplayText.text(display: display, fields: [
                        ("lifeCycleGrowth", t?.lifeCycle?.growth), ("soilRepotFrequency", t?.soilAndPot?.repotFrequency)
                    ])
                )
            }
            .padding(.horizontal)
        }
    }

    private func firstAvailable(_ values: String?...) -> String {
        for value in values {
            let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        return L10n.t("PLANTDETAIL_INFO_UNAVAILABLE")
    }

    // MARK: - SKELETONS

    private var descriptionSkeleton: some View {
        HStack {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    SkeletonBlock(width: 25, height: 25, cornerRadius: 8)
                    SkeletonBlock(width: 132, height: 20, cornerRadius: 8)
                    Spacer()
                }

                VStack(alignment: .leading, spacing: 8) {
                    SkeletonBlock(height: 14, cornerRadius: 7)
                    SkeletonBlock(height: 14, cornerRadius: 7)
                    SkeletonBlock(width: 210, height: 14, cornerRadius: 7)
                }
            }
            .padding(20)
            .background(ArboreDesign.Colors.card)
            .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous)
                    .stroke(ArboreDesign.Colors.border, lineWidth: 1)
            )
            .shadow(color: ArboreDesign.Colors.shadow, radius: 8, x: 0, y: 4)
        }
        .frame(maxWidth: 380)
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
    }

    private var essentialsSkeleton: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                SkeletonBlock(width: 18, height: 18, cornerRadius: 7)
                SkeletonBlock(width: 96, height: 20, cornerRadius: 8)
            }
            .padding(.horizontal)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 10),
                    GridItem(.flexible(), spacing: 10)
                ],
                spacing: 10
            ) {
                ForEach(0..<4, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: 7) {
                        SkeletonBlock(width: 30, height: 30, cornerRadius: 15)
                        SkeletonBlock(width: 70, height: 12, cornerRadius: 6)
                        SkeletonBlock(height: 14, cornerRadius: 7)
                        SkeletonBlock(width: 92, height: 14, cornerRadius: 7)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
                    .background(ArboreDesign.Colors.card)
                    .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous)
                            .stroke(ArboreDesign.Colors.border, lineWidth: 1)
                    )
                    .shadow(color: ArboreDesign.Colors.shadow, radius: 4, x: 0, y: 2)
                }
            }
            .padding(.horizontal)
        }
    }

    private var guideSkeleton: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                SkeletonBlock(width: 18, height: 18, cornerRadius: 7)
                SkeletonBlock(width: 146, height: 20, cornerRadius: 8)
            }
            .padding(.horizontal)

            VStack(spacing: 14) {
                ForEach(0..<6, id: \.self) { _ in
                    HStack(spacing: 12) {
                        SkeletonBlock(width: 38, height: 38, cornerRadius: 19)
                        VStack(alignment: .leading, spacing: 7) {
                            SkeletonBlock(width: 118, height: 16, cornerRadius: 8)
                            SkeletonBlock(width: 190, height: 12, cornerRadius: 6)
                        }
                        Spacer()
                        SkeletonBlock(width: 8, height: 14, cornerRadius: 4)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(ArboreDesign.Colors.card)
                    .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous)
                            .stroke(ArboreDesign.Colors.border, lineWidth: 1)
                    )
                    .shadow(color: ArboreDesign.Colors.shadow, radius: 4, x: 0, y: 2)
                }
            }
            .padding(.horizontal)
        }
    }

    // MARK: - GALLERY

    private func gallerySection(for plant: Plant) -> some View {
        Group {
            if plant.displayImageURLs.count > 1 {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        Text(L10n.t("PLANTDETAIL_GALLERY_TITLE"))
                            .font(ArboreDesign.Typography.cardTitle)
                            .foregroundColor(ArboreDesign.Colors.textPrimary)

                        Spacer()

                        Button(action: {
                            galleryStartIndex = 0
                            showGallery = true
                        }) {
                            Text(L10n.t("PLANTDETAIL_GALLERY_SEE_ALL"))
                                .font(ArboreDesign.Typography.bodySmall.weight(.semibold))
                                .foregroundColor(ArboreDesign.Colors.primaryGreen)
                                .zoneDeToucherMinimale()
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 8)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(plant.displayImageURLs.indices, id: \.self) { index in
                                AsyncImage(url: plant.displayImageURLs[index]) { image in
                                    image
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 120, height: 120)
                                        .clipped()
                                        .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous))
                                } placeholder: {
                                    ArboreDesign.Colors.elevatedCard
                                        .frame(width: 120, height: 120)
                                        .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous))
                                        .overlay(
                                            ProgressView()
                                                .tint(ArboreDesign.Colors.primaryGreen)
                                        )
                                }
                                .onTapGesture {
                                    galleryStartIndex = index
                                    showGallery = true
                                }
                            }
                        }
                        .padding(.horizontal)
                    }
                }
                .padding()
                .background(ArboreDesign.Colors.card)
                .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous)
                        .stroke(ArboreDesign.Colors.border, lineWidth: 1)
                )
                .shadow(color: ArboreDesign.Colors.shadow, radius: 8, x: 0, y: 4)
            }
        }
        .padding(.bottom)
    }

    private var galleryOverlay: some View {
        Group {
            if showGallery, let plant = plant {
                PlantPhotoGallery(images: plant.displayImageURLs.map(\.absoluteString), isPresented: $showGallery)
            } else {
                Color.clear
            }
        }
    }

    // MARK: - NETWORKING

    private func fetchPlantDetails() {
        Task {
            do {
                let plant: Plant = try await NetworkManager.shared.request(
                    endpoint: AppLanguage.plantsEndpoint("/plants/\(plantID)"),
                    method: .GET
                )

                await MainActor.run {
                    self.plant = plant
                    self.errorMessage = nil
                    self.showFullDescription = false
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    let format = NSLocalizedString("PLANTDETAIL_ERROR_CONNECTION_FORMAT", comment: "")
                    self.errorMessage = String(format: format, error.localizedDescription)
                    self.isLoading = false
                }
            }
        }
    }
}

// MARK: - SKELETON

struct SkeletonBlock: View {
    var width: CGFloat?
    var height: CGFloat?
    var cornerRadius: CGFloat = ArboreDesign.Radius.medium
    @State private var isPulsing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(ArboreDesign.Colors.softSurface)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(ArboreDesign.Colors.card.opacity(isPulsing ? 0.42 : 0.12))
            )
            .opacity(isPulsing ? 0.72 : 1)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil)
            .onAppear {
                // « Réduire les animations » : le bloc reste fixe (WCAG 2.3.3).
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.05).repeatForever(autoreverses: true)) {
                    isPulsing = true
                }
            }
    }
}

// MARK: - ESSENTIAL CARD

struct EssentialPlantInfoCard: View {
    let icon: String
    let title: String
    let value: String
    /// Hauteur plancher. 104 sur la fiche plante, où quatre tuiles forment une
    /// grille régulière ; 0 dans l'en-tête des pages du guide, où la tuile
    /// épouse son texte.
    var minHeight: CGFloat = 104

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            // DA icônes v2 : l'icône porte ses couleurs, la pastille teintée
            // disparaît. La tuile reste **plate** — ni ombre, ni relief — pour
            // ne pas se confondre avec les lignes du guide d'entretien, les
            // seules à mener quelque part (friction n°12, #880).
            ArboreIcon(icon, size: 30)

            Text(title)
                .font(ArboreDesign.Typography.caption.weight(.semibold))
                .foregroundColor(ArboreDesign.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)

            // Friction n°37 : la valeur était coupée à deux lignes puis
            // rétrécie à 80 %. « Tous les 2–3 jours en période de
            // croissance/floraison, puis réduire » s'arrêtait sur « croissance/
            // », et la consigne d'arrosage se perdait dans les points de
            // suspension — sur la tuile dont c'est l'unique raison d'être.
            //
            // La carte grandit donc avec son texte. Le `LazyVGrid` à deux
            // colonnes égalise déjà la hauteur des deux tuiles d'une même
            // rangée, et le `minHeight: 104` garde leur taille actuelle quand
            // la valeur est courte : rien ne bouge là où rien ne débordait.
            Text(value)
                .font(ArboreDesign.Typography.bodySmall.weight(.semibold))
                .foregroundColor(ArboreDesign.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        // `maxHeight: .infinity` : le `LazyVGrid` donne a chaque cellule la
        // hauteur de la plus haute de sa rangee. Sans ca, la tuile courte
        // garde ses 104 pt et flotte au centre de sa cellule — les deux cartes
        // d'une meme rangee se retrouvent decalees l'une par rapport a
        // l'autre. Elle remplit donc sa cellule, et les deux fonds s'alignent.
        .frame(maxWidth: .infinity, minHeight: minHeight, maxHeight: .infinity, alignment: .topLeading)
        .background(ArboreDesign.Colors.card)
        .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous)
                .stroke(ArboreDesign.Colors.border, lineWidth: 1)
        )
        // Friction n°12 : sans ombre portée. Ces quatre tuiles n'affichent
        // qu'une information, elles ne mènent nulle part — mais le relief les
        // faisait prendre pour des boutons, et les testeurs les touchaient.
        // Le fond et le filet suffisent à les regrouper.
    }
}

// MARK: - GENERAL INFO GRID (Soleil / Eau / Terre / Santé / Cycle / Entretien)

struct GeneralInfoGridView: View {
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject var themeManager: ThemeManager
    let translation: PlantTranslation?
    let plantName: String
    /// Les faits de sûreté vivent hors de la traduction : un verdict de
    /// toxicité ne dépend pas de la langue.
    var botanicalProfile: PlantBotanicalProfile?
    var flags: PlantFlags?
    /// Textes courts de la langue demandée, passés aux pages du guide.
    var display: [String: String]?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: "doc.text.below.ecg.fill")
                    .foregroundColor(ArboreDesign.Colors.primaryGreen)
                    .accessibilityHidden(true)
                    Text(L10n.t("PLANTDETAIL_CARE_GUIDE_TITLE"))
                    .font(ArboreDesign.Typography.sectionTitle)
                    .foregroundColor(ArboreDesign.Colors.textPrimary)
            }
            .padding(.horizontal)

            VStack(spacing: 14) {
                GeneralInfoCard(
                    icon: "sun.max.fill",
                    title: L10n.t("PLANTDETAIL_SUN_TITLE"),
                    description: L10n.t("PLANTDETAIL_SUN_SUBTITLE"),
                    color: ArboreDesign.Colors.accentGold,
                    destination: SoleilDetailView(sun: translation?.sun, display: display),
                    daIcon: ArboreIcons.soleilFenetre
                )
                GeneralInfoCard(
                    icon: "drop.fill",
                    title: L10n.t("PLANTDETAIL_WATER_TITLE"),
                    description: L10n.t("PLANTDETAIL_WATER_SUBTITLE"),
                    color: ArboreDesign.Colors.primaryGreen,
                    destination: EauDetailView(water: translation?.water, plantName: plantName, display: display,
                                               wateringIntervalDays: botanicalProfile?.wateringIntervalDays),
                    daIcon: ArboreIcons.gouttesDuo
                )
                GeneralInfoCard(
                    icon: "leaf.fill",
                    title: L10n.t("PLANTDETAIL_SOIL_TITLE"),
                    description: L10n.t("PLANTDETAIL_SOIL_SUBTITLE"),
                    color: ArboreDesign.Colors.primaryGreen,
                    destination: TerreDetailView(soil: translation?.soilAndPot, plantName: plantName, display: display),
                    daIcon: ArboreIcons.potMonstera
                )
                GeneralInfoCard(
                    icon: "cross.case.fill",
                    title: L10n.t("PLANTDETAIL_HEALTH_TITLE"),
                    description: L10n.t("PLANTDETAIL_HEALTH_SUBTITLE"),
                    color: ArboreDesign.Colors.danger,
                    destination: SanteDetailView(health: translation?.health, plantName: plantName, display: display),
                    daIcon: ArboreIcons.trousseSoin
                )
                // La sûreté du foyer est une carte À PART de la santé de la
                // plante : l'une parle de la plante, l'autre de qui vit avec.
                // Les confondre effacerait la distinction que tout le travail
                // de documentation a servi à établir — une ciboulette est
                // comestible et détruit les globules rouges d'un chat.
                GeneralInfoCard(
                    icon: "exclamationmark.shield.fill",
                    title: L10n.t("PLANTDETAIL_TOXICITY_TITLE"),
                    description: L10n.t("PLANTDETAIL_TOXICITY_SUBTITLE"),
                    color: ArboreDesign.Colors.danger,
                    destination: ToxiciteDetailView(
                        profile: botanicalProfile,
                        flags: flags,
                        plantName: plantName
                    ),
                    daIcon: ArboreIcons.patteBouclier
                )
                GeneralInfoCard(
                    icon: "calendar",
                    title: L10n.t("PLANTDETAIL_LIFECYCLE_TITLE"),
                    description: L10n.t("PLANTDETAIL_LIFECYCLE_SUBTITLE"),
                    color: ArboreDesign.Colors.accentGold,
                    destination: CycleDeVieView(lifecycle: translation?.lifeCycle, display: display),
                    daIcon: ArboreIcons.calendrierSaisons
                )
                GeneralInfoCard(
                    icon: "brain.head.profile",
                    title: L10n.t("PLANTDETAIL_CARE_TITLE"),
                    description: L10n.t("PLANTDETAIL_CARE_SUBTITLE"),
                    color: ArboreDesign.Colors.primaryGreen,
                    destination: EntretienView(care: translation?.care),
                    daIcon: ArboreIcons.cerveauFeuille
                )
            }
            .padding(.horizontal)
        }
    }
}

struct GeneralInfoCard<Destination: View>: View {
    let icon: String
    let title: String
    let description: String
    let color: Color
    let destination: Destination
    /// Icône de la direction artistique v2. Quand elle est fournie, elle
    /// remplace le symbole SF et sa pastille teintée.
    ///
    /// La ligne reste **une ligne cliquable** : elle garde son ombre et son
    /// chevron. C'est cette forme — et non le pictogramme — qui la distingue
    /// des tuiles Essentiels, restées plates et sans chevron depuis #880
    /// (friction n°12).
    var daIcon: String? = nil
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject var themeManager: ThemeManager

    var body: some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 12) {
                if let daIcon {
                    ArboreIcon(daIcon, size: 38)
                } else {
                    ZStack {
                        Circle()
                            .fill(color.opacity(colorScheme == .dark ? 0.18 : 0.12))
                            .frame(width: 38, height: 38)
                        Image(systemName: icon)
                            .foregroundColor(color)
                            .font(ArboreFont.scaled(size: 18, weight: .medium))
                    }
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(ArboreDesign.Typography.cardTitle)
                        .foregroundColor(ArboreDesign.Colors.textPrimary)
                    Text(description)
                        .font(ArboreDesign.Typography.bodySmall)
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                }

                Spacer()
                Image(systemName: ArboreDesign.Icons.chevron)
                    .foregroundColor(ArboreDesign.Colors.textMuted)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(ArboreDesign.Colors.card)
            .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous)
                    .stroke(ArboreDesign.Colors.border, lineWidth: 1)
            )
            .shadow(color: ArboreDesign.Colors.shadow, radius: 4, x: 0, y: 2)
        }
        .buttonStyle(.plain)
    }
}
