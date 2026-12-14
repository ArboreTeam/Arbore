import XCTest

/// Une seule consigne sous le réticule, quelle que soit la situation.
///
/// Ouvre la vue RA du jardin factice dans chacune de ses situations
/// (`-mockScreen ra-consigne-<cas>`, cf. `MockGardenRA.swift`) et vérifie deux
/// choses : il n'y a jamais plus d'une capsule à l'écran, et elle dit le bon
/// texte. Le défaut d'origine : en visant une plante, « Surface prête · touche
/// pour planter » et « Touche pour modifier » se superposaient.
///
/// Un second test regarde le PASSAGE d'une consigne à l'autre : l'ancien et le
/// nouveau texte ne doivent jamais être lisibles en même temps. L'arbre
/// d'accessibilité ne voit pas un fondu enchaîné, donc ce test compare des
/// images : chaque image prise pendant l'alternance doit être l'une des deux
/// consignes, jamais un mélange.
///
/// Comme les autres vérifications d'affichage, ce test ne tourne que sur
/// demande : sans `ARBORE_VERIFY_DISPLAY=1` (préfixe `TEST_RUNNER_` côté
/// `xcodebuild`), il rend un `XCTSkip`. `ARBORE_VERIFY_OUT`, facultatif, reçoit
/// une capture par situation.
final class ConsigneReticuleUITests: XCTestCase {

