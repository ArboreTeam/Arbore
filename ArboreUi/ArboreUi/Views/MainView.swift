import SwiftUI

struct MainView: View {
    @StateObject private var tabRouter = TabRouter()
    @EnvironmentObject var themeManager: ThemeManager
    @EnvironmentObject private var notificationRouter: NotificationRouter
    @State private var routedPlant: RoutedPlant?
    @ObservedObject private var celebrationCoordinator = GardenCelebrationCoordinator.shared

    var body: some View {
        TabView(selection: $tabRouter.selectedTab) {
            HomeView()
                .tabItem {
                    Image(systemName: tabRouter.selectedTab == .home ? "house.fill" : "house")
                    Text(L10n.t("TAB_HOME"))
                }
                .tag(TabSelection.home)

            CatalogueView()
                .tabItem {
                    Image(systemName: tabRouter.selectedTab == .explore ? "square.grid.2x2.fill" : "square.grid.2x2")
                    Text(L10n.t("TAB_CATALOG"))
                }
                .tag(TabSelection.explore)

            ManageGardenView()
                // Friction F11, même cause que sur la fiche plante (#874) et
                // la page santé (#884) : sans fond, la barre d'onglets laisse
                // voir ce qui passe dessous — les pastilles de mesure du Plan,
                // les cartes de l'agenda des soins.
                //
                // Posé ici, sur la vue d'onglet, et non dans
                // `ManageGardenView` : cet écran masque sa barre de navigation
                // (`navigationBarHidden`), et un `toolbarBackground` déclaré
                // sous une barre masquée n'atteint jamais la barre d'onglets.
                // Les pages du guide gardent la leur, d'où leur correctif qui
                // tient sur place.
                .toolbarBackground(ArboreDesign.Colors.background, for: .tabBar)
                .toolbarBackground(.visible, for: .tabBar)
                .tabItem {
                    Image(systemName: tabRouter.selectedTab == .garden ? "leaf.fill" : "leaf")
                    Text(L10n.t("TAB_GARDEN"))
                }
                .tag(TabSelection.garden)

            ProfileView()
                .environmentObject(themeManager)
                .tabItem {
                    Image(systemName: tabRouter.selectedTab == .profile ? "person.crop.circle.fill" : "person.crop.circle")
                    Text(L10n.t("TAB_PROFILE"))
                }
                .tag(TabSelection.profile)
        }
        .tint(ArboreDesign.Colors.primaryGreen)
        .environmentObject(tabRouter)
        // « Ton jardin est prêt ! » : posé ici, au-dessus des onglets, parce
        // que le parcours de création est déjà refermé quand le serveur
        // confirme l'enregistrement (`GardenCelebrationCoordinator`).
        .overlay {
            if let celebration = celebrationCoordinator.celebration {
                GardenCelebrationView(
                    plantCount: celebration.plantCount,
                    spaceType: celebration.spaceType,
                    onViewGarden: {
                        tabRouter.targetGardenId = celebration.gardenId
                        tabRouter.selectedTab = .garden
                        celebrationCoordinator.dismiss()
                    }
                )
                .accessibilityAddTraits(.isModal)
            }
        }
        #if DEBUG
        .modifier(MockGardenPleinEcran())
        #endif
        .onAppear {
            applyNotificationRoute(notificationRouter.pendingRoute)
        }
        .onChange(of: notificationRouter.pendingRoute) { _, route in
            applyNotificationRoute(route)
        }
        .sheet(item: $routedPlant) { routedPlant in
            PlantDetailView(plantID: routedPlant.id)
                .environmentObject(themeManager)
        }
        .alert(item: $notificationRouter.inAppNotification) { notification in
            Alert(
                title: Text(notification.title),
                message: Text(notification.body),
                primaryButton: .default(Text("Ouvrir")) {
                    notificationRouter.openInAppNotification(notification)
                },
                secondaryButton: .cancel(Text("Plus tard")) {
                    notificationRouter.inAppNotification = nil
                }
            )
        }
    }

    private func applyNotificationRoute(_ route: NotificationRoute?) {
        guard let route else { return }

        tabRouter.selectedTab = route.targetTab

        if case .plantDetail(let plantId) = route {
            routedPlant = RoutedPlant(id: plantId)
        }
    }
}

private struct RoutedPlant: Identifiable {
    let id: String
}
