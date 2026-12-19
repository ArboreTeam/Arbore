import XCTest
@testable import ArboreUi

/// Friction 38 : « 1.64 m² » dans une app en français. Les mesures montrées
/// suivent la langue de l'app, pas un point fixe.
final class MeasureFormatTests: XCTestCase {

    private let fr = Locale(identifier: "fr")
    private let de = Locale(identifier: "de")
    private let en = Locale(identifier: "en")

    func testEnFrancaisLaVirguleSepareLesDecimales() {
        XCTAssertEqual(MeasureFormat.squareMeters(1.64, locale: fr), "1,64 m²")
        XCTAssertEqual(MeasureFormat.meters(5.9, locale: fr), "5,90 m")
        XCTAssertEqual(MeasureFormat.centimeters(12.34, locale: fr), "12,3 cm")
        XCTAssertEqual(MeasureFormat.liters(3.26, locale: fr), "3,3 L")
    }

    func testEnAllemandAussi() {
        XCTAssertEqual(MeasureFormat.squareMeters(1.64, locale: de), "1,64 m²")
    }

    func testEnAnglaisLePointReste() {
        XCTAssertEqual(MeasureFormat.squareMeters(1.64, locale: en), "1.64 m²")
        XCTAssertEqual(MeasureFormat.meters(5.9, locale: en), "5.90 m")
    }

    func testLesGrandesSurfacesNeSontPasGroupees() {
        // Un séparateur de milliers rendrait la hauteur saisie illisible au
        // retour dans le champ, qui ne remplace que la virgule.
        XCTAssertEqual(MeasureFormat.squareMeters(1234.5, locale: fr), "1234,50 m²")
        XCTAssertEqual(MeasureFormat.squareMeters(1234.5, locale: en), "1234.50 m²")
    }

    func testLaHauteurAfficheeSeRelitTelleQuelle() {
        let texte = MeasureFormat.decimal(2.5, digits: 2, locale: fr)
        XCTAssertEqual(Double(texte.replacingOccurrences(of: ",", with: ".")), 2.5)
    }
}
