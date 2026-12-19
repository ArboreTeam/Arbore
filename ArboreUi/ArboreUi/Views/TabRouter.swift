import SwiftUI

final class TabRouter: ObservableObject {
    @Published var selectedTab: TabSelection = .home
    /// Jardin à ouvrir lors du prochain affichage de l'onglet Jardin.
    @Published var targetGardenId: String?

    #if DEBUG
    init() {
        // Jardin factice : `-mockScreen` choisit l'onglet de départ.
        if let onglet = MockGarden.ongletInitial { selectedTab = onglet }
    }
    #endif
}
