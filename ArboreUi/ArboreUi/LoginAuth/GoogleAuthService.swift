import SwiftUI
import FirebaseAuth
import GoogleSignIn
import GoogleSignInSwift
import FirebaseCore

class AuthenticationView: ObservableObject {

    @Published var isLoginSuccessed = false
    /// F17 : le compte Google existe déjà. En attente du choix de l'invité.
    @Published var linkConflict: GuestLinkConflict?
    @AppStorage("isLoggedIn") var isLoggedIn = false

    // Returns the topmost visible UIViewController that is not being dismissed,
    // so GIDSignIn never tries to present on a transitioning controller.
    private func topVisibleViewController() -> UIViewController? {
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene
        else { return nil }
        // Prefer the key window, fall back to the first available window.
        let window = windowScene.windows.first(where: { $0.isKeyWindow }) ?? windowScene.windows.first
        guard let rootVC = window?.rootViewController else { return nil }
        var top = rootVC
        while let presented = top.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }

    func signInWithGoogle() {
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            print("❌ Missing Firebase client ID.")
            return
        }

        let config = GIDConfiguration(clientID: clientID)
        GIDSignIn.sharedInstance.configuration = config

        guard let rootViewController = topVisibleViewController() else {
            print("❌ Unable to get root view controller.")
            return
        }

        GIDSignIn.sharedInstance.signIn(withPresenting: rootViewController) { signInResult, error in
            if let error = error {
                print("❌ Google Sign-In Error:", error.localizedDescription)
                return
            }

            guard let result = signInResult else {
                print("❌ Google Sign-In result is nil.")
                return
            }

            let idToken = result.user.idToken?.tokenString
            let accessToken = result.user.accessToken.tokenString
            // Après un `link(with:)`, le displayName Firebase est encore vide :
            // le nom vient du profil Google, sinon il serait perdu pour le
            // backend (constaté sur dev le 18/12).
            let googleName = result.user.profile?.name

            guard let idToken = idToken else {
                print("❌ Missing idToken.")
                return
            }

            let credential = GoogleAuthProvider.credential(
                withIDToken: idToken,
                accessToken: accessToken
            )

            // F17 : depuis une session invité, on rattache Google à cette session
            // (même uid, mêmes jardins), jeton renouvelé avant le backend.
            Task { @MainActor in
                switch await GuestLinking.attempt(credential: credential) {
                case .notGuest:
                    self.signInToFirebase(with: credential, providerName: googleName, switchedFromGuest: false)
                case .linked:
                    guard let user = Auth.auth().currentUser else { return }
                    self.finishSignIn(user: user, providerName: googleName, switchedFromGuest: false)
                case .alreadyInUse(let updated):
                    self.linkConflict = GuestLinkConflict { [weak self] in
                        // Aucune fusion : session invité fermée, puis connexion
                        // au compte existant.
                        GuestSession.leaveGuestSession()
                        self?.signInToFirebase(with: updated ?? credential, providerName: googleName, switchedFromGuest: true)
                    }
                case .failed(let error):
                    print("❌ Firebase link Error:", error.localizedDescription)
                }
            }
        }
    }

    private func signInToFirebase(with credential: AuthCredential, providerName: String?, switchedFromGuest: Bool) {
        Auth.auth().signIn(with: credential) { authResult, error in
            if let error = error {
                print("❌ Firebase Auth Error:", error.localizedDescription)
                if switchedFromGuest { UserDefaults.standard.set(false, forKey: "isLoggedIn") }
                return
            }

            guard let user = authResult?.user else {
                print("❌ Firebase user is nil")
                return
            }

            DispatchQueue.main.async {
                self.finishSignIn(user: user, providerName: providerName, switchedFromGuest: switchedFromGuest)
            }
        }
    }

    private func finishSignIn(user: FirebaseAuth.User, providerName: String?, switchedFromGuest: Bool) {
        let name = AccountIdentity.resolvedName(providerName: providerName, currentDisplayName: user.displayName)
        let email = user.email ?? ""
        AccountIdentity.commitDisplayNameIfMissing(name, for: user) {
            saveUserToBackendIfNeeded(uid: user.uid, email: email, name: name, createdAt: Date())
        }

        #if DEBUG
        // Jamais l'e-mail dans la console, même en Debug (CodeQL swift/cleartext-logging).
        print("✅ Google user signed in")
        #endif

        isLoginSuccessed = true
        isLoggedIn = true
        if switchedFromGuest { GuestSession.restartMainInterface() }
    }

    func reauthenticateWithGoogle(completion: @escaping (Bool) -> Void) {
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            print("❌ Missing Firebase client ID.")
            completion(false)
            return
        }

        let config = GIDConfiguration(clientID: clientID)
        GIDSignIn.sharedInstance.configuration = config

        guard let rootViewController = topVisibleViewController() else {
            print("❌ Unable to get root view controller.")
            completion(false)
            return
        }

        GIDSignIn.sharedInstance.signIn(withPresenting: rootViewController) { result, error in
            if let error = error {
                print("❌ Google Sign-In error: \(error.localizedDescription)")
                completion(false)
                return
            }

            guard let result = result else {
                print("❌ Sign-in result is nil")
                completion(false)
                return
            }

            guard let idToken = result.user.idToken?.tokenString else {
                print("❌ Missing idToken.")
                completion(false)
                return
            }
            let accessToken = result.user.accessToken.tokenString

            let credential = GoogleAuthProvider.credential(withIDToken: idToken, accessToken: accessToken)

            Auth.auth().currentUser?.reauthenticate(with: credential) { _, error in
                if let error = error {
                    print("❌ Firebase reauth error: \(error.localizedDescription)")
                    completion(false)
                } else {
                    completion(true)
                }
            }
        }
    }

    func logout() async throws {
        GIDSignIn.sharedInstance.signOut()
        try Auth.auth().signOut()
        await MainActor.run {
            self.isLoggedIn = false
        }
    }
}
