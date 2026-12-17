import XCTest
@testable import ArboreUi

// F17 : après un lien par e-mail, le compte n'est pas vérifié et le backend
// répondrait `EMAIL_NOT_VERIFIED` (ce qui déconnecte). Aucun appel backend
// avant la vérification ; ensuite, profil puis consentements, dans cet ordre.

private final class FakeProvisioning: LinkedProfileProvisioning {
    var verified: Bool
    var createError: Error?
    private(set) var calls: [String] = []

    init(verified: Bool) { self.verified = verified }

    func reloadEmailIsVerified() async throws -> Bool {
        calls.append("reload")
        return verified
    }
    func refreshIDToken() async throws { calls.append("refresh") }
    func createProfile(_ profile: PendingLinkedProfile) async throws {
        calls.append("POST /users")
        if let createError { throw createError }
    }
    func recordConsents(uid: String) { calls.append("POST /consents") }

    var backendCalls: [String] { calls.filter { $0.hasPrefix("POST") } }
}

final class LinkedProfileCompletionTests: XCTestCase {

    private let profile = PendingLinkedProfile(uid: "uid-invite", name: "Camille Test")

    override func tearDown() {
        EmailVerificationGate.clear()
        PendingLinkedProfileStore.clear()
        super.tearDown()
    }

    func testNoBackendCallWhileEmailIsNotVerified() async {
        let fake = FakeProvisioning(verified: false)
        EmailVerificationGate.begin(uid: profile.uid)

        let result = await LinkedProfileCompletion.complete(profile, using: fake)

        guard case .notVerified = result else { return XCTFail("obtenu \(result)") }
        XCTAssertEqual(fake.calls, ["reload"], "seul le rechargement local est permis")
        XCTAssertTrue(fake.backendCalls.isEmpty)
        XCTAssertEqual(EmailVerificationGate.pendingUID, profile.uid, "la porte reste fermée")
    }

    func testProfileThenConsentsAfterVerification() async {
        let fake = FakeProvisioning(verified: true)
        EmailVerificationGate.begin(uid: profile.uid)

        let result = await LinkedProfileCompletion.complete(profile, using: fake)

        guard case .completed = result else { return XCTFail("obtenu \(result)") }
        XCTAssertEqual(fake.calls, ["reload", "refresh", "POST /users", "POST /consents"])
        XCTAssertNil(EmailVerificationGate.pendingUID, "la porte s'ouvre à la vérification")
    }

    func testBackendFailureKeepsTheGateClosedAndSkipsConsents() async {
        let fake = FakeProvisioning(verified: true)
        fake.createError = NetworkError.serverError("indisponible")

        let result = await LinkedProfileCompletion.complete(profile, using: fake)

        guard case .failed = result else { return XCTFail("obtenu \(result)") }
        XCTAssertFalse(fake.calls.contains("POST /consents"), "pas de consentements sans profil")
        XCTAssertEqual(EmailVerificationGate.pendingUID, profile.uid)
    }

    func testPendingProfileSurvivesInTheStore() {
        PendingLinkedProfileStore.save(profile)
        XCTAssertEqual(PendingLinkedProfileStore.load(), profile)
        PendingLinkedProfileStore.clear()
        XCTAssertNil(PendingLinkedProfileStore.load())
    }
}
