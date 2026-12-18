import Combine
import XCTest
import FirebaseAuth
@testable import ArboreUi

// AccountIdentityTests.swift — F17 : après une liaison invité → compte, le nom
// et les initiales doivent suivre tout de suite, et le nom du fournisseur ne
// doit jamais être perdu.
//
// Aucun appel Firebase : l'état lit un instantané fourni par le test, et la
// liaison passe par un faux `GuestLinkingSession`.

private final class LinkingSession: GuestLinkingSession {
    var isAnonymous = true
    var onLink: () -> Void = {}

    func link(with credential: AuthCredential) async throws -> String {
        onLink()
        return "uid-invite"
    }

    func refreshIDToken() async throws {}
}

final class AccountIdentityTests: XCTestCase {

    private let guest = AccountIdentitySnapshot(
        displayName: nil, email: nil, isAnonymous: true, providerIDs: []
    )

    private var credential: AuthCredential {
        EmailAuthProvider.credential(withEmail: "invite@example.com", password: "motdepasse-test")
    }

    // MARK: - Rafraîchissement

    /// Le scénario du retest : lien Apple, puis le nom arrive. Le Profil doit
    /// le voir sans changer de page, donc l'état publie dès le lien.
    @MainActor
    func testLinkRefreshesIdentityImmediately() async {
        var current = guest
        let state = AccountIdentityState(read: { current })
        let session = LinkingSession()
        session.onLink = {
            current = AccountIdentitySnapshot(
                displayName: "Camille Martin", email: "camille@example.com",
                isAnonymous: false, providerIDs: ["apple.com"]
            )
        }

        _ = await GuestLinking.attempt(
            credential: credential, session: session, onLinked: { state.refresh() }
        )

        XCTAssertEqual(state.snapshot.displayName, "Camille Martin")
        XCTAssertEqual(state.snapshot.email, "camille@example.com")
        XCTAssertFalse(state.snapshot.isAnonymous)
        XCTAssertEqual(state.snapshot.providerIDs, ["apple.com"])
        XCTAssertEqual(state.snapshot.nameParts.first, "Camille")
        XCTAssertEqual(state.snapshot.nameParts.last, "Martin")
    }

    /// Le nom est écrit APRÈS le lien (`commitChanges`), et Firebase ne le
    /// signale pas : un second `refresh()` doit le faire apparaître.
    @MainActor
    func testRefreshAfterNameCommitPublishesTheName() {
        var current = AccountIdentitySnapshot(
            displayName: nil, email: "camille@example.com", isAnonymous: false, providerIDs: ["google.com"]
        )
        let state = AccountIdentityState(read: { current })
        XCTAssertNil(state.snapshot.displayName)

        current.displayName = "Camille Martin"
        state.refresh()

        XCTAssertEqual(state.snapshot.displayName, "Camille Martin")
    }

    @MainActor
    func testRefreshDoesNotPublishWhenNothingChanged() {
        let state = AccountIdentityState(read: { self.guest })
        var publications = 0
        let abonnement = state.$snapshot.dropFirst().sink { _ in publications += 1 }
        state.refresh()
        state.refresh()
        abonnement.cancel()
        XCTAssertEqual(publications, 0, "un rafraîchissement sans changement ne doit pas redessiner les vues")
    }

    @MainActor
    func testSignOutClearsIdentity() {
        var current = AccountIdentitySnapshot(
            displayName: "Camille Martin", email: "camille@example.com", isAnonymous: false, providerIDs: ["apple.com"]
        )
        let state = AccountIdentityState(read: { current })
        current = .signedOut
        state.refresh()
        XCTAssertEqual(state.snapshot, .signedOut)
    }

    // MARK: - Nom à enregistrer

    /// Apple ne donne le nom qu'à la première autorisation : il prime.
    func testProviderNameWinsOverCurrentDisplayName() {
        XCTAssertEqual(
            AccountIdentity.resolvedName(providerName: "Camille Martin", currentDisplayName: nil),
            "Camille Martin"
        )
        XCTAssertEqual(
            AccountIdentity.resolvedName(providerName: "  Camille Martin ", currentDisplayName: "Ancien"),
            "Camille Martin"
        )
    }

    /// Aux connexions suivantes, Apple ne renvoie plus rien : on garde Firebase.
    func testEmptyProviderNameKeepsCurrentDisplayName() {
        XCTAssertEqual(
            AccountIdentity.resolvedName(providerName: "", currentDisplayName: "Camille Martin"),
            "Camille Martin"
        )
        XCTAssertEqual(
            AccountIdentity.resolvedName(providerName: nil, currentDisplayName: nil),
            ""
        )
    }

    /// Juste après un `link(with:)` Google, le displayName est vide : le nom du
    /// profil Google doit être écrit, sinon le backend reçoit un nom vide.
    func testDisplayNameIsCommittedOnlyWhenMissing() {
        XCTAssertTrue(AccountIdentity.shouldCommitDisplayName("Camille Martin", currentDisplayName: nil))
        XCTAssertTrue(AccountIdentity.shouldCommitDisplayName("Camille Martin", currentDisplayName: "  "))
        XCTAssertFalse(AccountIdentity.shouldCommitDisplayName("Camille Martin", currentDisplayName: "Camille M."),
                       "ne jamais écraser un nom modifié par l'utilisateur")
        XCTAssertFalse(AccountIdentity.shouldCommitDisplayName("", currentDisplayName: nil))
    }

    // MARK: - Découpage du nom (initiales du Profil)

    func testNameParts() {
        XCTAssertTrue(AccountIdentity.nameParts(displayName: nil) == ("", ""))
        XCTAssertTrue(AccountIdentity.nameParts(displayName: "Camille") == ("Camille", ""))
        XCTAssertTrue(AccountIdentity.nameParts(displayName: "Camille  Martin Durand") == ("Camille", "Martin Durand"))
    }
}
