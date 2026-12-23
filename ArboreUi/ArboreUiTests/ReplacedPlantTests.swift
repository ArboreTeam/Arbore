import XCTest
import simd
@testable import ArboreUi

// ReplacedPlantTests
//
// L'aperçu du replacement d'un jardin rouvert dit en mots l'état et la place de
// chaque plante. Et le catalogue a deux libellés pour son niveau intermédiaire.

final class ReplacedPlantStatusTests: XCTestCase {

    func testSansAlerteLaPlanteEstASaPlace() {
        let etat = ReplacedPlantStatus(wasOutsideNewOutline: false, hasDistortionWarning: false)
        XCTAssertEqual(etat, .inPlace)
        XCTAssertFalse(etat.needsAttention)
    }

    func testUneAlerteDeDeformationDemandeUneVerification() {
        let etat = ReplacedPlantStatus(wasOutsideNewOutline: false, hasDistortionWarning: true)
        XCTAssertEqual(etat, .toCheck)
        XCTAssertTrue(etat.needsAttention)
    }

    func testHorsDuTraceLEmportesurLaDeformation() {
        // Ramenée sur le bord : c'est ce que l'utilisateur doit savoir d'abord.
        XCTAssertEqual(ReplacedPlantStatus(wasOutsideNewOutline: true, hasDistortionWarning: true), .outsideNewOutline)
        XCTAssertEqual(ReplacedPlantStatus(wasOutsideNewOutline: true, hasDistortionWarning: false), .outsideNewOutline)
    }

    func testChaqueEtatASonLibelleTraduit() {
        let libelles = [ReplacedPlantStatus.inPlace, .toCheck, .outsideNewOutline].map(\.label)
        XCTAssertEqual(Set(libelles).count, 3)
        for libelle in libelles { XCTAssertFalse(libelle.hasPrefix("AR_"), libelle) }
    }

    func testAuDessusDUnFantomeLEtiquetteNeDitQueLEtat() {
        // Le fantôme montre déjà de quelle plante il s'agit.
        XCTAssertEqual(ReplacedPlantLabel.text(name: nil, status: .inPlace), ReplacedPlantStatus.inPlace.label)
    }

    func testSurUnRepereSansModeleLEtiquettePorteLeNom() {
        XCTAssertEqual(ReplacedPlantLabel.text(name: "Lavande", status: .toCheck),
                       "Lavande · " + ReplacedPlantStatus.toCheck.label)
    }

    func testChaqueEtatASonSigneEtSaCouleur() {
        // Le signe double le mot, la couleur double le signe.
        let etats: [ReplacedPlantStatus] = [.inPlace, .toCheck, .outsideNewOutline]
        XCTAssertEqual(etats.map(\.glyph), ["✓", "!", "↘"])
        XCTAssertEqual(Set(etats.map(\.tint)).count, 3)
        XCTAssertEqual(ReplacedPlantStatus.inPlace.tint, ArboreDesign.ARGuideStyle.statusInPlace)
    }

    func testUnePlanteResteeDansLeTraceNEstPasDiteHorsTrace() throws {
        // Le drapeau ne se lève que si le replacement a dû ramener la plante
        // sur le bord. Un tracé identique la laisse à l'intérieur.
        let contour: [SIMD3<Float>] = [SIMD3(0, 0, 0), SIMD3(4, 0, 0), SIMD3(4, 0, 4), SIMD3(0, 0, 4)]
        let json: [String: Any] = [
            "plantID": "p1", "plantName": "Lavande", "modelURLString": "lavande.usdz",
            "position": [2.0, 0.0, 2.0], "rotation": [0, 0, 0], "scale": [1, 1, 1],
            "transform": [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 2, 0, 2, 1]
        ]
        let plante = try JSONDecoder().decode(PersistedPlant.self, from: JSONSerialization.data(withJSONObject: json))
        let resultat = GardenMorpher.morph(oldPlants: [plante], oldBoundary: contour, newBoundary: contour)
        let replacee = try XCTUnwrap(resultat.morphedPlants.first)
        XCTAssertFalse(replacee.wasOutsideNewOutline)
        XCTAssertNil(replacee.warning)
        XCTAssertEqual(
            ReplacedPlantStatus(wasOutsideNewOutline: replacee.wasOutsideNewOutline,
                                hasDistortionWarning: replacee.warning != nil),
            .inPlace
        )
    }
}

