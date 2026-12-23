import XCTest
@testable import ArboreUi

/// Friction 39 : « 1 plantes », « 7 plante(s) ». Les nombres d'objets passent
/// par le `.stringsdict` de chaque langue : le mot s'accorde, sans « (s) ».
final class PluralStringsTests: XCTestCase {

    private let langues = ["fr", "en", "es", "de"]

    /// Clés à un seul nombre.
    private let clesSimples = [
        "AI_SUGGESTION_SELECTED_COUNT_FORMAT", "AR_SHARE_GALLERY_COUNT_FORMAT",
        "SHOP_REC_USEFUL_FOR_PLANTS_FORMAT", "GARDEN_PROFILE_ZONES_FORMAT",
        "PLANT_COUNT_FORMAT", "SUGGESTION_SUMMARY_COUNT_FORMAT", "AR_TOAST_PLACED_FORMAT"
    ]

    private func bundle(_ langue: String) throws -> Bundle {
        let chemin = try XCTUnwrap(Bundle(for: Self.self).path(forResource: langue, ofType: "lproj")
                                   ?? Bundle.main.path(forResource: langue, ofType: "lproj"))
        return try XCTUnwrap(Bundle(path: chemin))
    }

    private func texte(_ cle: String, _ langue: String, _ args: CVarArg...) throws -> String {
        let format = try bundle(langue).localizedString(forKey: cle, value: "__ABSENTE__", table: nil)
        XCTAssertNotEqual(format, "__ABSENTE__", "\(cle) manque en \(langue)")
        return String(format: format, locale: Locale(identifier: langue), arguments: args)
    }

    func testUnEtPlusieursNeDonnentPasLeMemeMot() throws {
        for langue in langues {
            for cle in clesSimples {
                let un = try texte(cle, langue, 1)
                let trois = try texte(cle, langue, 3)
                XCTAssertTrue(un.contains("1"), "\(cle) \(langue) : \(un)")
                XCTAssertTrue(trois.contains("3"), "\(cle) \(langue) : \(trois)")
                XCTAssertFalse(un.contains("(s)") || un.contains("(n)") || un.contains("(en)") || un.contains("(es)"),
                               "\(cle) \(langue) : \(un)")
                XCTAssertNotEqual(un.replacingOccurrences(of: "1", with: "3"), trois,
                                  "\(cle) \(langue) : le mot ne s'accorde pas (« \(un) » / « \(trois) »)")
            }
        }
    }

    /// #1000 : le compte des plantes à leur place, dans le bandeau du replacement.
    func testPlantesALeurPlace() throws {
        XCTAssertEqual(try texte("AR_PLANTS_IN_PLACE_COUNT", "fr", 1), "1 à sa place")
        XCTAssertEqual(try texte("AR_PLANTS_IN_PLACE_COUNT", "fr", 3), "3 à leur place")
        XCTAssertEqual(try texte("AR_PLANTS_IN_PLACE_COUNT", "en", 3), "3 in place")
        XCTAssertEqual(try texte("AR_PLANTS_IN_PLACE_COUNT", "es", 3), "3 en su sitio")
        XCTAssertEqual(try texte("AR_PLANTS_IN_PLACE_COUNT", "de", 3), "3 an ihrem Platz")
    }

    func testFrancais() throws {
        XCTAssertEqual(try texte("PLANT_COUNT_FORMAT", "fr", 1), "1 plante")
        XCTAssertEqual(try texte("PLANT_COUNT_FORMAT", "fr", 4), "4 plantes")
        XCTAssertEqual(try texte("AI_SUGGESTION_SELECTED_COUNT_FORMAT", "fr", 1), "1 plante sélectionnée")
        XCTAssertEqual(try texte("WATER_REMINDER_ROW_FORMAT", "fr", "Romarin", 1), "Romarin - Arroser dans 1 jour")
        XCTAssertEqual(try texte("WATER_REMINDER_ROW_FORMAT", "fr", "Romarin", 3), "Romarin - Arroser dans 3 jours")
        // Le jour arrive avec son mois depuis A27 (L10n.jourEtMois).
        XCTAssertEqual(try texte("CARE_DAY_ACTIONS_ACCESSIBILITY_FORMAT", "fr", "14 décembre", 2), "14 décembre, 2 actions")
        XCTAssertEqual(try texte("AR_AUTOPLACE_PLACED_FORMAT", "fr", 1, 1), "1 sur 1 plante placée")
        XCTAssertEqual(try texte("AR_AUTOPLACE_PLACED_FORMAT", "fr", 2, 5), "2 sur 5 plantes placées")
        XCTAssertEqual(try texte("AR_TOAST_PLACED_WITH_SKIPPED_FORMAT", "fr", 4, 1),
                       "4 plantes placées (1 sans modèle). Déplace-les à ta guise.")
        XCTAssertEqual(try texte("SHOP_CHECKOUT_SUMMARY_FORMAT", "fr", 1, "12 €"),
                       "Ta liste contient 1 article pour un total estimé de 12 €. Elle reste enregistrée dans ce jardin.")
    }

    func testDeuxNombresDansLesAutresLangues() throws {
        XCTAssertEqual(try texte("WATER_REMINDER_ROW_FORMAT", "en", "Basil", 1), "Basil - Water in 1 day")
        XCTAssertEqual(try texte("WATER_REMINDER_ROW_FORMAT", "de", "Basilikum", 2), "Basilikum - In 2 Tagen gießen")
        XCTAssertEqual(try texte("AR_AUTOPLACE_PLACED_FORMAT", "es", 1, 1), "1 de 1 planta colocada")
        XCTAssertEqual(try texte("SHOP_CHECKOUT_SUMMARY_FORMAT", "en", 3, "$9"),
                       "Your list contains 3 items for an estimated total of $9. It remains saved in this garden.")
    }
}