    /// Situation, et texte attendu en français.
    private let situations: [(ecran: String, texte: String)] = [
        ("recherche", "Balaye lentement le sol"),
        ("impossible", "Surface trop inclinée"),
        ("surface-prete", "Surface prête · touche pour planter"),
        ("pret-a-planter", "Touche pour planter"),
        ("plante-visee", "Touche pour modifier"),
        ("plante-visee-sans-choix", "Touche pour modifier"),
        ("plante-selectionnee", "Touche ailleurs pour la relâcher"),
        ("trace", "Touche le sol pour ajouter un coin")
    ]

    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    @MainActor
    func test_uneSeuleConsigneSousLeReticule() throws {
        let environnement = ProcessInfo.processInfo.environment
        guard environnement["ARBORE_VERIFY_DISPLAY"] == "1" else {
            throw XCTSkip("Vérification d'affichage réservée (ARBORE_VERIFY_DISPLAY=1).")
        }
        let sortie = environnement["ARBORE_VERIFY_OUT"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
        if let sortie {
            try FileManager.default.createDirectory(at: sortie, withIntermediateDirectories: true)
        }

        for situation in situations {
            let app = XCUIApplication()
            app.launchArguments = [
                "-mockGarden", "-mockScreen", "ra-consigne-\(situation.ecran)",
                "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"
            ]
            app.launch()

            let capsules = app.descendants(matching: .any).matching(identifier: "ar.reticleHint")
            XCTAssertTrue(capsules.firstMatch.waitForExistence(timeout: 30),
                          "\(situation.ecran) : aucune consigne sous le réticule")
            // Laisser passer les fondus : une seconde capsule aurait le temps
            // d'apparaître.
            Thread.sleep(forTimeInterval: 1.5)

            XCTAssertEqual(capsules.count, 1, "\(situation.ecran) : \(capsules.count) capsules à l'écran")
            XCTAssertEqual(capsules.firstMatch.label, situation.texte, "\(situation.ecran)")

            // Aucune AUTRE consigne ne traîne ailleurs à l'écran, sous un
            // autre identifiant : on cherche les textes eux-mêmes.
            for autre in Set(situations.map(\.texte)) where autre != situation.texte {
                let intrus = app.staticTexts.matching(NSPredicate(format: "label == %@", autre))
                XCTAssertEqual(intrus.count, 0, "\(situation.ecran) : « \(autre) » est aussi à l'écran")
            }

            if let sortie {
                let image = XCUIScreen.main.screenshot().pngRepresentation
                try image.write(to: sortie.appendingPathComponent("consigne-\(situation.ecran).png"))
            }
            app.terminate()
        }
    }

    // MARK: - Le passage d'une consigne à l'autre

    @MainActor
    func test_lePassageNAfficheJamaisDeuxTextes() throws {
        let environnement = ProcessInfo.processInfo.environment
        guard environnement["ARBORE_VERIFY_DISPLAY"] == "1" else {
            throw XCTSkip("Vérification d'affichage réservée (ARBORE_VERIFY_DISPLAY=1).")
        }
        let sortie = environnement["ARBORE_VERIFY_OUT"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
        if let sortie {
            try FileManager.default.createDirectory(at: sortie, withIntermediateDirectories: true)
        }

        // Les deux consignes au repos : les seules images admises.
        let surface = try bandeAuRepos("surface-prete")
        let plante = try bandeAuRepos("plante-visee-sans-choix")
        XCTAssertGreaterThan(ecart(surface, plante), seuilMelange * 4,
                             "les deux consignes de référence devraient différer nettement")

        let app = lancer("alternance")
        defer { app.terminate() }
        let capsule = app.descendants(matching: .any).matching(identifier: "ar.reticleHint").firstMatch
        XCTAssertTrue(capsule.waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 1.0)

        // On photographie aussi vite que possible pendant une dizaine de
        // passages. Une image qui n'est ni l'une ni l'autre consigne est un
        // mélange : deux textes lisibles en même temps.
        var vuesSurface = 0, vuesPlante = 0, melanges = 0, images = 0
        let fin = Date().addingTimeInterval(12)
        while Date() < fin {
            let image = try bande(XCUIScreen.main.screenshot(), dans: app)
            images += 1
            let versSurface = ecart(image, surface), versPlante = ecart(image, plante)
            if versSurface <= seuilMelange {
                vuesSurface += 1
            } else if versPlante <= seuilMelange {
                vuesPlante += 1
            } else {
                melanges += 1
                if let sortie, melanges <= 3 {
                    try png(image).write(to: sortie.appendingPathComponent("passage-melange-\(melanges).png"))
                }
            }
        }
        XCTAssertGreaterThan(vuesSurface, 3, "la consigne de surface n'a pas été vue (\(images) images)")
        XCTAssertGreaterThan(vuesPlante, 3, "la consigne de plante visée n'a pas été vue (\(images) images)")
        XCTAssertEqual(melanges, 0,
                       "\(melanges) image(s) sur \(images) montrent deux textes à la fois pendant le passage")
    }

    /// Nombre de pixels différents au-delà duquel une image n'est plus « la
    /// même consigne ». Deux rendus de la même consigne sont identiques au
    /// pixel près ; un fondu enchaîné en change plusieurs centaines.
    private let seuilMelange = 40

    @MainActor
    private func lancer(_ ecran: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-mockGarden", "-mockScreen", "ra-consigne-\(ecran)",
            "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"
        ]
        app.launch()
        return app
    }

    @MainActor
    private func bandeAuRepos(_ ecran: String) throws -> CGImage {
        let app = lancer(ecran)
        defer { app.terminate() }
        let capsule = app.descendants(matching: .any).matching(identifier: "ar.reticleHint").firstMatch
        XCTAssertTrue(capsule.waitForExistence(timeout: 30), "\(ecran) : aucune consigne")
        Thread.sleep(forTimeInterval: 1.5)
        return try bande(XCUIScreen.main.screenshot(), dans: app)
    }

    /// La bande d'écran où vit la capsule : toute la largeur, autour du point
    /// situé 78 points sous le centre.
    @MainActor
    private func bande(_ capture: XCUIScreenshot, dans app: XCUIApplication) throws -> CGImage {
        let image = try XCTUnwrap(capture.image.cgImage)
        let echelle = CGFloat(image.width) / app.frame.width
        let centre = app.frame.height / 2 + 78
        let zone = CGRect(x: 0, y: (centre - 34) * echelle, width: CGFloat(image.width), height: 68 * echelle)
        return try XCTUnwrap(image.cropping(to: zone.integral))
    }

    /// Nombre de pixels nettement différents entre deux bandes.
    private func ecart(_ a: CGImage, _ b: CGImage) -> Int {
        guard a.width == b.width, a.height == b.height else { return Int.max }
        let pa = octets(a), pb = octets(b)
        var differents = 0
        var i = 0
        while i < pa.count {
            if abs(Int(pa[i]) - Int(pb[i])) > 48 || abs(Int(pa[i + 1]) - Int(pb[i + 1])) > 48
                || abs(Int(pa[i + 2]) - Int(pb[i + 2])) > 48 {
                differents += 1
            }
            i += 4
        }
        return differents
    }

    private func octets(_ image: CGImage) -> [UInt8] {
        var donnees = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let contexte = CGContext(
            data: &donnees, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        contexte?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return donnees
    }

    private func png(_ image: CGImage) throws -> Data {
        try XCTUnwrap(UIImage(cgImage: image).pngData())
    }
}
