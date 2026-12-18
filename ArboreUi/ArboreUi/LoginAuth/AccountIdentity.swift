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

    /// Nom complet saisi à l'inscription par e-mail : prénom et nom nettoyés,
    /// joints par un espace, sans espace de trop si l'un manque.
    static func signUpFullName(first: String, last: String) -> String {
        [first, last]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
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

extension AccountIdentity {
    /// Variante async de `commitDisplayNameIfMissing`.
    static func commitDisplayNameIfMissing(_ name: String, for user: FirebaseAuth.User) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            commitDisplayNameIfMissing(name, for: user) { continuation.resume() }
        }
    }
}

// MARK: - Réparation du nom des comptes existants

// Jusqu'à la 1.1.1 (2), l'inscription par e-mail (classique ou liaison d'une
// session invité) n'écrivait jamais le nom dans le `displayName` Firebase : le
// Profil, qui ne lit que Firebase, affichait « User ». Le nom saisi, lui, était
// bien parti au backend (`POST /users`). Au chargement du Profil, on le recopie
// donc dans Firebase, seulement si Firebase n'a pas de nom.

/// Ce dont la réparation a besoin. Séparé de Firebase et du réseau pour les tests.
protocol DisplayNameRepairSource {
    /// Compte courant : uid, nom Firebase, session invité ou non. `nil` si déconnecté.
    func currentAccount() -> (uid: String, displayName: String?, isAnonymous: Bool)?
    /// Nom du profil backend (`GET /users/:uid`).
    func backendName(uid: String) async throws -> String?
    /// Écrit le nom dans Firebase s'il y manque, puis rafraîchit l'identité affichée.
    func commitDisplayName(_ name: String) async
}

enum DisplayNameRepair {
    /// Nom à recopier : celui du backend, seulement si Firebase n'en a pas.
    static func nameToCopy(firebaseDisplayName: String?, backendName: String?) -> String? {
        guard (firebaseDisplayName ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        let name = backendName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? nil : name
    }

    /// Recopie le nom du backend dans Firebase si Firebase n'en a pas. Aucun appel
    /// réseau si Firebase a déjà un nom ou pour une session invité. Rend le nom
    /// recopié, `nil` sinon.
    @discardableResult
    static func repairIfNeeded(
        using source: DisplayNameRepairSource = FirebaseDisplayNameRepairSource()
    ) async -> String? {
        guard let account = source.currentAccount(), !account.isAnonymous,
              (account.displayName ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return nil }
        guard let backend = try? await source.backendName(uid: account.uid),
              let name = nameToCopy(firebaseDisplayName: account.displayName, backendName: backend)
        else { return nil }
        await source.commitDisplayName(name)
        return name
    }
}

struct FirebaseDisplayNameRepairSource: DisplayNameRepairSource {
    /// Seul le nom nous intéresse : décoder le profil entier (dates, photo)
    /// ferait échouer la réparation pour un champ sans rapport.
    private struct ProfileNameResponse: Decodable {
        struct Profile: Decodable { let name: String? }
        let user: Profile?
    }

    func currentAccount() -> (uid: String, displayName: String?, isAnonymous: Bool)? {
        guard let user = Auth.auth().currentUser else { return nil }
        return (user.uid, user.displayName, user.isAnonymous)
    }

    func backendName(uid: String) async throws -> String? {
        let response: ProfileNameResponse = try await NetworkManager.shared.request(
            endpoint: "/users/\(uid)",
            method: .GET
        )
        return response.user?.name
    }

    func commitDisplayName(_ name: String) async {
        guard let user = Auth.auth().currentUser else { return }
        await AccountIdentity.commitDisplayNameIfMissing(name, for: user)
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
