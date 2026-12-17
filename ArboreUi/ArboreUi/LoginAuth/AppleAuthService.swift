//
//  AppleAuthService.swift
//  ArboreUi
//
//  Issue #201 — Sign in with Apple. Mirror du `GoogleAuthService.swift`,
//  exposé sous la même surface (`signInWithApple()` + Published
//  `isLoginSuccessed` + `@AppStorage isLoggedIn`) pour que les vues
//  Login/Signup/ModernLogin puissent l'injecter sans changer leur
//  contrat.
//
//  Architecture :
//   - `ASAuthorizationController` est delegate-based, donc cette classe
//     hérite de `NSObject` et conforme les 2 protocoles
//     (`...Delegate` + `...PresentationContextProviding`).
//   - Le nonce est généré localement (random 32-byte string), passé
//     SHA-256 dans la requête Apple, puis raw au moment de l'échange
//     Firebase. Firebase vérifie que le hash dans le id_token Apple
//     correspond bien au raw nonce qu'on envoie (anti-replay).
//   - Apple ne fournit `fullName` + `email` QU'AU PREMIER SIGNUP. À
//     l'occasion on persiste sur Firebase displayName + backend Mongo
//     `users.name`. Aux signins suivants, on trust ce qu'on a déjà.
//   - Si l'user a coché « Hide my email », Apple renvoie un relay
//     address `xxx@privaterelay.appleid.com` — c'est l'email réel
//     côté Firebase + backend, les notifs envoyées dessus sont
//     relayées par Apple.
//

import SwiftUI
import AuthenticationServices
import CryptoKit
import FirebaseAuth

final class AppleAuthService: NSObject, ObservableObject {

    @Published var isLoginSuccessed = false
    /// F17 : l'identifiant Apple appartient déjà à un compte. En attente du
    /// choix de l'invité (avertissement sur ses jardins).
    @Published var linkConflict: GuestLinkConflict?
    @AppStorage("isLoggedIn") var isLoggedIn = false

    private var currentNonce: String?

    /// Démarre le flow Sign in with Apple. Le callback delegate gère
    /// l'enchaînement Firebase → backend → flip de `isLoggedIn`. La
    /// caller (vue SwiftUI) observe `isLoginSuccessed` pour réagir.
    func signInWithApple() {
        let provider = ASAuthorizationAppleIDProvider()
        let request = provider.createRequest()
        configureRequest(request)

        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        controller.performRequests()
    }

    /// Configure une requête SIWA (scopes + nonce SHA-256) et mémorise le nonce
    /// brut pour l'échange Firebase. Appelée par le bouton natif
    /// `SignInWithAppleButton` (`onRequest`) ET par `signInWithApple()`.
    func configureRequest(_ request: ASAuthorizationAppleIDRequest) {
        let nonce = randomNonceString()
        currentNonce = nonce
        request.requestedScopes = [.fullName, .email]
        request.nonce = sha256(nonce)
    }

