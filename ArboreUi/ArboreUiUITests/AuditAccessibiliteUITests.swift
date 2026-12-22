import XCTest

/// Audit d'accessibilité automatique (`performAccessibilityAudit`), tous types,
/// sur les écrans du jardin factice.
///
/// Ce test RELÈVE, il ne juge pas : chaque problème est consigné avec son type,
/// son élément et son cadre, et le tri entre vrais défauts et faux positifs se
/// fait ensuite, sur le relevé et les captures. Il n'échoue donc jamais à cause
/// d'un problème d'accessibilité.
///
/// Hors CI : sans `ARBORE_AUDIT_A11Y=1` (préfixe `TEST_RUNNER_` côté
/// `xcodebuild`), il rend un `XCTSkip`. La taille du texte se règle avant, sur
/// le simulateur (`simctl ui <udid> content_size`).
///
///   - `ARBORE_AUDIT_OUT`      : dossier de sortie, sur la machine hôte ;
///   - `ARBORE_AUDIT_ECRANS`   : écrans, séparés par des virgules ;
///   - `ARBORE_AUDIT_VARIANTE` : nom de la variante (`defaut`, `ax5`).
///
/// Écrans : les noms `-mockScreen`, plus `connexion`, `inscription`,
/// `acceptation-invite`, `accueil-sans-jardin`, `mesure-ra`.
final class AuditAccessibiliteUITests: XCTestCase {

    private let pagesMaximum = 24

    override func setUpWithError() throws { continueAfterFailure = true }

    @MainActor
    func test_auditerLesEcrans() throws {
        let env = ProcessInfo.processInfo.environment
        guard env["ARBORE_AUDIT_A11Y"] == "1" else {
            throw XCTSkip("Audit d'accessibilité sur demande (ARBORE_AUDIT_A11Y=1).")
        }
        let sortie = try XCTUnwrap(env["ARBORE_AUDIT_OUT"], "ARBORE_AUDIT_OUT manquant")
        let variante = env["ARBORE_AUDIT_VARIANTE"] ?? "defaut"
        let ecrans = (env["ARBORE_AUDIT_ECRANS"] ?? "").split(separator: ",").map(String.init)
        let dossier = URL(fileURLWithPath: sortie).appendingPathComponent(variante, isDirectory: true)
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        for ecran in ecrans {
            XCTContext.runActivity(named: ecran) { _ in auditer(ecran, dans: dossier) }
        }
    }

    // MARK: - Un écran

