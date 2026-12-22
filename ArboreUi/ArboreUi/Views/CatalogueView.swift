import SwiftUI

struct CatalogueView: View {
    // MARK: - Propriétés

    @State private var showArticleDetail = false
    @State private var selectedPlant: Plant?
    @EnvironmentObject var themeManager: ThemeManager
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    // Données et état
    @State private var searchText = ""
    @State private var plants: [Plant] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    /// Requête qui a rempli `plants` : elle porte la langue (`?lang=`).
    @State private var loadedEndpoint: String?
    
    // Filtres
    @State private var filters = PlantFilters()
    @State private var showFilters = false
    
    // Focus pour le clavier (optionnel mais recommandé pour l'UX)
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        NavigationStack {
            ZStack {
                // 1. Fond général
                ArboreDesign.Colors.background
                    .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // 2. En-tête personnalisé (Titre + Recherche)
                    headerView
                    
                    // 3. Contenu principal (Grille)
                    contentView
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .navigationBarHidden(true) // On cache la nav bar native pour utiliser la nôtre
            .sheet(isPresented: $showFilters) {
                FilterView(filters: $filters, plants: plants)
                    .environmentObject(themeManager)
            }
            .onAppear {
                loadPlantsIfNeeded()
            }
            #if DEBUG
            .modifier(MockGardenPileCatalogue())
            #endif
        }
    }
    
    // MARK: - Vue de l'En-tête (Design Épuré)
    var headerView: some View {
        VStack(alignment: .leading, spacing: 16) {
            
            // Titre de la page
            Text(L10n.t("CATALOG_TITLE"))
                .font(ArboreFont.scaled(size: 34, weight: .bold, design: .rounded))
                .foregroundColor(ArboreDesign.Colors.textPrimary)
                .padding(.horizontal, 20)
                .padding(.top, 10)
            
            // Barre de recherche stylisée
            HStack(spacing: 12) {
                // Loupe. Aux tailles Accessibilité, elle prenait le tiers de la
                // largeur ; « Rechercher une plante » suffit à dire le rôle.
                if !dynamicTypeSize.isAccessibilitySize {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                        .font(ArboreFont.scaled(size: 18, weight: .semibold))
                        .accessibilityHidden(true)
                }
                
                // Champ de texte
                // Police du corps et texte d'exemple en `placeholder` (A33).
                // Sur une ligne, le champ rétrécissait son texte pour le faire
                // tenir, et le texte d'exemple natif ne revient jamais à la
                // ligne (« Reche… » en AX5) : il est donc posé par-dessus, en
                // texte ordinaire qui passe sur plusieurs lignes.
                ZStack(alignment: .topLeading) {
                    if searchText.isEmpty {
                        Text(NSLocalizedString("CATALOG_SEARCH_PLACEHOLDER", comment: "Search placeholder"))
                            .foregroundColor(ArboreDesign.Colors.placeholder)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityHidden(true)
                            .allowsHitTesting(false)
                    }
                    TextField("", text: $searchText, axis: .vertical)
                        .lineLimit(1...4)
                        .accessibilityLabel(NSLocalizedString("CATALOG_SEARCH_PLACEHOLDER", comment: "Search placeholder"))
                }
                .font(ArboreFont.scaled(size: 17))
                // Sur plusieurs lignes, le texte ne touche pas le bord de la barre.
                .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? 10 : 0)
                .submitLabel(.search)
                .focused($isSearchFocused)
                // Retour ne doit pas écrire de saut de ligne dans une recherche :
                // il ferme le clavier, comme le faisait le champ d'une ligne.
                .onChange(of: searchText) { _, nouveau in
                    guard nouveau.contains("\n") else { return }
                    searchText = nouveau.replacingOccurrences(of: "\n", with: "")
                    isSearchFocused = false
                }
                .foregroundColor(ArboreDesign.Colors.textPrimary)
                
                // Bouton effacer (X)
                if !searchText.isEmpty {
                    Button(action: {
                        searchText = ""
                        isSearchFocused = false
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(ArboreDesign.Colors.textSecondary)
                    }
                }
                
                // Séparateur vertical
                Divider()
                    .frame(height: 20)
                
                // Bouton Filtre
                Button(action: { showFilters = true }) {
                    ZStack {
                        Image(systemName: "slider.horizontal.3")
                            .foregroundColor(ArboreDesign.Colors.primaryGreen)
                            .font(ArboreFont.scaled(size: 20))
                        
                        if filters.isActive {
                            Circle()
                                .fill(ArboreDesign.Colors.danger)
                                .frame(width: 8, height: 8)
                                .offset(x: 10, y: -10)
                        }
                    }
                    // 44 × 44 pt qui réagissent (A32). La barre perd ses
                    // marges verticales en échange : sa hauteur ne bouge pas.
                    .zoneDeToucherMinimale()
                }
                // VoiceOver lisait « Modifier », le nom du symbole.
                .accessibilityLabel(L10n.t("AR_CATALOG_FILTERS_TITLE"))
            }
            .padding(.vertical, 1)
            .padding(.horizontal, 16)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(ArboreDesign.Colors.card)
                    .shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 5) // Ombre très douce
            )
            .padding(.horizontal, 20)
            .padding(.bottom, 10)
            
