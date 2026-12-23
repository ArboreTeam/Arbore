import FirebaseAuth
import SwiftUI

// GuestAccess.swift — accès invité (issue #391).
//
// Le backend distingue le rôle `guest` (session Firebase anonyme) du rôle
// `member`. Seul le sous-groupe `account` (`RequireAccount`,
// ArboreBackend/main.go:2682-2683) est fermé aux invités, avec
// `403 ACCOUNT_REQUIRED`, que `NetworkManager` remonte en
// `NetworkError.accountRequired` :
//   - le profil : `POST /users`, `GET /users/:uid`, `PATCH /users/me`,
//     la photo (`/users/:uid/photo`) ;
//   - `POST /users/me/apple-link` ;
//   - les consentements : `POST /consents`, `GET /consents`,
//     `GET /consents/latest`.
//
// Restent OUVERTS aux invités (groupe `protected` seul) : les jardins
// (`/gardens`, #393, main.go:2728 et suivantes), l'assistant `/chat` et
// `/diagnose` (main.go:2743-2744, avec quotas), le catalogue (`/plants`,
// `/pots`, `/models`), `/climate/profile`, et les deux routes du RGPD
// `GET /users/export` (Art. 15) et `DELETE /users` (Art. 17, main.go:2715-2718).
//
// Les jardins d'un invité sont donc bien enregistrés côté serveur, sous son uid
// anonyme. Ce que l'invité ne peut pas faire, c'est tenir un profil ni
// consigner de consentements serveur. Le compte anonyme n'a, lui, aucune
// identité à retrouver : le déconnecter ou attendre sa purge par Firebase (environ
// 30 jours après sa création, même utilisé) fait perdre l'accès à ces jardins. Créer un compte les
// conserve (F17, `GuestLinking.swift`).
//
// Ce fichier regroupe les trois éléments côté client :
//   1. `GuestSession`  — savoir si la session courante est anonyme
//   2. `AccountRequiredAlert` — l'invitation à créer un compte (F17 : elle ouvre
//      l'inscription EN GARDANT la session, voir `GuestLinking.swift`)
//   3. `ContinueAsGuestButton`    — le point d'entrée sur login et inscription

// MARK: - 1. État de la session

enum GuestSession {
    /// Vrai si la session Firebase courante est anonyme.
    ///
    /// L'information est **locale** : le SDK Firebase la porte dans l'objet
    /// utilisateur, aucune route de vérification de rôle n'est nécessaire.
    /// C'est aussi la seule source à utiliser côté client — le backend, lui,
    /// la déduit de `sign_in_provider` dans le token signé, que le client ne
    /// peut pas falsifier.
    static var isGuest: Bool {
        #if DEBUG
        // `-mockInvite` : état invité sans Firebase, pour les tests d'interface.
        if MockGarden.estInvite { return true }
        #endif
        return Auth.auth().currentUser?.isAnonymous == true
    }

    /// Ouvre une session invité.
    ///
    /// Ne pose **aucun** document utilisateur en base et n'enregistre aucun
    /// consentement : un invité n'a pas de profil serveur, et `POST /users`
    /// comme `POST /consents` lui répondraient `403 ACCOUNT_REQUIRED`. Appeler
    /// `saveUserToBackend` ou `recordInitialConsents` ici par symétrie avec le
    /// signup produirait deux 403 à chaque démarrage invité.
    static func signIn(completion: @escaping (Result<Void, Error>) -> Void) {
        Auth.auth().signInAnonymously { _, error in
            DispatchQueue.main.async {
                if let error {
                    completion(.failure(error))
                } else {
                    completion(.success(()))
                }
            }
        }
    }

