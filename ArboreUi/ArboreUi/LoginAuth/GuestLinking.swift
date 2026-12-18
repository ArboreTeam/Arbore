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
    ///
    /// `onLinked` est appelé dès que le lien est acquis, avant le renouvellement
    /// du jeton : par défaut il signale à `GuestSessionState` que la session
    /// n'est plus anonyme, et fait relire l'identité du compte
    /// (`AccountIdentityState`), pour que le Profil se mette à jour sans
    /// attendre un nouveau rendu.
    static func attempt(
        credential: AuthCredential,
        session: GuestLinkingSession = FirebaseGuestLinkingSession(),
        onLinked: @MainActor () -> Void = {
            GuestSessionState.shared.markLinked()
            AccountIdentityState.shared.refresh()
        }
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

        await onLinked()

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

// MARK: - E-mail lié mais pas encore vérifié

// Après un lien par e-mail, le compte est NON VÉRIFIÉ. Le backend refuse alors
// presque tout à un compte e-mail non vérifié (`EMAIL_NOT_VERIFIED`, #110) et
// seules `POST /users` et `DELETE /users` y échappent
// (`requiresVerifiedEmail`, ArboreBackend/middleware/firebase_auth.go:256).
// Pire : `NetworkManager.forbiddenError` répond à ce code en DÉCONNECTANT.
//
// Donc, tant que l'e-mail n'est pas vérifié, l'app n'émet AUCUN appel
// authentifié : profil, consentements et tout le reste attendent. Le profil
// (`POST /users`) est mémorisé, puis envoyé à la vérification.

/// Session « en attente de vérification de l'e-mail » : `NetworkManager` refuse
/// d'émettre toute requête authentifiée tant qu'elle est active. Liée à l'uid,
/// elle s'éteint d'elle-même à la déconnexion ou au changement de compte.
enum EmailVerificationGate {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var uid: String?

    static var pendingUID: String? {
        lock.lock(); defer { lock.unlock() }
        return uid
    }

    static var isPending: Bool {
        guard let pending = pendingUID else { return false }
        return pending == Auth.auth().currentUser?.uid
    }

    static func begin(uid newUID: String) {
        lock.lock(); defer { lock.unlock() }
        uid = newUID
    }

    static func clear() {
        lock.lock(); defer { lock.unlock() }
        uid = nil
    }
}

/// Profil à créer côté backend une fois l'e-mail vérifié.
struct PendingLinkedProfile: Codable, Equatable {
    let uid: String
    let name: String
}

protocol LinkedProfileProvisioning {
    /// Recharge l'utilisateur et dit si son e-mail est vérifié.
    func reloadEmailIsVerified() async throws -> Bool
    func refreshIDToken() async throws
    func createProfile(_ profile: PendingLinkedProfile) async throws
    /// Écrit le nom dans le `displayName` Firebase s'il y manque.
    func commitDisplayName(_ name: String) async
    func recordConsents(uid: String)
}

enum LinkedProfileCompletion {
    enum Result {
        case notVerified
        case completed
        case failed(Error)
    }

    /// Tant que l'e-mail n'est pas vérifié : AUCUN appel backend. Ensuite :
    /// jeton renouvelé (il porte `email_verified`), profil, nom Firebase, puis
    /// consentements. Le nom est déjà écrit à la liaison ; on le réécrit ici
    /// (sans jamais écraser un nom existant) au cas où l'app aurait été fermée
    /// entre la liaison et cette écriture.
    static func complete(
        _ profile: PendingLinkedProfile,
        using provisioning: LinkedProfileProvisioning
    ) async -> Result {
        do {
            guard try await provisioning.reloadEmailIsVerified() else { return .notVerified }
        } catch {
            return .failed(error)
        }

        EmailVerificationGate.clear()
        try? await provisioning.refreshIDToken()
        do {
            try await provisioning.createProfile(profile)
        } catch {
            EmailVerificationGate.begin(uid: profile.uid)
            return .failed(error)
        }
        await provisioning.commitDisplayName(profile.name)
        provisioning.recordConsents(uid: profile.uid)
        return .completed
    }
}

struct FirebaseLinkedProfileProvisioning: LinkedProfileProvisioning {
    func reloadEmailIsVerified() async throws -> Bool {
        guard let user = Auth.auth().currentUser else { throw NetworkError.noUser }
        try await user.reload()
        return user.isEmailVerified
    }

    func refreshIDToken() async throws {
        try await FirebaseGuestLinkingSession().refreshIDToken()
    }

    func createProfile(_ profile: PendingLinkedProfile) async throws {
        try await saveUserToBackendThrowing(
            uid: profile.uid,
            email: Auth.auth().currentUser?.email ?? "",
            name: profile.name,
            createdAt: Date()
        )
    }

    func commitDisplayName(_ name: String) async {
        guard let user = Auth.auth().currentUser else { return }
        await AccountIdentity.commitDisplayNameIfMissing(name, for: user)
    }

    func recordConsents(uid: String) {
        recordInitialConsents(uid: uid)
    }
}

/// Mémoire du profil en attente. Persistée pour survivre à un redémarrage de
/// l'app pendant que l'utilisateur lit son e-mail.
enum PendingLinkedProfileStore {
    private static let defaultsKey = "pendingLinkedProfile"

    static func save(_ profile: PendingLinkedProfile) {
        UserDefaults.standard.set(try? JSONEncoder().encode(profile), forKey: defaultsKey)
    }

    static func load() -> PendingLinkedProfile? {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey) else { return nil }
        return try? JSONDecoder().decode(PendingLinkedProfile.self, from: data)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: defaultsKey)
    }

    /// Vrai s'il n'y a rien à faire ou si le profil vient d'être créé ; faux si
    /// l'e-mail n'est pas encore vérifié ou si le backend a échoué (le profil
    /// reste alors en attente).
    @discardableResult
    static func completeIfPending(
        using provisioning: LinkedProfileProvisioning = FirebaseLinkedProfileProvisioning()
    ) async -> Bool {
        guard let pending = load(), pending.uid == Auth.auth().currentUser?.uid else { return true }
        if case .completed = await LinkedProfileCompletion.complete(pending, using: provisioning) {
            clear()
            return true
        }
        return false
    }
}

