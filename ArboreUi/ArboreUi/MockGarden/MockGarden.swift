#if DEBUG
import Foundation
import os

// Jardin factice de vérification de l'affichage.
//
// Activé par l'argument de lancement `-mockGarden`, et compilé en DEBUG
// seulement : ce dossier entier est entouré de `#if DEBUG`, et chaque accroche
// posée dans le code de l'app l'est aussi. Un binaire Release ne contient ni
// ces types, ni ces chaînes.
//
// Pourquoi il existe : le schéma `ArboreUi` en Debug parle à l'API de
// production. Ouvrir l'app pour regarder un écran, c'est donc lire, et parfois
// écrire, des données réelles. Avec `-mockGarden` :
//
//   - l'app s'ouvre directement sur l'accueil, « connectée », avec le jardin
//     « Mon balcon » (terrasse, 1,64 m², 5,90 m, orientation Est) et ses quatre
//     plantes ;
//   - rien ne sort de l'appareil : `MockGardenReseau.swift` intercepte toutes
//     les sessions `URLSession` du processus, sert les réponses de l'API depuis
//     `MockGardenDonnees.swift` et refuse tout le reste ;
//   - rien n'est écrit côté serveur, puisque rien n'y arrive ; côté appareil,
//     les réglages semés vivent dans un domaine volatil de `UserDefaults` et
//     disparaissent avec le processus. Seuls deux fichiers sont posés dans
//     `Documents` (la scène et le questionnaire du jardin), et ils sont retirés
//     au premier lancement sans l'argument.
//
// `-mockScreen <nom>` ouvre directement un écran (voir `MockGardenEcrans.swift`).
enum MockGarden {

    static let estActif = ProcessInfo.processInfo.arguments.contains("-mockGarden")

    // MARK: Réglages des tests d'interface

    /// `-mockInvite` : la session est présentée comme une session invité
    /// (`GuestSession.isGuest`), sans appeler Firebase.
    static let estInvite = ProcessInfo.processInfo.arguments.contains("-mockInvite")

    /// `-mockSansIntervalle` : les fiches n'ont pas de `wateringIntervalDays`,
    /// pour tester l'intervalle proposé par défaut.
    static let sansIntervalle = ProcessInfo.processInfo.arguments.contains("-mockSansIntervalle")

    /// `-mockSansReperage` : les icônes de la DA restent masquées de
    /// l'accessibilité, comme dans l'app réelle. Sans cet argument, le jardin
    /// factice les expose pour `verify-display.sh` ; un audit d'accessibilité
    /// ou un relevé de l'ordre de lecture y verrait de faux éléments.
    static let sansReperage = ProcessInfo.processInfo.arguments.contains("-mockSansReperage")

    /// `-mockDeconnecte` : l'app s'ouvre sur l'écran de connexion, toujours
    /// sans réseau.
    static let estDeconnecte = ProcessInfo.processInfo.arguments.contains("-mockDeconnecte")

    /// `-mockSansJardin` : le compte n'a aucun jardin, comme après une
    /// première installation.
    static let sansJardin = ProcessInfo.processInfo.arguments.contains("-mockSansJardin")

    /// `-mockFicheRang N` : la fiche ouverte par les écrans du catalogue
    /// (`fiche`, `guide-eau`…), 0 par défaut.
    static var ficheRang: Int { entier(apres: "-mockFicheRang") ?? 0 }

    /// `-mockDelaiFiche S` : la lecture d'UNE fiche (`/plants/<id>`) répond
    /// après S secondes, pour tester une fiche qui arrive après un choix de
    /// l'utilisateur.
    static var delaiFiche: Double { Double(entier(apres: "-mockDelaiFiche") ?? 0) }

    private static func entier(apres option: String) -> Int? {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: option), a.indices.contains(i + 1) else { return nil }
        return Int(a[i + 1])
    }

    static let journal = Logger(subsystem: "com.arboreteam.arbore", category: "MockGarden")

    /// Dossier des traces du jardin factice, dans le conteneur de l'app :
    /// `tmp/mockgarden/`. Le script de vérification le relit par
    /// `simctl get_app_container`.
    static let dossierTraces: URL = {
        let dossier = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("mockgarden", isDirectory: true)
        try? FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        return dossier
    }()

    private static let clesReglages = ["isLoggedIn", "wateringRoutines", "plantCareRoutines", "gardenCareActions"]

    /// À appeler en tout premier dans `didFinishLaunching`, avant Sentry et
    /// Firebase : l'interception doit être en place avant que le premier SDK
    /// ne crée sa session.
    static func installerSiDemande() {
        guard estActif else {
            retirerFichiersLocaux()
            return
        }

        MockGardenReseau.installer()
        semerReglages()
        poserFichiersLocaux()
        ecrireManifeste()
        journal.notice("jardin factice actif, écran demandé : \(ecranDemande ?? "aucun", privacy: .public)")
    }

    /// Les réglages vont dans le domaine des arguments de lancement : c'est le
    /// plus prioritaire, et il est volatil. Rien n'est donc persisté, et un
    /// lancement ordinaire retrouve exactement l'état qu'il avait laissé.
    private static func semerReglages() {
        let reglages = UserDefaults.standard
        var domaine = reglages.volatileDomain(forName: UserDefaults.argumentDomain)
        let encodeur = JSONEncoder()

        domaine["isLoggedIn"] = !estDeconnecte
        domaine["wateringRoutines"] = try? encodeur.encode(arrosages)
        domaine["plantCareRoutines"] = try? encodeur.encode(entretiens)
        domaine["gardenCareActions"] = try? encodeur.encode(historique)

        reglages.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        reglages.setVolatileDomain(domaine, forName: UserDefaults.argumentDomain)
    }

    private static var fichiersLocaux: [URL] {
        [GardenLocalStore.sceneURL(for: idJardin), GardenLocalStore.wizardURL(for: idJardin)]
    }

    private static func poserFichiersLocaux() {
        try? donneesScene().write(to: GardenLocalStore.sceneURL(for: idJardin), options: .atomic)
        try? GardenLocalStore.saveWizard(questionnaire, for: idJardin)
    }

    private static func retirerFichiersLocaux() {
        for fichier in fichiersLocaux where FileManager.default.fileExists(atPath: fichier.path) {
            try? FileManager.default.removeItem(at: fichier)
        }
    }

    /// Liste des écrans que cette version de l'app sait ouvrir. Le script la
    /// lit au lieu de la deviner : une étape de questionnaire supprimée ou une
    /// célébration pas encore intégrée deviennent des écrans absents, pas des
    /// échecs.
    private static func ecrireManifeste() {
        let manifeste: [String: Any] = [
            "ecrans": ecransDisponibles,
            "ecranDemande": ecranDemande ?? "",
            "jardin": ["id": idJardin, "nom": nomJardin, "surface": surface, "perimetre": perimetre],
            "plantes": fiches.map { ["id": $0.id, "nom": $0.nom] }
        ]
        try? donneesJSON(manifeste).write(to: dossierTraces.appendingPathComponent("ecrans.json"), options: .atomic)
    }
}
#endif