    /// Traite une autorisation SIWA réussie : échange Firebase → backend →
    /// forward de l'authorization_code (#210) → flip `isLoggedIn`. Partagé par
    /// le bouton natif (`onCompletion`) et le delegate `ASAuthorizationController`.
    func handleAuthorization(_ authorization: ASAuthorization) {
        guard let appleCredential = authorization.credential as? ASAuthorizationAppleIDCredential else {
            print("❌ Apple Sign-In: credential is not an AppleIDCredential")
            return
        }
        guard let nonce = currentNonce else {
            // Programmer error : configureRequest n'a pas été appelée avant le
            // callback. Crash en debug, log en release.
            assertionFailure("Apple Sign-In callback without a prior request — nonce missing.")
            return
        }
        guard let identityTokenData = appleCredential.identityToken,
              let idTokenString = String(data: identityTokenData, encoding: .utf8) else {
            print("❌ Apple Sign-In: identityToken missing or not UTF-8")
            return
        }

        // #210 — authorization_code (à usage unique) pour la révocation Apple à
        // la suppression du compte. Forwardé au backend après le signin Firebase.
        let authorizationCode = appleCredential.authorizationCode
            .flatMap { String(data: $0, encoding: .utf8) }

        // Capture du nom (premier signup uniquement, sinon nil).
        let firstName = appleCredential.fullName?.givenName ?? ""
        let lastName = appleCredential.fullName?.familyName ?? ""
        let fullName = [firstName, lastName].filter { !$0.isEmpty }.joined(separator: " ")
        let appleEmail = appleCredential.email ?? ""

        let credential = OAuthProvider.appleCredential(
            withIDToken: idTokenString,
            rawNonce: nonce,
            fullName: appleCredential.fullName
        )

        // F17 : depuis une session invité, on rattache Apple à cette session
        // (même uid, mêmes jardins). Le jeton est renouvelé avant toute requête
        // backend, qui refuse les jetons anonymes.
        Task { [weak self] in
            switch await GuestLinking.attempt(credential: credential) {
            case .notGuest:
                self?.signInToFirebase(
                    with: credential, fullName: fullName, appleEmail: appleEmail,
                    authorizationCode: authorizationCode, switchedFromGuest: false
                )
            case .linked:
                guard let user = Auth.auth().currentUser else { return }
                self?.finishSignIn(
                    user: user, fullName: fullName, appleEmail: appleEmail,
                    authorizationCode: authorizationCode, switchedFromGuest: false
                )
            case .alreadyInUse(let updated):
                await MainActor.run {
                    self?.linkConflict = GuestLinkConflict {
                        // Aucune fusion : la session invité est fermée, puis
                        // connexion au compte existant. Le credential mis à jour
                        // fourni par Firebase est préféré : celui d'origine est
                        // lié à un nonce déjà consommé par la tentative de lien.
                        GuestSession.leaveGuestSession()
                        self?.signInToFirebase(
                            with: updated ?? credential, fullName: fullName, appleEmail: appleEmail,
                            authorizationCode: authorizationCode, switchedFromGuest: true
                        )
                    }
                }
            case .failed(let error):
                print("❌ Firebase Apple link Error:", error.localizedDescription)
            }
        }
    }

    private func signInToFirebase(
        with credential: AuthCredential,
        fullName: String,
        appleEmail: String,
        authorizationCode: String?,
        switchedFromGuest: Bool
    ) {
        Auth.auth().signIn(with: credential) { [weak self] authResult, error in
            if let error = error {
                print("❌ Firebase Apple Auth Error:", error.localizedDescription)
                if switchedFromGuest { UserDefaults.standard.set(false, forKey: "isLoggedIn") }
                return
            }
            guard let user = authResult?.user else {
                print("❌ Firebase user is nil after Apple sign-in")
                return
            }
            self?.finishSignIn(
                user: user, fullName: fullName, appleEmail: appleEmail,
                authorizationCode: authorizationCode, switchedFromGuest: switchedFromGuest
            )
        }
    }

    /// Suite commune au lien et à la connexion : nom, profil backend, code Apple.
    private func finishSignIn(
        user: FirebaseAuth.User,
        fullName: String,
        appleEmail: String,
        authorizationCode: String?,
        switchedFromGuest: Bool
    ) {
        // Premier signup : Apple a fourni le nom. On le pousse à Firebase
        // displayName (si pas déjà set) ET au backend Mongo. Aux signins
        // suivants, fullName est nil — on trust ce qui existe déjà.
        let resolvedName = fullName.isEmpty
            ? (user.displayName ?? "")
            : fullName
        let resolvedEmail = user.email ?? appleEmail

        let completeBackendSignIn = { [weak self] in
            self?.completeBackendSignIn(
                uid: user.uid,
                email: resolvedEmail,
                name: resolvedName,
                authorizationCode: authorizationCode,
                switchedFromGuest: switchedFromGuest
            )
        }

        if !fullName.isEmpty,
           (user.displayName ?? "").isEmpty {
            let change = user.createProfileChangeRequest()
            change.displayName = fullName
            change.commitChanges { commitError in
                if let commitError = commitError {
                    print("⚠️ Failed to commit Firebase displayName for Apple user:", commitError.localizedDescription)
                }
                completeBackendSignIn()
            }
        } else {
            completeBackendSignIn()
        }
    }

