import XCTest
import FirebaseAuth
@testable import ArboreUi

// GuestLinkingTests.swift — F17 : l'inscription d'un invité est rattachée à sa
// session au lieu d'en créer une autre.
//
// Aucun appel Firebase : `GuestLinking` passe par le protocole
// `GuestLinkingSession`, ici remplacé par un faux qui journalise ses appels.

private final class FakeSession: GuestLinkingSession {
    var isAnonymous: Bool
    var linkResult: Result<String, Error> = .success("uid-invite")
    var refreshError: Error?
    private(set) var events: [String] = []

    init(isAnonymous: Bool) { self.isAnonymous = isAnonymous }

    func link(with credential: AuthCredential) async throws -> String {
        events.append("link")
        return try linkResult.get()
    }

    func refreshIDToken() async throws {
        events.append("refresh")
        if let refreshError { throw refreshError }
    }

    func record(_ event: String) { events.append(event) }
}

final class GuestLinkingTests: XCTestCase {

    private var credential: AuthCredential {
        EmailAuthProvider.credential(withEmail: "invite@example.com", password: "motdepasse-test")
    }

    private func authError(_ code: AuthErrorCode) -> NSError {
        NSError(domain: AuthErrorDomain, code: code.rawValue)
    }

    // MARK: - Lier ou connecter normalement

    func testAnonymousSessionTakesTheLinkPath() async {
        let session = FakeSession(isAnonymous: true)
        let outcome = await GuestLinking.attempt(credential: credential, session: session)
        guard case .linked(let uid, let refreshed) = outcome else {
            return XCTFail("une session anonyme doit être liée, obtenu \(outcome)")
        }
        XCTAssertEqual(uid, "uid-invite", "l'uid de la session est conservé")
        XCTAssertTrue(refreshed)
        XCTAssertEqual(session.events, ["link", "refresh"])
    }

    func testNonAnonymousSessionTakesTheNormalPath() async {
        let session = FakeSession(isAnonymous: false)
        let outcome = await GuestLinking.attempt(credential: credential, session: session)
        guard case .notGuest = outcome else {
            return XCTFail("hors invité, on ne lie rien, obtenu \(outcome)")
        }
        XCTAssertTrue(session.events.isEmpty, "ni lien ni renouvellement hors session invité")
    }

    // MARK: - Jeton

    /// Le backend refuse les jetons anonymes : le renouvellement doit précéder
    /// toute requête (profil, consentements). On rejoue l'ordre de l'appelant.
    func testTokenIsRefreshedAfterLinkAndBeforeProfileCreation() async {
        let session = FakeSession(isAnonymous: true)
        let outcome = await GuestLinking.attempt(credential: credential, session: session)
        if case .linked = outcome {
            session.record("POST /users")
            session.record("POST /consents")
        }
        XCTAssertEqual(session.events, ["link", "refresh", "POST /users", "POST /consents"])
    }

    func testRefreshFailureKeepsTheLink() async {
        let session = FakeSession(isAnonymous: true)
        session.refreshError = NSError(domain: "test", code: 1)
        let outcome = await GuestLinking.attempt(credential: credential, session: session)
        guard case .linked(_, let refreshed) = outcome else {
            return XCTFail("le lien est acquis même si le jeton n'a pas pu être renouvelé")
        }
        XCTAssertFalse(refreshed)
    }

    // MARK: - Compte existant

    func testCredentialAlreadyInUseIsReportedWithoutMerging() async {
        let session = FakeSession(isAnonymous: true)
        session.linkResult = .failure(authError(.credentialAlreadyInUse))
        let outcome = await GuestLinking.attempt(credential: credential, session: session)
        XCTAssertTrue(outcome.isAlreadyInUse)
        XCTAssertEqual(session.events, ["link"], "pas de renouvellement : rien n'a été lié")
    }

    func testEmailAlreadyInUseIsReported() async {
        let session = FakeSession(isAnonymous: true)
        session.linkResult = .failure(authError(.emailAlreadyInUse))
        let outcome = await GuestLinking.attempt(credential: credential, session: session)
        XCTAssertTrue(outcome.isAlreadyInUse)
    }

    func testOtherErrorsAreFailuresNotConflicts() async {
        let session = FakeSession(isAnonymous: true)
        session.linkResult = .failure(authError(.weakPassword))
        let outcome = await GuestLinking.attempt(credential: credential, session: session)
        guard case .failed = outcome else { return XCTFail("obtenu \(outcome)") }
        XCTAssertFalse(outcome.isAlreadyInUse)
    }

    func testErrorsOutsideTheAuthDomainAreNotConflicts() {
        let foreign = NSError(domain: "autre", code: AuthErrorCode.emailAlreadyInUse.rawValue)
        XCTAssertFalse(GuestLinking.isAlreadyInUse(foreign))
    }

    func testProviderAlreadyLinkedIsNotAConflict() {
        XCTAssertFalse(GuestLinking.isAlreadyInUse(authError(.providerAlreadyLinked)))
    }

    // MARK: - Données locales

