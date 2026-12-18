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
    func commitDisplayName(_ name: String) async { calls.append("displayName=\(name)") }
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
        XCTAssertEqual(fake.calls, ["reload"], "seul le rechargement local est permis (ni profil ni nom)")
        XCTAssertTrue(fake.backendCalls.isEmpty)
        XCTAssertEqual(EmailVerificationGate.pendingUID, profile.uid, "la porte reste fermée")
    }

    func testProfileThenConsentsAfterVerification() async {
        let fake = FakeProvisioning(verified: true)
        EmailVerificationGate.begin(uid: profile.uid)

        let result = await LinkedProfileCompletion.complete(profile, using: fake)

        guard case .completed = result else { return XCTFail("obtenu \(result)") }
        XCTAssertEqual(fake.calls, ["reload", "refresh", "POST /users", "displayName=Camille Test", "POST /consents"])
        XCTAssertNil(EmailVerificationGate.pendingUID, "la porte s'ouvre à la vérification")
    }

    func testBackendFailureKeepsTheGateClosedAndSkipsConsents() async {
        let fake = FakeProvisioning(verified: true)
        fake.createError = NetworkError.serverError("indisponible")

        let result = await LinkedProfileCompletion.complete(profile, using: fake)

        guard case .failed = result else { return XCTFail("obtenu \(result)") }
        XCTAssertFalse(fake.calls.contains("POST /consents"), "pas de consentements sans profil")
        XCTAssertFalse(fake.calls.contains { $0.hasPrefix("displayName") }, "le filet n'agit qu'après le profil")
        XCTAssertEqual(EmailVerificationGate.pendingUID, profile.uid)
    }

    func testPendingProfileSurvivesInTheStore() {
        PendingLinkedProfileStore.save(profile)
        XCTAssertEqual(PendingLinkedProfileStore.load(), profile)
        PendingLinkedProfileStore.clear()
        XCTAssertNil(PendingLinkedProfileStore.load())
    }
}

// F17 : reprise après un redémarrage pendant la vérification de l'e-mail. Le
// verrou ne vit qu'en mémoire ; sans réarmement, le premier appel authentifié
// recevrait `EMAIL_NOT_VERIFIED` et déconnecterait.
final class EmailVerificationResumeTests: XCTestCase {

    private let pending = PendingLinkedProfile(uid: "uid-invite", name: "Camille Test")

    private func session(
        uid: String = "uid-invite",
        providers: [String] = ["password"],
        verified: Bool = false
    ) -> EmailVerificationSession {
        EmailVerificationSession(uid: uid, providerIDs: providers, isEmailVerified: verified, email: "camille@example.com")
    }

    override func tearDown() {
        EmailVerificationGate.clear()
        super.tearDown()
    }

    func testUnverifiedEmailLinkWithPendingProfileIsResumed() {
        XCTAssertTrue(EmailVerificationResume.shouldResume(session: session(), pending: pending))
    }

    func testNothingToResumeInOtherCases() {
        let cases: [(String, EmailVerificationSession?, PendingLinkedProfile?)] = [
            ("e-mail déjà vérifié", session(verified: true), pending),
            ("aucun profil en attente", session(), nil),
            ("profil en attente d'un autre compte", session(uid: "autre-uid"), pending),
            ("compte Apple, pas e-mail", session(providers: ["apple.com"]), pending),
            ("aucune session", nil, pending),
        ]
        for (label, current, waiting) in cases {
            XCTAssertFalse(EmailVerificationResume.shouldResume(session: current, pending: waiting), label)
        }
    }

    func testRearmClosesTheGateAndReturnsTheEmailToShow() {
        XCTAssertNil(EmailVerificationGate.pendingUID)

        let email = EmailVerificationResume.rearmIfNeeded(session: session(), pending: pending)

        XCTAssertEqual(email, "camille@example.com")
        XCTAssertEqual(EmailVerificationGate.pendingUID, "uid-invite", "aucun appel authentifié avant la vérification")
    }

    func testRearmLeavesTheGateOpenWhenThereIsNothingToResume() {
        let email = EmailVerificationResume.rearmIfNeeded(session: session(verified: true), pending: pending)

        XCTAssertNil(email)
        XCTAssertNil(EmailVerificationGate.pendingUID)
    }
}