    /// Ferme la session invité SANS toucher à l'indicateur `isLoggedIn`.
    ///
    /// Sert au repli de F17 : l'invité a confirmé qu'il se connecte à un compte
    /// existant (ses jardins ne lui seront pas transférés) et la connexion suit
    /// aussitôt. Basculer `isLoggedIn` ici démonterait l'écran d'inscription en
    /// plein parcours.
    ///
    /// Aucune donnée locale n'est supprimée : les jardins restent attribués à
    /// l'uid anonyme et sont simplement masqués au compte suivant (#394).
    static func leaveGuestSession() {
        // Même raison qu'à la déconnexion ordinaire (#394) : les bascules
        // `privacy_*` sont locales et survivraient à la session, faisant
        // hériter au compte suivant des choix d'un invité.
        LocalDataOwnership.clearConsentStateOnLogout()
        try? Auth.auth().signOut()
    }

    /// Quitte la session invité pour rejoindre l'écran d'authentification.
    ///
    /// C'est la déconnexion explicite d'un invité, et elle garde son
    /// comportement : la session anonyme est fermée, l'uid est perdu pour
    /// l'utilisateur. Le chemin de CRÉATION de compte n'y passe plus : il lie
    /// l'inscription à la session (`GuestLinking`) et conserve l'uid.
    ///
    /// Les jardins déjà créés restent sur l'appareil : ce sont des fichiers
    /// locaux (`scene_*.json`, WorldMap), indépendants de la session.
    static func exitToAuthentication() {
        leaveGuestSession()
        UserDefaults.standard.set(false, forKey: "isLoggedIn")
    }

    /// Reconstruit l'interface principale après un changement de compte fait
    /// depuis une session invité (repli F17) : l'accueil déjà monté afficherait
    /// sinon les jardins du compte précédent.
    static func restartMainInterface() {
        UserDefaults.standard.set(false, forKey: "isLoggedIn")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            UserDefaults.standard.set(true, forKey: "isLoggedIn")
        }
    }
}

/// L'état invité, OBSERVABLE par les vues.
///
/// `GuestSession.isGuest` est une lecture ponctuelle : une vue qui s'en sert
/// garde la valeur lue à son dernier rendu. Après une liaison F17, le Profil
/// affichait donc encore « Créer un compte » jusqu'au changement d'onglet.
///
/// Deux sources tiennent cet état à jour :
///   - `markLinked()`, appelé par `GuestLinking` juste après un `link(with:)`
///     réussi. C'est la source sûre : la liaison garde le même uid, et
///     `addStateDidChangeListener` ne se déclenche pas quand l'uid ne change pas ;
///   - les écouteurs Firebase (changement d'utilisateur ET changement de jeton),
///     pour la connexion, la déconnexion et le renouvellement du jeton qui suit
///     la liaison.
@MainActor
final class GuestSessionState: ObservableObject {
    static let shared = GuestSessionState()

    @Published private(set) var isGuest: Bool

    private let read: () -> Bool
    private var handles: [NSObjectProtocol] = []

    init(read: @escaping () -> Bool = { GuestSession.isGuest }) {
        self.read = read
        self.isGuest = read()
    }

    /// Branche les écouteurs Firebase. Idempotent. À appeler après
    /// `FirebaseApp.configure()`.
    func startListening() {
        guard handles.isEmpty else { return }
        handles.append(Auth.auth().addStateDidChangeListener { [weak self] _, _ in
            Task { @MainActor in self?.refresh() }
        })
        handles.append(Auth.auth().addIDTokenDidChangeListener { [weak self] _, _ in
            Task { @MainActor in self?.refresh() }
        })
    }

    /// Relit l'état de la session.
    func refresh() {
        let value = read()
        if value != isGuest { isGuest = value }
    }

    /// La session invité vient d'être liée à un compte : elle n'est plus anonyme.
    func markLinked() {
        if isGuest { isGuest = false }
    }
}

// MARK: - 2. Invitation à créer un compte

