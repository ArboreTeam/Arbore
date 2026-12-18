import FirebaseAuth
import SwiftUI

// AccountIdentity.swift — identité affichée du compte, observable (F17).
//
// Le nom, les initiales et l'e-mail étaient lus dans `Auth.auth().currentUser`
// au `onAppear` de chaque écran. Après une liaison invité → compte, rien ne
// relisait ces valeurs : le Profil gardait l'identité d'invité jusqu'au
// changement de page. Firebase ne prévient pas non plus d'un changement de
// `displayName` : ni `addStateDidChangeListener` (l'uid ne change pas), ni
// l'écouteur de jeton une fois le jeton renouvelé.
//
// D'où cet état partagé, rafraîchi :
//   - par les écouteurs Firebase (connexion, déconnexion, jeton) ;
//   - explicitement après un lien réussi (`GuestLinking.attempt`) ;
//   - explicitement après l'enregistrement du nom (`commitChanges`).

/// Ce que l'app affiche du compte courant.
struct AccountIdentitySnapshot: Equatable {
    var displayName: String?
    var email: String?
    var isAnonymous: Bool
    var providerIDs: [String]

    static let signedOut = AccountIdentitySnapshot(
        displayName: nil, email: nil, isAnonymous: false, providerIDs: []
    )

    /// Prénom et reste du nom, découpés au premier espace.
    var nameParts: (first: String, last: String) {
        AccountIdentity.nameParts(displayName: displayName)
    }
}

enum AccountIdentity {
    /// Découpe un nom affiché en prénom + reste. Chaîne vide si rien.
    static func nameParts(displayName: String?) -> (first: String, last: String) {
        let parts = (displayName ?? "")
            .split(separator: " ", omittingEmptySubsequences: true)
            .map(String.init)
        guard let first = parts.first else { return ("", "") }
        return (first, parts.dropFirst().joined(separator: " "))
    }

    /// Nom à enregistrer après une connexion ou une liaison.
    ///
    /// Le nom donné par le fournisseur gagne s'il existe : Apple ne le donne
    /// qu'à la PREMIÈRE autorisation, il faut le garder à ce moment-là. Sinon
    /// on garde le `displayName` Firebase. Après un `link(with:)` Google, ce
    /// dernier est encore vide : c'est le nom du profil Google qui sert.
    static func resolvedName(providerName: String?, currentDisplayName: String?) -> String {
        let fromProvider = providerName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !fromProvider.isEmpty { return fromProvider }
        return currentDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    /// Vrai s'il faut écrire `name` dans le `displayName` Firebase : seulement
    /// s'il est vide, pour ne jamais écraser un nom modifié par l'utilisateur.
    static func shouldCommitDisplayName(_ name: String, currentDisplayName: String?) -> Bool {
        !name.isEmpty && (currentDisplayName ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Lecture de la session Firebase courante.
    static func readFirebase() -> AccountIdentitySnapshot {
        guard let user = Auth.auth().currentUser else { return .signedOut }
        return AccountIdentitySnapshot(
            displayName: user.displayName,
            email: user.email,
            isAnonymous: user.isAnonymous,
            providerIDs: user.providerData.map(\.providerID).sorted()
        )
    }

    /// Écrit le nom dans Firebase s'il manque, puis rafraîchit l'identité
    /// affichée. `completion` est appelée dans tous les cas.
    static func commitDisplayNameIfMissing(
        _ name: String,
        for user: FirebaseAuth.User,
        completion: @escaping () -> Void
    ) {
        guard shouldCommitDisplayName(name, currentDisplayName: user.displayName) else {
            Task { @MainActor in AccountIdentityState.shared.refresh() }
            completion()
            return
        }
        let change = user.createProfileChangeRequest()
        change.displayName = name
        change.commitChanges { error in
            if let error {
                print("⚠️ displayName non enregistré :", error.localizedDescription)
            }
            Task { @MainActor in AccountIdentityState.shared.refresh() }
            completion()
        }
    }
}

@MainActor
final class AccountIdentityState: ObservableObject {
    static let shared = AccountIdentityState()

    @Published private(set) var snapshot: AccountIdentitySnapshot

    private let read: () -> AccountIdentitySnapshot
    private var handles: [NSObjectProtocol] = []

    init(read: @escaping () -> AccountIdentitySnapshot = { AccountIdentity.readFirebase() }) {
        self.read = read
        self.snapshot = read()
    }

    /// Branche les écouteurs Firebase. Idempotent. Après `FirebaseApp.configure()`.
    func startListening() {
        guard handles.isEmpty else { return }
        handles.append(Auth.auth().addStateDidChangeListener { [weak self] _, _ in
            Task { @MainActor in self?.refresh() }
        })
        handles.append(Auth.auth().addIDTokenDidChangeListener { [weak self] _, _ in
            Task { @MainActor in self?.refresh() }
        })
    }

    /// Relit la session ; ne publie que si quelque chose a changé.
    func refresh() {
        let value = read()
        if value != snapshot { snapshot = value }
    }
}