final class GardenRelativeZoneTests: XCTestCase {

    // Jardin de 4 m sur 4 m centré sur l'origine ; l'utilisateur est devant,
    // côté z positif (vers lui dans le repère d'ARKit), et regarde vers -z.
    private let contour: [SIMD2<Float>] = [SIMD2(-2, -2), SIMD2(2, -2), SIMD2(2, 2), SIMD2(-2, 2)]
    private let utilisateur = SIMD2<Float>(0, 6)

    private func zone(_ x: Float, _ z: Float) -> GardenRelativeZone {
        GardenRelativeZone.zone(of: SIMD2(x, z), outline: contour, viewer: utilisateur)
    }

    func testLeMilieuEstAuCentre() {
        XCTAssertEqual(zone(0, 0), .center)
        XCTAssertEqual(zone(0.3, -0.2), .center)
    }

    func testLoinDeSoiCestAuFond() {
        XCTAssertEqual(zone(0, -1.8), .back)
        XCTAssertEqual(zone(0, 1.8), .front)
    }

    func testGaucheEtDroiteSontCellesDuRegard() {
        XCTAssertEqual(zone(-1.8, 0), .left)
        XCTAssertEqual(zone(1.8, 0), .right)
        XCTAssertEqual(zone(-1.8, -1.8), .backLeft)
        XCTAssertEqual(zone(1.8, 1.8), .frontRight)
    }

    func testVuDeLAutreCoteToutSInverse() {
        // Ce n'est pas une orientation : la même plante change de place selon
        // d'où on la regarde.
        let enFace = SIMD2<Float>(0, -6)
        XCTAssertEqual(GardenRelativeZone.zone(of: SIMD2(-1.8, -1.8), outline: contour, viewer: enFace), .frontRight)
    }

    func testLesNeufPlacesOntUnLibelleDistinct() {
        let libelles = GardenRelativeZone.allCases.map(\.label)
        XCTAssertEqual(Set(libelles).count, 9)
        for libelle in libelles {
            XCTAssertFalse(libelle.hasPrefix("AR_"), libelle)
            XCTAssertEqual(libelle, libelle.lowercased(), "pas de majuscules criées : \(libelle)")
        }
    }

    func testSansContourOnResteAuCentre() {
        XCTAssertEqual(GardenRelativeZone.zone(of: SIMD2(3, 3), outline: [], viewer: utilisateur), .center)
    }
}

final class ReplacementSummaryTests: XCTestCase {

    private func plante(_ id: Int, _ etat: ReplacedPlantStatus) -> ReplacedPlantItem {
        ReplacedPlantItem(id: id, name: "Plante \(id)", status: etat, zone: .center)
    }

    func testLeTitreDonneDeuxComptesDisjoints() {
        // Deux plantes dont une à vérifier : 1 à sa place, 1 à vérifier.
        let titre = ReplacementSummary.title(for: [plante(0, .inPlace), plante(1, .toCheck)])
        XCTAssertEqual(titre, L10n.plural("AR_PLANTS_IN_PLACE_COUNT", 1) + ", " + L10n.plural("AR_PLANTS_TO_CHECK_COUNT", 1))
        XCTAssertTrue(titre.hasPrefix("1 "), titre)
        XCTAssertTrue(titre.contains(", 1 "), titre)
    }