// MARK: - Reprise de la vérification au lancement

// Le verrou ci-dessus ne vit qu'en mémoire. Si l'app est relancée pendant que
// l'invité converti par e-mail lit son message, il a disparu : le premier appel
// authentifié recevrait `EMAIL_NOT_VERIFIED`, et `NetworkManager` déconnecterait.
// Au lancement, on le réarme donc, et l'écran de vérification est rouvert à la
// place de l'accueil. Rien n'est perdu sans ça (même uid, profil en attente),
// mais la déconnexion surprise l'est pour l'utilisateur.

/// État Firebase utile à la décision, lu une fois. Séparé de `Auth` pour les tests.
struct EmailVerificationSession: Equatable {
    let uid: String
    let providerIDs: [String]
    let isEmailVerified: Bool
    let email: String?

    static func current() -> EmailVerificationSession? {
        guard let user = Auth.auth().currentUser else { return nil }
        return EmailVerificationSession(
            uid: user.uid,
            providerIDs: user.providerData.map(\.providerID),
            isEmailVerified: user.isEmailVerified,
            email: user.email
        )
    }
}

enum EmailVerificationResume {
    /// Identifiant Firebase du fournisseur e-mail et mot de passe.
    static let emailProviderID = "password"

    /// Vrai seulement pour un invité converti par e-mail dont la vérification
    /// n'est pas finie : fournisseur e-mail, e-mail non vérifié, et profil en
    /// attente pour CE compte.
    static func shouldResume(
        session: EmailVerificationSession?,
        pending: PendingLinkedProfile?
    ) -> Bool {
        guard let session, let pending, pending.uid == session.uid else { return false }
        return session.providerIDs.contains(emailProviderID) && !session.isEmailVerified
    }

    /// Réarme le verrou si la vérification est à reprendre, et renvoie l'e-mail
    /// à afficher sur l'écran rouvert ; `nil` s'il n'y a rien à reprendre.
    /// Idempotent : appelé au lancement (`AppDelegate`), puis par l'écran racine.
    @discardableResult
    static func rearmIfNeeded(
        session: EmailVerificationSession? = EmailVerificationSession.current(),
        pending: PendingLinkedProfile? = PendingLinkedProfileStore.load()
    ) -> String? {
        guard let session, shouldResume(session: session, pending: pending) else { return nil }
        EmailVerificationGate.begin(uid: session.uid)
        return session.email ?? ""
    }
}
