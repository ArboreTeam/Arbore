#if DEBUG
import SwiftUI

// Écrans ouverts directement par `-mockGarden -mockScreen <nom>`.
//
// L'objectif est d'atteindre sans caméra, et sans dépendre d'une suite de
// touchers, chaque écran que le script de vérification photographie. Chaque
// écran est ouvert À SA PLACE dans l'app (le bon onglet, la vraie pile de
// navigation, la vraie barre d'onglets) : ce sont précisément les marges
// basses et les barres que le script mesure.
//
// Noms reconnus (voir aussi `tmp/mockgarden/ecrans.json`, écrit au lancement) :
//
//   accueil, catalogue, profil
//   fiche                         fiche de la première plante, poussée depuis le catalogue
//   sante                         page santé de cette plante
//   guide-lumiere, guide-eau, guide-sol, guide-securite, guide-cycle, guide-entretien
//   jardin-plan, jardin-soins     les deux segments de Mon jardin
//   questionnaire-<étape>         une étape de `GardenWizardStep`, par son nom
//   celebration                   l'écran « jardin créé », quand il est intégré
//   chat, chat-photo              le chat ouvert depuis l'accueil, sans ou avec une
//                                 conversation et une photo en attente ; pour les
//                                 tests d'interface, hors de la liste photographiée
extension MockGarden {

    /// `chat` ou `chat-photo` quand l'un des deux est demandé, sinon `nil`.
    static var ecranDuChat: String? {
        guard let ecran = ecranDemande, ecran == "chat" || ecran == "chat-photo" else { return nil }
        return ecran
    }