    /// Lier ne purge rien : attributions, consentements et fichiers de scène
    /// restent tels quels, l'uid ne change pas.
    func testLinkingDoesNotPurgeLocalData() async throws {
        let id = "f17-garden-under-test"
        LocalDataOwnership.claim(id, uid: "uid-invite")
        UserDefaults.standard.set(true, forKey: "privacy_sonde_liaison")
        let scene = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("scene_\(id).json")
        try Data("{}".utf8).write(to: scene)
        defer {
            LocalDataOwnership.forget(id)
            UserDefaults.standard.removeObject(forKey: "privacy_sonde_liaison")
            try? FileManager.default.removeItem(at: scene)
        }

        let session = FakeSession(isAnonymous: true)
        let outcome = await GuestLinking.attempt(credential: credential, session: session)
        guard case .linked(let uid, _) = outcome else { return XCTFail("lien attendu") }

        XCTAssertEqual(LocalDataOwnership.owner(of: id), uid, "l'attribution suit l'uid inchangé")
        XCTAssertTrue(UserDefaults.standard.bool(forKey: "privacy_sonde_liaison"), "consentements locaux conservés")
        XCTAssertTrue(FileManager.default.fileExists(atPath: scene.path), "la scène locale n'est pas supprimée")
    }

    /// La déconnexion explicite d'un invité, elle, garde son comportement :
    /// consentements effacés, scènes conservées.
    func testExplicitGuestLogoutStillClearsConsentsButKeepsScenes() throws {
        let id = "f17-logout-scene"
        let scene = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("scene_\(id).json")
        try Data("{}".utf8).write(to: scene)
        UserDefaults.standard.set(true, forKey: "privacy_sonde_liaison")
        defer {
            UserDefaults.standard.removeObject(forKey: "privacy_sonde_liaison")
            try? FileManager.default.removeItem(at: scene)
        }

        LocalDataOwnership.clearConsentStateOnLogout()

        XCTAssertNil(UserDefaults.standard.object(forKey: "privacy_sonde_liaison"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: scene.path))
    }

    // MARK: - Textes

    func testNewStringsExistInAllLanguages() {
        let cles = ["GUEST_LINK_CONFLICT_TITLE", "GUEST_LINK_CONFLICT_MESSAGE", "GUEST_LINK_CONFLICT_CONTINUE",
                    "GUEST_LINK_SIGNUP_HINT", "GUEST_LINK_PROFILE_HINT", "CHATBOT_RENAME_ACTION"]
        for langue in ["fr", "en", "es", "de"] {
            guard let chemin = Bundle.main.path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: langue),
                  let table = NSDictionary(contentsOfFile: chemin) as? [String: String] else {
                XCTFail("table \(langue) introuvable"); continue
            }
            for cle in cles {
                XCTAssertFalse((table[cle] ?? "").isEmpty, "\(cle) manque en \(langue)")
            }
            let sousTitre = table["AUTH_CONTINUE_AS_GUEST_SUBTITLE"] ?? ""
            XCTAssertFalse(sousTitre.contains("—"), "pas de tiret long (\(langue))")
        }
    }

    func testConflictWarningMentionsThatGardensAreNotTransferred() {
        guard let chemin = Bundle.main.path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: "fr"),
              let table = NSDictionary(contentsOfFile: chemin) as? [String: String] else {
            return XCTFail("table fr introuvable")
        }
        XCTAssertTrue((table["GUEST_LINK_CONFLICT_MESSAGE"] ?? "").contains("transférés"))
        XCTAssertFalse((table["AUTH_CONTINUE_AS_GUEST_SUBTITLE"] ?? "").contains("ne seront pas sauvegardés"))
    }
    // MARK: - Le Profil apprend la liaison tout de suite

    /// Après `link(with:)`, l'uid ne change pas et `addStateDidChangeListener`
    /// ne se déclenche pas : sans signal explicite, le Profil gardait
    /// « Créer un compte » affiché.
    @MainActor
    func testSuccessfulLinkFlipsGuestStateImmediately() async {
        let state = GuestSessionState(read: { true })
        XCTAssertTrue(state.isGuest)
        let session = FakeSession(isAnonymous: true)

        let outcome = await GuestLinking.attempt(
            credential: credential, session: session, onLinked: { state.markLinked() }
        )

        guard case .linked = outcome else { return XCTFail("liaison attendue, obtenu \(outcome)") }
        XCTAssertFalse(state.isGuest, "l'état invité doit tomber dès le lien acquis")
    }

    /// Même si le renouvellement du jeton échoue, le lien est acquis : l'état
    /// invité doit tomber quand même.
    @MainActor
    func testGuestStateFlipsEvenWhenTokenRefreshFails() async {
        let state = GuestSessionState(read: { true })
        let session = FakeSession(isAnonymous: true)
        session.refreshError = NSError(domain: "test", code: 1)

        _ = await GuestLinking.attempt(
            credential: credential, session: session, onLinked: { state.markLinked() }
        )

        XCTAssertFalse(state.isGuest)
    }

    @MainActor
    func testConflictOrFailureKeepsGuestState() async {
        for error in [authError(.credentialAlreadyInUse), NSError(domain: "réseau", code: -1009)] {
            let state = GuestSessionState(read: { true })
            let session = FakeSession(isAnonymous: true)
            session.linkResult = .failure(error)

            _ = await GuestLinking.attempt(
                credential: credential, session: session, onLinked: { state.markLinked() }
            )

            XCTAssertTrue(state.isGuest, "sans lien, la session reste invitée (\(error))")
        }
    }

    /// Déconnexion puis nouvelle session invité : `refresh()` relit la session.
    @MainActor
    func testRefreshFollowsTheSession() {
        var anonyme = false
        let state = GuestSessionState(read: { anonyme })
        XCTAssertFalse(state.isGuest)
        anonyme = true
        state.refresh()
        XCTAssertTrue(state.isGuest)
        state.markLinked()
        XCTAssertFalse(state.isGuest)
    }
}
