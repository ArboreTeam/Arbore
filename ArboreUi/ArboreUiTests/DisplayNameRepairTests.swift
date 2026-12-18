import XCTest
@testable import ArboreUi

// DisplayNameRepairTests.swift — jusqu'à la 1.1.1 (2), l'inscription par e-mail
// n'écrivait jamais le nom dans Firebase : le Profil affichait « User » alors
// que le backend avait le nom. Au chargement du Profil, on le recopie, sans
// jamais écraser un nom existant. Aucun appel Firebase ni réseau ici.

private final class FakeRepairSource: DisplayNameRepairSource {
    var account: (uid: String, displayName: String?, isAnonymous: Bool)?
    var backend: String?
    var backendError: Error?
    private(set) var backendCalls = 0
    private(set) var committed: [String] = []

    init(displayName: String?, isAnonymous: Bool = false, backend: String?) {
        account = ("uid-test", displayName, isAnonymous)
        self.backend = backend
    }

    func currentAccount() -> (uid: String, displayName: String?, isAnonymous: Bool)? { account }

    func backendName(uid: String) async throws -> String? {
        backendCalls += 1
        if let backendError { throw backendError }
        return backend
    }

    func commitDisplayName(_ name: String) async { committed.append(name) }
}

final class DisplayNameRepairTests: XCTestCase {

    /// Le cas du compte de test : Firebase sans nom, backend avec le nom saisi.
    func testBackendNameIsCopiedWhenFirebaseHasNone() async {
        let source = FakeRepairSource(displayName: nil, backend: "  Camille Martin ")

        let copied = await DisplayNameRepair.repairIfNeeded(using: source)

        XCTAssertEqual(copied, "Camille Martin")
        XCTAssertEqual(source.committed, ["Camille Martin"])
    }

    func testBlankFirebaseNameCountsAsMissing() async {
        let source = FakeRepairSource(displayName: "   ", backend: "Camille Martin")

        await DisplayNameRepair.repairIfNeeded(using: source)

        XCTAssertEqual(source.committed, ["Camille Martin"])
    }

    /// Jamais par-dessus un nom existant, et pas même d'appel réseau.
    func testExistingFirebaseNameIsNeverOverwritten() async {
        let source = FakeRepairSource(displayName: "Camille M.", backend: "Camille Martin")

        let copied = await DisplayNameRepair.repairIfNeeded(using: source)

        XCTAssertNil(copied)
        XCTAssertEqual(source.backendCalls, 0)
        XCTAssertTrue(source.committed.isEmpty)
    }

    /// Une session invité n'a pas de profil backend (`403 ACCOUNT_REQUIRED`).
    func testGuestSessionIsLeftAlone() async {
        let source = FakeRepairSource(displayName: nil, isAnonymous: true, backend: "Camille Martin")

        await DisplayNameRepair.repairIfNeeded(using: source)

        XCTAssertEqual(source.backendCalls, 0)
        XCTAssertTrue(source.committed.isEmpty)
    }

    func testNothingIsWrittenWithoutABackendName() async {
        for backend in [nil, "", "   "] as [String?] {
            let source = FakeRepairSource(displayName: nil, backend: backend)
            await DisplayNameRepair.repairIfNeeded(using: source)
            XCTAssertTrue(source.committed.isEmpty, "backend = \(String(describing: backend))")
        }
    }

    func testBackendErrorWritesNothing() async {
        let source = FakeRepairSource(displayName: nil, backend: "Camille Martin")
        source.backendError = NetworkError.serverError("indisponible")

        let copied = await DisplayNameRepair.repairIfNeeded(using: source)

        XCTAssertNil(copied)
        XCTAssertTrue(source.committed.isEmpty)
    }

    func testSignedOutDoesNothing() async {
        let source = FakeRepairSource(displayName: nil, backend: "Camille Martin")
        source.account = nil

        await DisplayNameRepair.repairIfNeeded(using: source)

        XCTAssertEqual(source.backendCalls, 0)
    }

    // MARK: - Nom saisi à l'inscription

    func testSignUpFullNameJoinsTrimmedParts() {
        XCTAssertEqual(AccountIdentity.signUpFullName(first: " Camille ", last: "Martin  "), "Camille Martin")
        XCTAssertEqual(AccountIdentity.signUpFullName(first: "Camille", last: " "), "Camille")
        XCTAssertEqual(AccountIdentity.signUpFullName(first: "", last: ""), "")
    }
}