/// Modificateur présentant l'invitation quand une action est refusée à un
/// invité. Centralisé pour que le message et les actions restent identiques
/// partout — l'alternative serait une alerte réécrite dans chaque écran.
///
/// F17 : « Créer un compte » ouvre l'inscription SANS fermer la session. Le
/// compte créé est rattaché à l'invité (même uid), donc ses jardins le suivent.
struct AccountRequiredAlert: ViewModifier {
    @Binding var isPresented: Bool
    @State private var showSignUp = false

    func body(content: Content) -> some View {
        content
            .alert(
                L10n.t("GUEST_ACCOUNT_REQUIRED_TITLE"),
                isPresented: $isPresented
            ) {
                Button(L10n.t("GUEST_ACCOUNT_REQUIRED_CTA")) { showSignUp = true }
                    .accessibilityIdentifier("guest.createAccount")
                Button(L10n.t("COMMON_CANCEL"), role: .cancel) {}
            } message: {
                Text(L10n.t("GUEST_ACCOUNT_REQUIRED_MESSAGE"))
            }
            .guestSignUpSheet(isPresented: $showSignUp)
    }
}

extension View {
    /// Présente l'invitation à créer un compte.
    ///
    /// À brancher sur un `@State` que l'appelant passe à `true` lorsqu'il
    /// intercepte `NetworkError.accountRequired`.
    func accountRequiredAlert(isPresented: Binding<Bool>) -> some View {
        modifier(AccountRequiredAlert(isPresented: isPresented))
    }

    /// Présente l'inscription depuis une session invité (liaison F17).
    func guestSignUpSheet(isPresented: Binding<Bool>) -> some View {
        sheet(isPresented: isPresented) {
            NavigationStack { SignUpView() }
        }
    }
}

extension Error {
    /// Vrai si l'erreur est un refus faute de compte.
    ///
    /// Évite d'écrire `if case NetworkError.accountRequired = error` sur chaque
    /// site d'appel, et rend le test lisible dans un `catch` générique.
    var isAccountRequired: Bool {
        // Le cast est nécessaire : dans une extension de `Error`, `self` est du
        // type concret conforme, pas de l'existentiel — un `if case` direct ne
        // compile pas.
        guard let networkError = self as? NetworkError else { return false }
        if case .accountRequired = networkError { return true }
        return false
    }
}

// MARK: - 3. Point d'entrée

/// Bouton « continuer sans compte », posé sur l'écran de connexion et en bas
/// de l'inscription.
///
/// Traitement **fantôme** — texte seul, sans fond ni contour — délibérément.
/// La hiérarchie de `LoginView` compte déjà un bouton primaire rempli vert, le
/// bouton Apple natif et le bouton Google (fond `card` + contour) : un
/// quatrième bouton plein ferait de l'accès invité une option de même poids
/// que la connexion, et un remplissage vert le mettrait en concurrence directe
/// avec le CTA principal.
struct ContinueAsGuestButton: View {
    var onSignedIn: () -> Void

    @State private var isSigningIn = false
    @State private var errorMessage: String?
    @State private var showAcceptance = false

    /// Acceptation des documents par un invité, avec les versions acceptées
    /// (#841).
    ///
    /// Un invité ne pouvait accepter nulle part : le texte d'acceptation vit
    /// sur l'écran d'inscription, qu'il contourne par définition. Ses CGU
    /// relevaient donc du seul « en utilisant cette app, vous acceptez » —
    /// la forme la plus faible qui existe, et sans même un point de passage.
    /// Or c'est dans les CGU que vit désormais l'avertissement sur la
    /// toxicité : une clause ne vaut que ce que vaut son acceptation.
    ///
    /// Le stockage est LOCAL, et c'est le seul possible : `POST /consents`
    /// répond `403 ACCOUNT_REQUIRED` à une session anonyme. La preuve n'a donc
    /// pas la valeur d'une entrée du registre serveur — elle a celle d'un acte
    /// positif, horodaté par les versions qu'il désigne.
    ///
    /// Comparer les versions, et non un booléen, fait de ce réglage le
    /// mécanisme qui honore la clause `TERMS_SECTION_AVAILABILITY_ITEM3` :
    /// quand un document monte de version, l'invité est resollicité.
    @AppStorage("guestAcceptedDocuments") private var acceptedDocuments = ""

