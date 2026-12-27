import XCTest

/// Capture des écrans pour `scripts/verify-display.sh`.
///
/// Ce test ne vérifie rien par lui-même : il photographie chaque écran du
/// jardin factice (`-mockGarden`) et consigne, pour chaque capture, l'arbre
/// d'accessibilité avec le cadre de chaque élément. L'analyse (texte coupé,
/// élément sous la barre d'onglets, icône vide ou débordante) est faite
/// ensuite, hors simulateur, à partir de ces deux fichiers.
///
/// Il est **sauté** partout ailleurs que sous le script : sans la variable
/// `ARBORE_VERIFY_DISPLAY=1`, il rend un `XCTSkip`. Le job `ios_ui` de la CI ne
/// la pose pas, donc ne l'exécute pas.
///
/// Variables lues (passées par `xcodebuild` avec le préfixe `TEST_RUNNER_`) :
///   - `ARBORE_VERIFY_DISPLAY`  : `1` pour exécuter ;
///   - `ARBORE_VERIFY_OUT`      : dossier de sortie, sur la machine hôte ;
///   - `ARBORE_VERIFY_ECRANS`   : noms d'écrans `-mockScreen`, séparés par des virgules ;
///   - `ARBORE_VERIFY_VARIANTE` : nom de la variante, par exemple `clair-defaut`.
///   - `ARBORE_VERIFY_LANGUE`   : langue de l'app, `fr` par défaut.
final class VerificationAffichageUITests: XCTestCase {

    private let pagesMaximum = 14

    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    @MainActor
    func test_capturerLesEcrans() throws {
        let environnement = ProcessInfo.processInfo.environment
        guard environnement["ARBORE_VERIFY_DISPLAY"] == "1" else {
            throw XCTSkip("Capture réservée à scripts/verify-display.sh (ARBORE_VERIFY_DISPLAY=1).")
        }
        guard let chemin = environnement["ARBORE_VERIFY_OUT"], !chemin.isEmpty else {
            return XCTFail("ARBORE_VERIFY_OUT manquant")
        }
        let ecrans = (environnement["ARBORE_VERIFY_ECRANS"] ?? "")
            .split(separator: ",").map(String.init).filter { !$0.isEmpty }
        let variante = environnement["ARBORE_VERIFY_VARIANTE"] ?? "variante"
        let dossier = URL(fileURLWithPath: chemin).appendingPathComponent(variante, isDirectory: true)
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)

        var bilan: [[String: Any]] = []
        for ecran in ecrans {
            let pages = capturer(ecran, dans: dossier)
            bilan.append(["ecran": ecran, "pages": pages])
            // Aux tailles Accessibilité, la légende porte tous les noms : rien à toucher.
            if ecran == "jardin-plan", variante.hasSuffix("-defaut") {
                let touchees = capturerPlantesTouchees(dans: dossier)
                bilan.append(["ecran": Self.ecranPlanteTouchee, "pages": touchees])
            }
        }