    static let ecranDemande: String? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard estActif, let rang = arguments.firstIndex(of: "-mockScreen"), arguments.indices.contains(rang + 1) else {
            return nil
        }
        return arguments[rang + 1]
    }()

    private static let prefixeQuestionnaire = "questionnaire-"
    private static let ecransDuCatalogue = [
        "fiche", "sante", "guide-lumiere", "guide-eau", "guide-sol",
        "guide-securite", "guide-cycle", "guide-entretien"
    ]

    static var ecransDisponibles: [String] {
        var ecrans = ["accueil", "catalogue"] + ecransDuCatalogue + ["profil", "jardin-plan", "jardin-soins"]
        ecrans += GardenWizardStep.allCases.map { prefixeQuestionnaire + String(describing: $0) }
        if celebration != nil { ecrans.append("celebration") }
        return ecrans
    }

    // MARK: - Onglet de départ

    static var ongletInitial: TabSelection? {
        guard let ecran = ecranDemande else { return nil }
        if ecran == "profil" { return .profile }
        if ecran.hasPrefix("jardin-") { return .garden }
        if ecran == "catalogue" || ecransDuCatalogue.contains(ecran) { return .explore }
        return .home
    }

    /// Segment de Mon jardin à afficher, par la valeur brute de
    /// `GardenDetailsPage.Tab` : `nil` laisse le segment par défaut.
    static var segmentJardin: String? {
        switch ecranDemande {
        case "jardin-soins": return "Soins"
        case "jardin-plan": return "Plan"
        default: return nil
        }
    }

    // MARK: - Fiche plante et pages du guide

    private static func traduction(de plante: Plant) -> PlantTranslation? {
        let langue = (Bundle.main.preferredLocalizations.first ?? "en").prefix(2).lowercased()
        return plante.translations[langue] ?? plante.translations["en"] ?? plante.translations.values.first
    }

    /// Écran à pousser sur la pile du catalogue, ou `nil`.
    static var ecranDuCatalogue: AnyView? {
        guard let ecran = ecranDemande, ecransDuCatalogue.contains(ecran),
              let plante = plante(MockGarden.ficheRang) else { return nil }
        let textes = traduction(de: plante)

        switch ecran {
        case "fiche":
            return AnyView(PlantDetailView(plantID: plante.id, previewPlant: plante))
        case "sante":
            return AnyView(SanteDetailView(health: textes?.health, plantName: plante.name))
        case "guide-lumiere":
            return AnyView(SoleilDetailView(sun: textes?.sun))
        case "guide-eau":
            return AnyView(EauDetailView(water: textes?.water, plantName: plante.name,
                                         wateringIntervalDays: plante.botanicalProfile?.wateringIntervalDays))
        case "guide-sol":
            return AnyView(TerreDetailView(soil: textes?.soilAndPot, plantName: plante.name))
        case "guide-securite":
            return AnyView(ToxiciteDetailView(profile: plante.botanicalProfile, flags: plante.flags, plantName: plante.name))
        case "guide-cycle":
            return AnyView(CycleDeVieView(lifecycle: textes?.lifeCycle))
        case "guide-entretien":
            return AnyView(EntretienView(care: textes?.care))
        default:
            return nil
        }
    }

    // MARK: - Questionnaire

    static var ouvreLeQuestionnaire: Bool {
        ecranDemande?.hasPrefix(prefixeQuestionnaire) == true
    }

    /// Étape demandée, retrouvée par son NOM : aucune étape n'est citée ici à
    /// la compilation, pour qu'en retirer une du questionnaire ne casse rien.
    /// Les réponses des étapes précédentes sont posées, celles de l'étape
    /// affichée restent vierges : c'est l'état qu'un utilisateur y trouve.
    static func etapeDuQuestionnaire(_ etat: GardenWizardState) -> GardenWizardStep? {
        guard let ecran = ecranDemande, ecran.hasPrefix(prefixeQuestionnaire) else { return nil }
        let nom = String(ecran.dropFirst(prefixeQuestionnaire.count))
        guard let etape = GardenWizardStep.allCases.first(where: { String(describing: $0) == nom }) else { return nil }

        // L'ordre des étapes est lu dans l'énumération, pas supposé : il a
        // déjà changé une fois.
        for precedente in GardenWizardStep.allCases.prefix(while: { $0 != etape }) {
            switch String(describing: precedente) {
            case "style": etat.style = .mediterranean
            // L'étape « sol » n'existe que pour un jardin de pleine terre.
            case "spaceType": etat.spaceType = nom == "soil" ? .garden : .terrace
            case "exposure": etat.exposure = .fullSun
            case "maintenance": etat.maintenance = .easy
            case "safety": etat.safetySelections = [.pets]
            default: break
            }
        }

        if nom == "aiSuggestion" {
            // Changer `spaceType` fait remettre à zéro, par l'écran lui-même,
            // tout ce qui dépend du lieu. Les mesures sont donc posées juste
            // après, une fois cette remise à zéro passée.
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 150_000_000)
                etat.scanMethod = .gardenPerimeter
                etat.createdGardenId = idJardin
                etat.measuredArea = surface
                etat.measuredPerimeter = perimetre
                etat.measuredBoundaryPoints = contour.map { SIMD3<Float>($0[0], $0[1], $0[2]) }
                etat.location = questionnaire.location
                etat.siteProfile = questionnaire.siteProfile
                etat.conditionalAnswers = questionnaire.conditionalAnswers ?? GardenConditionalAnswersDTO()
            }
        }
        return etape
    }

    // MARK: - Célébration

    /// La célébration à annoncer. Elle passe par le vrai coordinateur et le
    /// vrai habillage de `MainView` : seule la relecture du serveur est
    /// remplacée par un « oui » immédiat, puisque rien ne doit sortir. Rendre
    /// `nil` ici retire `celebration` de la liste des écrans, et le script le
    /// compte alors comme absent.
    static var celebration: GardenCelebrationCoordinator.Celebration? {
        // LOT-FINAL: célébration
        GardenCelebrationCoordinator.Celebration(gardenId: idJardin, plantCount: fiches.count, spaceType: .terrace)
    }
}

/// Posé sur la pile du catalogue : pousse la fiche ou la page de guide demandée.
struct MockGardenPileCatalogue: ViewModifier {
    @State private var pousse = MockGarden.ecranDuCatalogue != nil

    func body(content: Content) -> some View {
        content.navigationDestination(isPresented: $pousse) {
            MockGarden.ecranDuCatalogue
        }
    }
}

/// Posé sur la vue à onglets : déclenche les écrans que l'app pose elle-même
/// au-dessus des onglets.
struct MockGardenPleinEcran: ViewModifier {
    func body(content: Content) -> some View {
        content.task {
            guard MockGarden.ecranDemande == "celebration", let annonce = MockGarden.celebration else { return }
            GardenCelebrationCoordinator.shared.verify(annonce, context: { .idle }, confirm: { true })
        }
    }
}

/// Rend une icône de la DA visible de l'arbre d'accessibilité, sous
/// `-mockGarden` seulement, pour que le script sache où elle est et laquelle
/// c'est. Hors jardin factice, l'icône reste décorative et masquée.
struct MockGardenReperageIcone: ViewModifier {
    let nom: String

    func body(content: Content) -> some View {
        if MockGarden.estActif && !MockGarden.sansReperage {
            content
                .accessibilityHidden(false)
                .accessibilityIdentifier("arbore-icon:\(nom)")
        } else {
            content
        }
    }
}
#endif