    var body: some View {
        VStack(spacing: 6) {
            Button(action: start) {
                HStack(spacing: 8) {
                    if isSigningIn {
                        ProgressView().scaleEffect(0.8)
                    }
                    Text(L10n.t("AUTH_CONTINUE_AS_GUEST"))
                        .font(ArboreFont.scaled(size: 15, weight: .semibold, design: .rounded))
                }
                .foregroundColor(ArboreDesign.Colors.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .disabled(isSigningIn)
            .buttonStyle(.plain)

            // Le sous-titre rassure : les jardins d'un invité sont enregistrés,
            // et créer un compte plus tard les conserve (F17).
            Text(L10n.t("AUTH_CONTINUE_AS_GUEST_SUBTITLE"))
                .font(ArboreFont.scaled(size: 12))
                .foregroundColor(ArboreDesign.Colors.placeholder)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundColor(ArboreDesign.Colors.danger)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 30)
        .sheet(isPresented: $showAcceptance) {
            GuestAcceptanceSheet {
                acceptedDocuments = currentDocuments
                signIn()
            }
        }
    }

    /// Les versions actuellement en vigueur, telles qu'elles seront stockées.
    private var currentDocuments: String {
        "terms:\(AppConfig.termsVersion)|privacy:\(AppConfig.privacyPolicyVersion)"
    }

    private var hasAcceptedCurrentDocuments: Bool {
        acceptedDocuments == currentDocuments
    }

    /// Ouvre la session, ou demande d'abord l'acceptation.
    private func start() {
        errorMessage = nil
        guard hasAcceptedCurrentDocuments else {
            showAcceptance = true
            return
        }
        signIn()
    }

    private func signIn() {
        isSigningIn = true
        GuestSession.signIn { result in
            isSigningIn = false
            switch result {
            case .success:
                onSignedIn()
            case .failure(let error):
                errorMessage = error.localizedDescription
            }
        }
    }
}

/// Message lisible pour une réponse d'erreur du backend (#391).
///
/// Ces deux écrans affichaient le corps brut de la réponse : un invité y aurait
/// lu `{"code":"ACCOUNT_REQUIRED","error":"..."}`. On traduit le seul code
/// attendu ici et on masque le reste, qui n'apprend rien à l'utilisateur et
/// peut exposer des détails internes.
enum BackendErrorMessage {
    static func humanReadable(from data: Data, fallback: String) -> String {
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           (obj["code"] as? String) == "ACCOUNT_REQUIRED" {
            return L10n.t("GUEST_ACCOUNT_REQUIRED_MESSAGE")
        }
        return fallback
    }
}

// MARK: - 4. Acceptation des documents par un invité

/// Demandée avant d'ouvrir une session anonyme (#841).
///
/// Posée sur `ContinueAsGuestButton` et non sur chaque écran : le bouton vit à
/// la fois sur `LoginView` et sur `SignUpView`, et une porte verrouillée d'un
/// seul côté ne verrouille rien.
///
/// Le corps nomme la toxicité explicitement. Un écran d'acceptation qui ne
/// dirait pas de QUOI il s'agit ne serait qu'une formalité de plus à balayer,
/// et c'est précisément ce que l'acceptation par l'usage avait de faible.
private struct GuestAcceptanceSheet: View {
    /// En hauteur moyenne, iOS 26 affiche la feuille réduite (386/402) :
    /// 46 pt ici donnent 44 pt à l'écran, mesurés au simulateur (A32).
    static let coteDansLaFeuille: CGFloat = 46
    /// Hauteur à l'ouverture : tout le contenu, « Retour » compris, sur un
    /// iPhone 17 Pro au texte par défaut (vérifié en capture).
    static let hauteurOuverte = PresentationDetent.fraction(0.62)

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var hasAccepted = false
    var onAccepted: () -> Void

    var body: some View {
        NavigationStack {
            ColonneDefilante {
                VStack(alignment: .leading, spacing: 18) {
                    Text(L10n.t("GUEST_ACCEPT_TITLE"))
                        .accessibilityAddTraits(.isHeader)
                        .font(ArboreFont.scaled(size: 22, weight: .bold, design: .rounded))
                        .foregroundColor(ArboreDesign.Colors.textPrimary)

                    Text(L10n.t("GUEST_ACCEPT_BODY"))
                        .font(ArboreFont.scaled(size: 15))
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(alignment: .leading, spacing: 6) {
                        Button(action: { hasAccepted.toggle() }) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Image(systemName: hasAccepted ? "checkmark.square.fill" : "square")
                                    .foregroundColor(hasAccepted ? ArboreDesign.Colors.primaryGreen : ArboreDesign.Colors.textSecondary)
                                Text(L10n.t("AUTH_AGREE_CHECKBOX"))
                                    .foregroundColor(ArboreDesign.Colors.textSecondary)
                                    .multilineTextAlignment(.leading)
                            }
                            // Toute la ligne réagit, sur 44 pt de haut au moins (A32).
                            .frame(minHeight: Self.coteDansLaFeuille)
                            .contentShape(Rectangle())
                        }
                        // La case dit ce qu'elle fait accepter : « J'ai lu et j'accepte
                        // les » seul laissait la phrase en suspens (A27).
                        .accessibilityLabel(L10n.libelleAcceptationDocuments)
                        .accessibilityAddTraits(hasAccepted ? [.isButton, .isSelected] : .isButton)

                        VStack(spacing: 2) {
                            NavigationLink(destination: TermsConditionsView()) {
                                Text(NSLocalizedString("AUTH_AGREE_TERMS", comment: ""))
                                    .foregroundColor(ArboreDesign.Colors.primaryGreen)
                                    .underline()
                                    .zoneDeToucherMinimale(Self.coteDansLaFeuille)
                            }

                            AccessibleHStack(spacing: 4) {
                                Text(NSLocalizedString("AUTH_AGREE_AND", comment: ""))
                                    .foregroundColor(ArboreDesign.Colors.textSecondary)

                                NavigationLink(destination: PrivacyPolicyView()) {
                                    Text(NSLocalizedString("AUTH_AGREE_PRIVACY", comment: ""))
                                        .foregroundColor(ArboreDesign.Colors.primaryGreen)
                                        .underline()
                                        .zoneDeToucherMinimale(Self.coteDansLaFeuille)
                                }
                            }
                        }
                        .font(.footnote)
                    }

                    Spacer(minLength: 0)

                    Button(action: {
                        dismiss()
                        onAccepted()
                    }) {
                        Text(L10n.t("COMMON_CONTINUE"))
                            .fontWeight(.semibold)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(hasAccepted ? ArboreDesign.Colors.primaryButton : ArboreDesign.Colors.primaryButton.opacity(0.4))
                            .cornerRadius(ArboreDesign.Radius.button)
                    }
                    .disabled(!hasAccepted)

                    Button(action: { dismiss() }) {
                        Text(L10n.t("COMMON_BACK"))
                            .font(ArboreFont.scaled(size: 15, weight: .medium, design: .rounded))
                            .foregroundColor(ArboreDesign.Colors.textSecondary)
                            .frame(maxWidth: .infinity, minHeight: Self.coteDansLaFeuille)
                            .contentShape(Rectangle())
                    }
                }
                .padding(24)
            }
            .background(ArboreDesign.Colors.background)
        }
        // Le texte agrandi remplit déjà la demi-feuille : elle s'ouvre en grand.
        // Sinon, un peu plus que la moitié : les zones de toucher de 44 pt
        // (A32) allongent le contenu, et « Retour » passait sous le bord.
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [Self.hauteurOuverte, .large])
    }
}