        let donnees = try JSONSerialization.data(withJSONObject: ["variante": variante, "ecrans": bilan], options: [.prettyPrinted, .sortedKeys])
        try donnees.write(to: dossier.appendingPathComponent("bilan.json"))
    }

    // MARK: - Plan : chaque plante touchée

    static let ecranPlanteTouchee = "jardin-plan-toucher"

    /// Au texte par défaut, le plan masque une étiquette qui en gêne une
    /// autre (UI Kit v0.20, v0.21) : le nom doit alors s'afficher quand on
    /// touche la plante. Une capture par plante touchée, app relancée à chaque
    /// fois pour partir d'un plan sans sélection ; `plante` porte le libellé
    /// d'accessibilité du bouton touché.
    @MainActor
    private func capturerPlantesTouchees(dans dossier: URL) -> Int {
        let app = XCUIApplication()
        let langue = ProcessInfo.processInfo.environment["ARBORE_VERIFY_LANGUE"] ?? "fr"
        let region = langue == "fr" ? "fr_FR" : "\(langue)_\(langue.uppercased())"
        app.launchArguments = [
            "-mockGarden", "-mockScreen", "jardin-plan",
            "-AppleLanguages", "(\(langue))", "-AppleLocale", region
        ]
        func plantes() -> [XCUIElement] {
            let plan = app.descendants(matching: .any)["plan.map"]
            guard plan.waitForExistence(timeout: 20) else { return [] }
            return plan.buttons.allElementsBoundByIndex.filter { !$0.label.isEmpty && $0.identifier != "plan.recenter" }
        }
        app.launch()
        let libelles = plantes().map(\.label)
        app.terminate()

        var pages = 0
        for libelle in libelles {
            app.launch()
            defer { app.terminate() }
            guard let bouton = plantes().first(where: { $0.label == libelle }), bouton.isHittable else { continue }
            bouton.tap()
            Thread.sleep(forTimeInterval: 1.0)
            guard let arbre = attendreStabilite(app) else { continue }
            let base = "\(Self.ecranPlanteTouchee)__p\(String(format: "%02d", pages))"
            let image = XCUIScreen.main.screenshot()
            try? image.pngRepresentation.write(to: dossier.appendingPathComponent(base + ".png"))
            let fenetre = app.frame
            let fiche: [String: Any] = [
                "ecran": Self.ecranPlanteTouchee,
                "page": pages,
                "plante": libelle,
                "fenetre": [fenetre.minX, fenetre.minY, fenetre.width, fenetre.height],
                "pixels": [image.image.size.width * image.image.scale, image.image.size.height * image.image.scale],
                "arbre": arbre
            ]
            if let donnees = try? JSONSerialization.data(withJSONObject: fiche, options: [.sortedKeys]) {
                try? donnees.write(to: dossier.appendingPathComponent(base + ".json"))
            }
            pages += 1
        }
        return pages
    }

    // MARK: - Un écran

    @MainActor
    private func capturer(_ ecran: String, dans dossier: URL) -> Int {
        let app = XCUIApplication()
        // Français par défaut ; `ARBORE_VERIFY_LANGUE=en` pour regarder un
        // écran dans une autre langue (code à deux lettres).
        let langue = ProcessInfo.processInfo.environment["ARBORE_VERIFY_LANGUE"] ?? "fr"
        let region = langue == "fr" ? "fr_FR" : "\(langue)_\(langue.uppercased())"
        app.launchArguments = [
            "-mockGarden", "-mockScreen", ecran,
            "-AppleLanguages", "(\(langue))", "-AppleLocale", region
        ]
        app.launch()
        defer { app.terminate() }

        // L'écran de lancement (2 s) ne porte aucun bouton, tous les écrans
        // capturés en portent : le premier bouton signale qu'il est parti.
        _ = app.buttons.firstMatch.waitForExistence(timeout: 20)
        Thread.sleep(forTimeInterval: 1.0)
        var precedent = attendreStabilite(app)

        var pages = 0
        while pages < pagesMaximum {
            guard let arbre = precedent else { break }
            let base = "\(ecran)__p\(String(format: "%02d", pages))"
            let image = XCUIScreen.main.screenshot()
            try? image.pngRepresentation.write(to: dossier.appendingPathComponent(base + ".png"))

            let fenetre = app.frame
            let fiche: [String: Any] = [
                "ecran": ecran,
                "page": pages,
                "fenetre": [fenetre.minX, fenetre.minY, fenetre.width, fenetre.height],
                "pixels": [image.image.size.width * image.image.scale, image.image.size.height * image.image.scale],
                "arbre": arbre
            ]
            if let donnees = try? JSONSerialization.data(withJSONObject: fiche, options: [.sortedKeys]) {
                try? donnees.write(to: dossier.appendingPathComponent(base + ".json"))
            }
            pages += 1

            // Défilement lent, sans élan : un demi-écran à chaque fois, pour que
            // deux captures voisines se recouvrent.
            let depart = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.70))
            let arrivee = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.28))
            depart.press(forDuration: 0.05, thenDragTo: arrivee, withVelocity: .slow, thenHoldForDuration: 0.25)
            Thread.sleep(forTimeInterval: 0.5)

            let suivant = instantane(app)
            if let suivant, signature(suivant) == signature(arbre) { break }
            precedent = suivant
        }
        return pages
    }

    /// Attend que deux relevés successifs soient identiques : l'écran a fini de
    /// charger et ses transitions sont terminées.
    @MainActor
    private func attendreStabilite(_ app: XCUIApplication) -> [String: Any]? {
        var dernier = instantane(app)
        for _ in 0..<8 {
            Thread.sleep(forTimeInterval: 0.6)
            let courant = instantane(app)
            if let dernier, let courant, signature(dernier) == signature(courant) { return courant }
            dernier = courant
        }
        return dernier
    }

    // MARK: - Arbre d'accessibilité

    @MainActor
    private func instantane(_ app: XCUIApplication) -> [String: Any]? {
        guard let racine = try? app.snapshot() else { return nil }
        return decrire(racine)
    }

    private func decrire(_ element: XCUIElementSnapshot) -> [String: Any] {
        let cadre = element.frame
        var noeud: [String: Any] = [
            "type": nom(element.elementType),
            "cadre": [cadre.minX, cadre.minY, cadre.width, cadre.height].map { ($0.isFinite ? Double($0) : 0) }
        ]
        if !element.label.isEmpty { noeud["libelle"] = element.label }
        if !element.identifier.isEmpty { noeud["identifiant"] = element.identifier }
        if let valeur = element.value as? String, !valeur.isEmpty { noeud["valeur"] = valeur }
        if !element.isEnabled { noeud["inactif"] = true }
        if element.isSelected { noeud["selectionne"] = true }
        let enfants = element.children.map(decrire)
        if !enfants.isEmpty { noeud["enfants"] = enfants }
        return noeud
    }

    /// Empreinte de ce qui est affiché : les textes et leur position. Deux
    /// empreintes égales après un défilement signifient qu'on est en bas.
    private func signature(_ noeud: [String: Any]) -> String {
        var lignes: [String] = []
        func parcourir(_ n: [String: Any]) {
            if let type = n["type"] as? String, type == "texte" || type == "image" || type == "bouton",
               let cadre = n["cadre"] as? [Double] {
                let libelle = (n["libelle"] as? String) ?? (n["identifiant"] as? String) ?? ""
                lignes.append("\(type)|\(libelle)|\(Int(cadre[0]))|\(Int(cadre[1]))")
            }
            for enfant in (n["enfants"] as? [[String: Any]]) ?? [] { parcourir(enfant) }
        }
        parcourir(noeud)
        return lignes.sorted().joined(separator: "\n")
    }

    private func nom(_ type: XCUIElement.ElementType) -> String {
        switch type {
        case .application: return "application"
        case .window: return "fenetre"
        case .staticText: return "texte"
        case .button: return "bouton"
        case .image: return "image"
        case .icon: return "image"
        case .tabBar: return "barre-onglets"
        case .navigationBar: return "barre-navigation"
        case .toolbar: return "barre-outils"
        case .scrollView: return "defilement"
        case .collectionView: return "defilement"
        case .table: return "defilement"
        case .cell: return "cellule"
        case .textField, .secureTextField, .searchField, .textView: return "champ"
        case .switch, .toggle: return "interrupteur"
        case .link: return "lien"
        case .segmentedControl: return "segments"
        case .progressIndicator, .activityIndicator: return "progression"
        case .alert, .sheet: return "alerte"
        case .keyboard: return "clavier"
        case .statusBar: return "barre-etat"
        default: return "autre"
        }
    }
}