    /// Termine le login seulement lorsque le profil backend existe et que le
    /// code Apple a été stocké. Cet ordre est indispensable : sans lui, les
    /// deux requêtes partaient en parallèle et `/apple-link` pouvait arriver
    /// avant la création du profil Mongo, rendant la révocation impossible lors
    /// de la suppression du compte.
    private func completeBackendSignIn(
        uid: String,
        email: String,
        name: String,
        authorizationCode: String?,
        switchedFromGuest: Bool
    ) {
        Task { [weak self] in
            do {
                guard let authorizationCode, !authorizationCode.isEmpty else {
                    throw NetworkError.serverError("Apple authorization code missing")
                }

                try await ensureUserInBackend(
                    uid: uid,
                    email: email,
                    name: name,
                    createdAt: Date()
                )
                try await linkAppleAccountWithBackend(authorizationCode: authorizationCode)

                #if DEBUG
                print("✅ Apple user signed in:", email.isEmpty ? "unknown" : email)
                #endif

                await self?.setLoginState(success: true)
                if switchedFromGuest { await MainActor.run { GuestSession.restartMainInterface() } }
            } catch {
                // Ne pas ouvrir une session locale partiellement provisionnée :
                // elle ne pourrait pas être supprimée proprement ensuite.
                try? Auth.auth().signOut()
                await self?.setLoginState(success: false)
                if switchedFromGuest { await MainActor.run { UserDefaults.standard.set(false, forKey: "isLoggedIn") } }
                print("❌ Apple Sign-In backend provisioning failed:", error.localizedDescription)
            }
        }
    }

    @MainActor
    private func setLoginState(success: Bool) {
        isLoginSuccessed = success
        isLoggedIn = success
    }

    /// Traite une erreur SIWA. L'annulation utilisateur (code 1001) est
    /// silencieuse (comportement attendu). Partagé bouton natif + delegate.
    func handleError(_ error: Error) {
        if let asError = error as? ASAuthorizationError, asError.code == .canceled {
            print("ℹ️ Apple Sign-In cancelled by user")
            return
        }
        print("❌ Apple Sign-In Error:", error.localizedDescription)
    }

    /// Déconnexion symétrique du `GoogleAuthService.logout()`. Apple ne
    /// fournit pas d'API « sign out » côté SDK (le credential reste
    /// valide sur l'appareil tant que l'user n'a pas révoqué l'app
    /// depuis Réglages → Apple ID → Mots de passe et sécurité). On se
    /// contente donc de virer Firebase + flip le flag local.
    func logout() async throws {
        try Auth.auth().signOut()
        await MainActor.run {
            self.isLoggedIn = false
            self.isLoginSuccessed = false
        }
    }

    // MARK: - Crypto helpers (Apple sample-code pattern)

    /// 32 caractères pseudo-aléatoires dans le charset URL-safe Apple
    /// recommande. SecRandomCopyBytes (CSPRNG) — pas d'arc4random.
    private func randomNonceString(length: Int = 32) -> String {
        precondition(length > 0)
        let charset: [Character] = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._")
        var result = ""
        var remaining = length
        while remaining > 0 {
            let randoms: [UInt8] = (0..<16).map { _ in
                var byte: UInt8 = 0
                let status = SecRandomCopyBytes(kSecRandomDefault, 1, &byte)
                if status != errSecSuccess {
                    fatalError("Unable to generate nonce. SecRandomCopyBytes status: \(status)")
                }
                return byte
            }
            for byte in randoms where remaining > 0 {
                if byte < charset.count {
                    result.append(charset[Int(byte)])
                    remaining -= 1
                }
            }
        }
        return result
    }

    private func sha256(_ input: String) -> String {
        let hashed = SHA256.hash(data: Data(input.utf8))
        return hashed.compactMap { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - ASAuthorizationControllerDelegate

extension AppleAuthService: ASAuthorizationControllerDelegate {

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        handleAuthorization(authorization)
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        handleError(error)
    }
}

// MARK: - ASAuthorizationControllerPresentationContextProviding

extension AppleAuthService: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        // Trouver le UIWindow actif pour ancrer la sheet Apple. Sans
        // ça, le système throw une exception au runtime.
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first
        else {
            return ASPresentationAnchor()
        }
        return window
    }
}