    /// #1000 : deux plantes, toutes deux à vérifier. Le bandeau disait
    /// « 2 plants back in place, 2 to check » pour une liste de deux.
    func testToutesAVerifierLaSommeFaitLeTotal() {
        let titre = ReplacementSummary.title(for: [plante(0, .toCheck), plante(1, .toCheck)])
        XCTAssertTrue(titre.hasPrefix("0 "), titre)
        XCTAssertTrue(titre.contains(", 2 "), titre)
        XCTAssertFalse(titre.contains(L10n.plural("AR_REPLACED_PLANTS_COUNT", 2)), titre)
    }

    func testSansPlanteAVerifierLeTitreNeLeMentionnePas() {
        let titre = ReplacementSummary.title(for: [plante(0, .inPlace), plante(1, .inPlace)])
        XCTAssertFalse(titre.contains(","), titre)
        XCTAssertEqual(ReplacementSummary.subtitle(for: [plante(0, .inPlace)]), L10n.t("AR_REPLACED_ALL_IN_PLACE"))
    }

    func testLeTitreSAccordeEnNombre() {
        let une = ReplacementSummary.title(for: [plante(0, .inPlace)])
        let trois = ReplacementSummary.title(for: [plante(0, .inPlace), plante(1, .inPlace), plante(2, .inPlace)])
        XCTAssertNotEqual(une.dropFirst(), trois.dropFirst())
        XCTAssertFalse(une.contains("("))
    }

    func testHorsDuTraceCompteParmiLesPlantesAVerifier() {
        let plantes = [plante(0, .outsideNewOutline), plante(1, .toCheck), plante(2, .inPlace)]
        let titre = ReplacementSummary.title(for: plantes)
        XCTAssertTrue(titre.hasPrefix("1 "), titre)
        XCTAssertTrue(titre.contains(", 2 "), titre)
        XCTAssertEqual(ReplacementSummary.subtitle(for: plantes), L10n.t("AR_REPLACED_CHECK_EXPLANATION"))
    }
}

final class PlantSuitabilityLabelTests: XCTestCase {

    private func compatibilite(
        _ niveau: PlantSuitabilityLevel,
        manquantes: [String] = [],
        reserves: [String] = []
    ) -> PlantSuitability {
        PlantSuitability(
            level: niveau, score: 0.6, positiveReasonKeys: [], warningReasonKeys: reserves,
            evaluatedCriteriaCount: 4, missingDataKeys: manquantes
        )
    }

    func testHautEtBasGardentLeurLibelle() {
        XCTAssertEqual(PlantSuitabilityLabel(compatibilite(.suitable)), .suitable)
        XCTAssertEqual(PlantSuitabilityLabel(compatibilite(.unsuitable, reserves: ["X"])), .unsuitable)
    }

    func testNiveauMoyenSansDonneeManquanteEstPlutotAdaptee() {
        XCTAssertEqual(PlantSuitabilityLabel(compatibilite(.needsReview)), .mostlySuitable)
    }

    func testNiveauMoyenAvecDonneeManquanteEstAConfirmer() {
        XCTAssertEqual(PlantSuitabilityLabel(compatibilite(.needsReview, manquantes: ["AR_CATALOG_MISSING_X"])), .toConfirm)
    }

    func testNiveauMoyenAvecReserveEstAConfirmer() {
        XCTAssertEqual(PlantSuitabilityLabel(compatibilite(.needsReview, reserves: ["AR_CATALOG_WARNING_X"])), .toConfirm)
    }

    func testLesQuatreLibellesSontTraduitsEtDistincts() {
        let titres = [PlantSuitabilityLabel.suitable, .mostlySuitable, .toConfirm, .unsuitable].map(\.title)
        XCTAssertEqual(Set(titres).count, 4)
        for titre in titres { XCTAssertFalse(titre.hasPrefix("AR_"), titre) }
    }

    func testLeCalculDuNiveauNEstPasTouche() {
        // Le libellé se déduit du verdict existant : aucune plante ne change
        // de niveau, donc ni de tri ni d'onglet.
        let moyenne = compatibilite(.needsReview)
        XCTAssertEqual(moyenne.level, .needsReview)
        XCTAssertTrue(moyenne.isRecommended)
    }
}