    @MainActor
    private func auditer(_ ecran: String, dans dossier: URL) {
        let app = XCUIApplication()
        var arguments = ["-mockGarden", "-mockSansReperage", "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        switch ecran {
        case "connexion", "inscription", "acceptation-invite":
            arguments += ["-mockDeconnecte"]
        case "accueil-sans-jardin":
            arguments += ["-mockSansJardin", "-mockScreen", "accueil"]
        case "mesure-ra":
            arguments += ["-mockScreen", "questionnaire-scanMethod"]
        default:
            arguments += ["-mockScreen", ecran]
        }
        app.launchArguments = arguments
        app.launch()
        defer { app.terminate() }
        _ = app.buttons.firstMatch.waitForExistence(timeout: 20)
        Thread.sleep(forTimeInterval: 3)

        var atteint = true
        switch ecran {
        case "inscription":
            atteint = toucher(app, "S'inscrire")
        case "acceptation-invite":
            atteint = toucher(app, "Continuer sans compte")
        case "mesure-ra":
            atteint = toucher(app, "Tracer mon jardin au sol") && toucher(app, "Démarrer le scan")
            let systeme = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            if systeme.alerts.firstMatch.waitForExistence(timeout: 3) {
                systeme.alerts.buttons.element(boundBy: systeme.alerts.buttons.count - 1).tap()
                Thread.sleep(forTimeInterval: 2)
            }
        default: break
        }

        // La vue RA ne défile pas : un glissement y ferait autre chose.
        let enRA = ecran.hasPrefix("ra-") || ecran == "mesure-ra"
        var page = 0
        var precedente = ""
        while page < pagesMaximum {
            guard let racine = try? app.snapshot() else { break }
            let empreinte = signature(racine)
            if empreinte == precedente { break }
            precedente = empreinte
            let base = "\(ecran)__p\(String(format: "%02d", page))"
            let capture = XCUIScreen.main.screenshot()
            try? capture.pngRepresentation.write(to: dossier.appendingPathComponent(base + ".png"))

            var problemes: [[String: Any]] = []
            var erreur = ""
            do {
                try app.performAccessibilityAudit(for: .all) { probleme in
                    var p: [String: Any] = [
                        "type": Self.nom(probleme.auditType),
                        "resume": probleme.compactDescription,
                        "detail": probleme.detailedDescription
                    ]
                    if let element = probleme.element {
                        p["elementDescription"] = element.description
                        // `snapshot()` rend une erreur au lieu de faire
                        // échouer le test si l'élément a disparu.
                        if let s = try? element.snapshot() { p["element"] = Self.decrire(s, enfants: false) }
                    }
                    problemes.append(p)
                    return true
                }
            } catch { erreur = "\(error)" }

            let f = app.frame
            let fiche: [String: Any] = [
                "ecran": ecran, "page": page, "atteint": atteint, "erreur": erreur,
                "fenetre": [f.minX, f.minY, f.width, f.height],
                "problemes": problemes, "arbre": Self.decrire(racine, enfants: true)
            ]
            if let d = try? JSONSerialization.data(withJSONObject: fiche, options: [.sortedKeys, .prettyPrinted]) {
                try? d.write(to: dossier.appendingPathComponent(base + ".json"))
            }
            page += 1
            if enRA { break }

            let depart = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.74))
            let arrivee = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.24))
            depart.press(forDuration: 0.05, thenDragTo: arrivee, withVelocity: .slow, thenHoldForDuration: 0.25)
            Thread.sleep(forTimeInterval: 0.6)
        }
    }

    /// Touche un bouton par son libellé, en défilant s'il est plus bas.
    @MainActor
    private func toucher(_ app: XCUIApplication, _ libelle: String) -> Bool {
        let bouton = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", libelle)).firstMatch
        guard bouton.waitForExistence(timeout: 5) else { return false }
        for _ in 0..<10 where !bouton.isHittable || bouton.frame.maxY > app.frame.maxY - 20 { app.swipeUp(velocity: .slow) }
        guard bouton.isHittable else { return false }
        bouton.tap()
        Thread.sleep(forTimeInterval: 2.5)
        return true
    }

    // MARK: - Relevés

    private static func nom(_ type: XCUIAccessibilityAuditType) -> String {
        switch type {
        case .contrast: return "contraste"
        case .elementDetection: return "element-non-detecte"
        case .hitRegion: return "zone-tactile"
        case .sufficientElementDescription: return "description"
        case .dynamicType: return "texte-dynamique"
        case .textClipped: return "texte-coupe"
        case .trait: return "trait"
        default: return "autre-\(type.rawValue)"
        }
    }

    private static func decrire(_ e: XCUIElementSnapshot, enfants: Bool) -> [String: Any] {
        let c = e.frame
        var n: [String: Any] = [
            "type": e.elementType.rawValue,
            "cadre": [c.minX, c.minY, c.width, c.height].map { $0.isFinite ? Double($0) : 0 }
        ]
        if !e.label.isEmpty { n["libelle"] = e.label }
        if !e.identifier.isEmpty { n["identifiant"] = e.identifier }
        if let v = e.value as? String, !v.isEmpty { n["valeur"] = v }
        if let p = e.placeholderValue, !p.isEmpty { n["indication"] = p }
        if !e.isEnabled { n["inactif"] = true }
        if e.isSelected { n["selectionne"] = true }
        if enfants, !e.children.isEmpty { n["enfants"] = e.children.map { decrire($0, enfants: true) } }
        return n
    }

    private func signature(_ e: XCUIElementSnapshot) -> String {
        var lignes: [String] = []
        func visiter(_ n: XCUIElementSnapshot) {
            if !n.label.isEmpty, n.frame.minY.isFinite { lignes.append("\(n.label)|\(Int(n.frame.minX))|\(Int(n.frame.minY))") }
            n.children.forEach(visiter)
        }
        visiter(e)
        return lignes.sorted().joined(separator: "\n")
    }
}