            // Compteur de résultats (discret)
            if !isLoading && errorMessage == nil {
                Text(resultsCountText)
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundColor(ArboreDesign.Colors.textSecondary)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 8)
                    .transition(.opacity)
            }
        }
        .background(ArboreDesign.Colors.background) // Fond pour cacher le contenu qui scrolle dessous
        .padding(.bottom, 10)
    }
    
    // MARK: - Vue du Contenu
    var contentView: some View {
        ZStack {
            if isLoading {
                ProgressView(NSLocalizedString("CATALOG_LOADING", comment: "Loading plants"))
                    .scaleEffect(1.2)
                    .padding()
            } else if let errorMessage = errorMessage {
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.largeTitle)
                        .foregroundColor(ArboreDesign.Colors.danger)
                    Text(errorMessage)
                        .multilineTextAlignment(.center)
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                        .padding()
                    Button(L10n.t("COMMON_RETRY")) {
                        fetchPlants()
                    }
                    .padding(.top)
                }
            } else {
                ScrollView {
                    // Une seule colonne aux tailles Accessibilité : sur deux, le
                    // nom des plantes n'avait que quelques lettres de large
                    // (accessibilité A14).
                    LazyVGrid(columns: Array(
                        repeating: GridItem(.flexible(), spacing: 16),
                        count: dynamicTypeSize.isAccessibilitySize ? 1 : 2
                    ), spacing: 20) { // Espace vertical augmenté
                        
                        ForEach(filteredPlants) { plant in
                            NavigationLink(destination: PlantDetailView(plantID: plant.id, previewPlant: plant)) {
                                PlantCard(plant: plant)
                                // Optionnel : petite animation au clic
                                    .scaleEffect(selectedPlant?.id == plant.id ? 0.95 : 1.0)
                            }
                            .buttonStyle(PlainButtonStyle()) // Évite l'effet bleu par défaut
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                }
                // Même marge que le jardin : la dernière carte remonte au-dessus
                // de la barre d'onglets d'iOS 26. Les 40 pt d'avant la laissaient
                // dessous, surtout sur une colonne aux tailles Accessibilité.
                .contentMargins(.bottom, ArboreDesign.Spacing.tabBarClearance, for: .scrollContent)
                .scrollIndicators(.hidden) // Cache la barre de défilement pour un look plus propre
            }
        }
    }

    // MARK: - Logique (Inchangée)
    
    private var resultsCountText: String {
        let count = filteredPlants.count
        if count == 1 {
            return String(format: NSLocalizedString("CATALOG_RESULTS_SINGLE", comment: "One result"), count)
        } else {
            return String(format: NSLocalizedString("CATALOG_RESULTS_PLURAL", comment: "Multiple results"), count)
        }
    }

    var filteredPlants: [Plant] {
        var result = plants
        
        // Filtre par recherche texte
        if !searchText.isEmpty {
            // Sur le nom affiché comme sur celui du catalogue : la recherche ne
            // perd rien au nettoyage du nom.
            result = result.filter { PlantDisplayName.matches($0.name, query: searchText) }
        }
        
        // Filtre par critères (lumière, eau, difficulté).
        // Aucune langue n'est passée : le filtre lit `botanicalProfile`, qui
        // est le même pour tous les lecteurs (#792).
        if filters.isActive {
            result = result.filter { filters.matches($0) }
        }
        
        return result
    }

    /// Au retour d'une fiche, la liste est déjà là : on ne la recharge pas.
    /// La recharger remplaçait la grille par l'indicateur de chargement, et la
    /// grille recréée repartait en haut du catalogue (friction 30).
    private func loadPlantsIfNeeded() {
        let endpoint = AppLanguage.plantsEndpoint("/plants")
        guard CatalogueReload.shouldFetch(
            hasPlants: !plants.isEmpty,
            loadedEndpoint: loadedEndpoint,
            endpoint: endpoint
        ) else { return }
        fetchPlants()
    }

    func fetchPlants() {
        self.isLoading = true
        let endpoint = AppLanguage.plantsEndpoint("/plants")

        Task {
            do {
                let plants: [Plant] = try await NetworkManager.shared.request(
                    endpoint: endpoint,
                    method: .GET
                )

                await MainActor.run {
                    self.plants = plants
                    self.loadedEndpoint = endpoint
                    self.errorMessage = nil
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    let format = NSLocalizedString("CATALOG_ERROR_CONNECTION_FORMAT", comment: "Connection error")
                    self.errorMessage = String(format: format, error.localizedDescription)
                    self.isLoading = false
                }
            }
        }
    }
}

/// Quand le catalogue doit relire `/plants` en revenant à l'écran.
enum CatalogueReload {
    /// Vrai au premier affichage, ou si la langue de l'app a changé depuis la
    /// dernière lecture (la requête porte `?lang=`). Faux au retour d'une
    /// fiche : la liste reste en place, et sa position avec elle.
    static func shouldFetch(hasPlants: Bool, loadedEndpoint: String?, endpoint: String) -> Bool {
        guard hasPlants, let loadedEndpoint else { return true }
        return loadedEndpoint != endpoint
    }
}
