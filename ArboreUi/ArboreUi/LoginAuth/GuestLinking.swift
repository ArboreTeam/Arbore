import FirebaseAuth
import SwiftUI

// GuestLinking.swift — conversion d'une session invité en compte (F17, #391).
//
// Quand un invité crée un compte, on ne ferme pas sa session anonyme : on y
// RATTACHE le nouvel identifiant (`User.link(with:)`). L'uid ne change donc pas,
// et tout ce qui est indexé par lui suit sans migration : les jardins côté
// backend, et côté appareil les fichiers `scene_*.json` / WorldMap avec leurs
// attributions dans `LocalDataOwnership`.
//
// Ce fichier porte la DÉCISION (lier ou connecter normalement) et la
// classification des erreurs Firebase, derrière un protocole pour que les tests
// n'appellent jamais Firebase.

// MARK: - Couture testable

/// La part de Firebase dont `GuestLinking` a besoin.
protocol GuestLinkingSession {
    /// Vrai si la session courante est anonyme.
    var isAnonymous: Bool { get }
    /// Rattache l'identifiant à l'utilisateur courant et renvoie son uid.
    func link(with credential: AuthCredential) async throws -> String
    /// Force le renouvellement de l'ID token de l'utilisateur courant.
    func refreshIDToken() async throws
}

struct FirebaseGuestLinkingSession: GuestLinkingSession {
    var isAnonymous: Bool {
        Auth.auth().currentUser?.isAnonymous == true
    }

    func link(with credential: AuthCredential) async throws -> String {
        guard let user = Auth.auth().currentUser else { throw NetworkError.noUser }
        let result = try await user.link(with: credential)
        return result.user.uid
    }

    func refreshIDToken() async throws {
        guard let user = Auth.auth().currentUser else { throw NetworkError.noUser }
        // `NetworkManager.getFirebaseToken()` lit `currentUser.getIDToken()`, qui
        // sert le jeton mis en cache par le SDK : renouveler ici suffit pour que
        // le prochain appel backend porte un jeton sans fournisseur anonyme.
        _ = try await user.getIDTokenResult(forcingRefresh: true)
    }
}

// MARK: - Résultat

enum GuestLinkOutcome {
    /// La session n'est pas anonyme : le parcours ordinaire s'applique.
    case notGuest
    /// Lié. `tokenRefreshed` est faux si le renouvellement du jeton a échoué ;
    /// le lien, lui, est acquis et ne doit pas être rejoué.
    case linked(uid: String, tokenRefreshed: Bool)
    /// L'identifiant appartient déjà à un compte. Rien n'a été fusionné.
    /// `updatedCredential` est celui que Firebase recommande pour se connecter
    /// ensuite (indispensable pour Apple, dont le jeton est lié à un nonce).
    case alreadyInUse(updatedCredential: AuthCredential?)
    case failed(Error)

    var isAlreadyInUse: Bool {
        if case .alreadyInUse = self { return true }
        return false
    }
}

// MARK: - Décision

enum GuestLinking {

    /// Tente de lier `credential` à la session invité.
    ///
    /// Ordre garanti : lien, PUIS renouvellement du jeton, PUIS retour. L'appelant
    /// n'appelle le backend qu'après, car `RequireAccount` refuse les jetons
    /// anonymes (`403 ACCOUNT_REQUIRED`) et le jeton émis avant le lien porte
    /// encore le fournisseur `anonymous`.
    ///
    /// Ne touche à AUCUNE donnée locale : ni scènes, ni attributions, ni
    /// consentements. L'uid ne bouge pas, il n'y a rien à déplacer.
    static func attempt(
        credential: AuthCredential,
        session: GuestLinkingSession = FirebaseGuestLinkingSession()
    ) async -> GuestLinkOutcome {
        guard session.isAnonymous else { return .notGuest }

        let uid: String
        do {
            uid = try await session.link(with: credential)
        } catch {
            if isAlreadyInUse(error) {
                return .alreadyInUse(updatedCredential: updatedCredential(from: error))
            }
            return .failed(error)
        }

        do {
            try await session.refreshIDToken()
            return .linked(uid: uid, tokenRefreshed: true)
        } catch {
            return .linked(uid: uid, tokenRefreshed: false)
        }
    }

    /// Vrai si l'erreur signifie « cet identifiant a déjà un compte ».
    ///
    /// `.emailAlreadyInUse` pour l'e-mail, `.credentialAlreadyInUse` pour Apple
    /// et Google. `.providerAlreadyLinked` n'en fait pas partie : il dit que CET
    /// utilisateur a déjà ce fournisseur, ce qui n'arrive pas à un invité.
    static func isAlreadyInUse(_ error: Error) -> Bool {
        let ns = error as NSError
        guard ns.domain == AuthErrorDomain, let code = AuthErrorCode(rawValue: ns.code) else {
            return false
        }
        return code == .credentialAlreadyInUse || code == .emailAlreadyInUse
    }

    static func updatedCredential(from error: Error) -> AuthCredential? {
        (error as NSError).userInfo[AuthErrorUserInfoUpdatedCredentialKey] as? AuthCredential
    }
}

// MARK: - Avertissement « compte existant »

/// Conflit en attente de confirmation. `proceed` quitte la session invité puis
/// poursuit la connexion au compte existant, comme avant F17.
struct GuestLinkConflict: Identifiable {
    let id = UUID()
    let proceed: () -> Void
}

private struct GuestLinkConflictAlert: ViewModifier {
    @Binding var conflict: GuestLinkConflict?

    func body(content: Content) -> some View {
        content.alert(
            L10n.t("GUEST_LINK_CONFLICT_TITLE"),
            isPresented: Binding(
                get: { conflict != nil },
                set: { if !$0 { conflict = nil } }
            ),
            presenting: conflict
        ) { pending in
            Button(L10n.t("GUEST_LINK_CONFLICT_CONTINUE"), role: .destructive) {
                conflict = nil
                pending.proceed()
            }
            Button(L10n.t("COMMON_CANCEL"), role: .cancel) { conflict = nil }
        } message: { _ in
            Text(L10n.t("GUEST_LINK_CONFLICT_MESSAGE"))
        }
    }
}

extension View {
    /// Prévient l'invité que ses jardins ne seront pas transférés au compte
    /// existant, et ne continue qu'avec son accord.
    func guestLinkConflictAlert(_ conflict: Binding<GuestLinkConflict?>) -> some View {
        modifier(GuestLinkConflictAlert(conflict: conflict))
    }
}
