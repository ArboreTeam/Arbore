import Foundation
import MapKit

/// Propositions d'adresse pendant la frappe (friction n°21).
///
/// En séance, les participants tapaient leur rue lettre par lettre en
/// attendant une liste qui ne venait jamais. `MKLocalSearchCompleter` la
/// fournit, et il le fait **sans autorisation de localisation** : c'est un
/// service de recherche, pas un service de position. Rien n'est demandé à
/// l'utilisateur, et rien ne change si l'autorisation a été refusée.
///
/// Les libellés rendus sont ceux de la langue de l'appareil : il n'y a donc
/// aucune chaîne à traduire ici, et les quatre langues sont servies par le
/// même code.
@MainActor
final class AddressCompleter: NSObject, ObservableObject {
    /// Au plus cinq propositions : au-delà, la liste couvre le clavier et
    /// cache le champ qu'on est en train de remplir.
    nonisolated static let maximum = 5

    @Published private(set) var suggestions: [MKLocalSearchCompletion] = []

    private let completer = MKLocalSearchCompleter()

    /// Texte posé dans le champ par un choix de proposition.
    ///
    /// Remplir le champ depuis la liste modifie la valeur liée, donc relance le
    /// `onChange` de la vue, donc rappelle `update`. Sans ce garde, la liste se
    /// reconstruisait aussitôt sous le champ qu'on venait de valider, et le
    /// `clear()` du choix ne servait à rien.
    ///
    /// Le drapeau est consommé par le tout premier `update` qui suit, quel
    /// qu'il soit : il ne peut donc pas rester posé et avaler une frappe.
    private var texteChoisi: String?

    /// Annonce le texte qu'un choix s'apprête à écrire dans le champ.
    func retenir(choix texte: String) {
        texteChoisi = texte
    }

    override init() {
        super.init()
        completer.delegate = self
        // `.address` plutôt que `.pointOfInterest` : on cherche où habite la
        // personne, pas un commerce. Sans ce filtre, une rue se retrouve noyée
        // sous les restaurants qui la bordent.
        completer.resultTypes = .address
    }

    /// Met à jour la recherche. Une chaîne trop courte vide la liste au lieu
    /// d'interroger le service : à une ou deux lettres, les propositions sont
    /// du bruit, et elles feraient sauter la mise en page à chaque frappe.
    func update(query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

        let attendu = texteChoisi
        texteChoisi = nil
        if let attendu, trimmed == attendu.trimmingCharacters(in: .whitespacesAndNewlines) {
            suggestions = []
            completer.queryFragment = ""
            return
        }

        guard trimmed.count >= 3 else {
            suggestions = []
            completer.queryFragment = ""
            return
        }
        completer.queryFragment = trimmed
    }

    func clear() {
        suggestions = []
        completer.queryFragment = ""
    }

    /// Le texte à écrire dans le champ pour une proposition donnée.
    ///
    /// `title` porte la rue, `subtitle` la ville et le pays. On recompose les
    /// deux, faute de quoi « 12 rue des Lilas » part sans sa ville et ne se
    /// géocode plus.
    nonisolated static func texte(pour completion: MKLocalSearchCompletion) -> String {
        let sous = completion.subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sous.isEmpty else { return completion.title }
        return "\(completion.title), \(sous)"
    }
}

extension AddressCompleter: MKLocalSearchCompleterDelegate {
    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let resultats = Array(completer.results.prefix(AddressCompleter.maximum))
        Task { @MainActor in
            self.suggestions = resultats
        }
    }

    /// Un échec vide la liste sans rien afficher : hors ligne, ou service
    /// indisponible, la saisie à la main doit continuer de fonctionner.
    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        Task { @MainActor in
            self.suggestions = []
        }
    }
}
