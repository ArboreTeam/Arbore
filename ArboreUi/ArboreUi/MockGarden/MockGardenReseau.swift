#if DEBUG
import Foundation
import ObjectiveC
import UIKit

// Interception réseau du jardin factice.
//
// Le point d'interception est `URLProtocol`, posé à deux endroits pour couvrir
// toutes les sessions du processus :
//
//   - `URLProtocol.registerClass` couvre `URLSession.shared` (vignettes,
//     `AsyncImage`, téléchargement de modèles, export RGPD) ;
//   - un échange de méthodes sur `URLSessionConfiguration.default` et
//     `.ephemeral` glisse le protocole en tête de chaque configuration créée
//     ensuite. C'est ce qui attrape la session privée de `NetworkManager` et
//     celles que Firebase et GoogleSignIn ouvrent pour leur propre compte.
//
// Ce que cela ne couvre pas, par construction : une session d'arrière-plan
// (`URLSessionConfiguration.background`), que le système exécute hors du
// processus, et tout ce qui n'est pas `URLSession` (gRPC de Firestore, WebKit).
// L'app n'emploie ni l'un ni l'autre sur les écrans vérifiés ; Sentry, lui, est
// simplement laissé éteint (`SentryManager.start`).
//
// Chaque requête vue est consignée dans `tmp/mockgarden/reseau.jsonl`, avec le
// verdict : `locale` (servie depuis les données factices) ou `bloquee`.
enum MockGardenReseau {

    private static let verrou = NSLock()
    private static var installe = false

    static let fichierJournal = MockGarden.dossierTraces.appendingPathComponent("reseau.jsonl")

    static func installer() {
        verrou.lock()
        defer { verrou.unlock() }
        guard !installe else { return }
        installe = true

        // Le journal s'allonge d'un lancement à l'autre : une passe de
        // vérification relance l'app pour chaque écran, et c'est l'ensemble
        // qu'on veut relire. Le script le fait repartir de zéro à son premier
        // lancement, par `-mockGardenNouveauJournal`.
        let repartirDeZero = ProcessInfo.processInfo.arguments.contains("-mockGardenNouveauJournal")
        if repartirDeZero || !FileManager.default.fileExists(atPath: fichierJournal.path) {
            try? Data().write(to: fichierJournal, options: .atomic)
        }
        URLProtocol.registerClass(MockGardenURLProtocol.self)
        echanger("defaultSessionConfiguration", avec: #selector(URLSessionConfiguration.mockGarden_default))
        echanger("ephemeralSessionConfiguration", avec: #selector(URLSessionConfiguration.mockGarden_ephemeral))
    }

    private static func echanger(_ nom: String, avec remplacant: Selector) {
        guard let origine = class_getClassMethod(URLSessionConfiguration.self, NSSelectorFromString(nom)),
              let nouvelle = class_getClassMethod(URLSessionConfiguration.self, remplacant) else {
            MockGarden.journal.fault("échange impossible pour \(nom, privacy: .public) : l'interception serait incomplète")
            return
        }
        method_exchangeImplementations(origine, nouvelle)
    }

    static func consigner(_ requete: URLRequest, verdict: String, statut: Int) {
        let url = requete.url
        let ligne: [String: Any] = [
            "date": ISO8601DateFormatter().string(from: Date()),
            "methode": requete.httpMethod ?? "GET",
            "hote": url?.host ?? "",
            "chemin": url?.path ?? "",
            "verdict": verdict,
            "statut": statut
        ]
        MockGarden.journal.notice(
            "réseau \(verdict, privacy: .public) \(requete.httpMethod ?? "GET", privacy: .public) \(url?.host ?? "", privacy: .public)\(url?.path ?? "", privacy: .public)"
        )
        guard var donnees = try? JSONSerialization.data(withJSONObject: ligne, options: [.sortedKeys]) else { return }
        donnees.append(0x0A)

        verrou.lock()
        defer { verrou.unlock() }
        if let poignee = try? FileHandle(forWritingTo: fichierJournal) {
            defer { try? poignee.close() }
            _ = try? poignee.seekToEnd()
            try? poignee.write(contentsOf: donnees)
        }
    }

    // MARK: - Réponses locales

    struct Reponse {
        let statut: Int
        let type: String
        let corps: Data
    }

    private static func json(_ statut: Int, _ corps: Data) -> Reponse {
        Reponse(statut: statut, type: "application/json", corps: corps)
    }

    private static let vide = Data("{}".utf8)

    /// `nil` = la requête ne vise ni l'API ni les ressources factices : elle
    /// est refusée sans réponse, comme si l'appareil était hors ligne.
    /// Retard simulé (`-mockDelaiFiche`) pour la lecture d'UNE fiche,
    /// `/plants/<id>`. Appliqué sans bloquer de fil : plusieurs fiches lues en
    /// même temps arrivent ensemble, après le même délai.
    static func delai(pour requete: URLRequest) -> TimeInterval {
        guard MockGarden.delaiFiche > 0, let url = requete.url else { return 0 }
        let segments = url.path.split(separator: "/").map(String.init)
        guard let i = segments.firstIndex(of: "plants"), segments.count == i + 2 else { return 0 }
        return MockGarden.delaiFiche
    }

    static func reponse(a requete: URLRequest) -> Reponse? {
        guard let url = requete.url, let hote = url.host else { return nil }

        if hote == MockGarden.hoteRessources {
            let nom = url.deletingPathExtension().lastPathComponent
            guard let fiche = MockGarden.fiches.first(where: { $0.id == nom }) else {
                return json(404, Data(#"{"error":"ressource factice inconnue"}"#.utf8))
            }
            return Reponse(statut: 200, type: "image/png", corps: vignette(pour: fiche))
        }

        guard hote == URL(string: AppConfig.baseURL)?.host else { return nil }

        let methode = (requete.httpMethod ?? "GET").uppercased()
        let segments = url.path.split(separator: "/").map(String.init)
        // Le chemin de base de l'API (« /api/v1 » ou autre) est ignoré : seule
        // compte la ressource, repérée par son premier segment connu.
        let connues = ["plants", "gardens", "users", "consents", "config", "health", "climate", "chat", "diagnose", "models"]
        guard let debut = segments.firstIndex(where: connues.contains) else {
            return json(404, Data(#"{"error":"route factice inconnue"}"#.utf8))
        }
        let ressource = Array(segments[debut...])

        switch (ressource[0], methode) {
        case ("health", _):
            return json(200, Data(#"{"status":"ok"}"#.utf8))
        case ("plants", "GET"):
            if ressource.count == 1 { return json(200, MockGarden.donneesPlantes()) }
            if let fiche = MockGarden.donneesPlante(id: ressource[1]) { return json(200, fiche) }
            return json(404, Data(#"{"error":"plante factice inconnue"}"#.utf8))
        case ("models", "GET"):
            // `/models/thumbnails/<id>.png` : la vignette que les cartes demandent d'abord.
            let nom = url.deletingPathExtension().lastPathComponent
            if ressource.contains("thumbnails"), let fiche = MockGarden.fiches.first(where: { $0.id == nom }) {
                return Reponse(statut: 200, type: "image/png", corps: vignette(pour: fiche))
            }
            return json(404, Data(#"{"error":"modèle absent du jardin factice"}"#.utf8))
        case ("gardens", "GET"):
            if MockGarden.sansJardin, ressource.count == 1 { return json(200, Data("[]".utf8)) }
            return json(200, MockGarden.donneesJardin(enListe: ressource.count == 1))
        case ("gardens", "POST"):
            return json(201, MockGarden.donneesJardin(enListe: false))
        case ("gardens", _):
            // PUT et DELETE : acquittés, et sans aucun effet.
            return json(200, vide)
        case ("users", "GET"):
            return json(200, MockGarden.donneesUtilisateur())
        case ("users", _):
            return json(200, vide)
        case ("consents", "GET"):
            return json(200, MockGarden.donneesJSON(["uid": MockGarden.uid, "consents": []]))
        case ("consents", _):
            return json(200, vide)
        default:
            // Configuration distante, climat, assistant, diagnostic :
            // absents du jardin factice. L'app retombe sur ses valeurs par défaut.
            return json(404, Data(#"{"error":"absent du jardin factice"}"#.utf8))
        }
    }

    /// Vignette dessinée sur place : un fond teinté et une feuille. Elle n'imite
    /// aucune plante, elle occupe la place d'une vignette pour que les cartes
    /// aient une image à cadrer.
    private static func vignette(pour fiche: MockGarden.FicheFactice) -> Data {
        let taille = CGSize(width: 720, height: 900)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: taille, format: format).image { contexte in
            let (r, g, b) = fiche.teinte
            UIColor(red: 0.95, green: 0.94, blue: 0.90, alpha: 1).setFill()
            contexte.fill(CGRect(origin: .zero, size: taille))
            UIColor(red: r, green: g, blue: b, alpha: 0.28).setFill()
            UIBezierPath(ovalIn: CGRect(x: 110, y: 200, width: 500, height: 500)).fill()
            let reglage = UIImage.SymbolConfiguration(pointSize: 260, weight: .regular)
            if let feuille = UIImage(systemName: "leaf.fill", withConfiguration: reglage)?
                .withTintColor(UIColor(red: r * 0.75, green: g * 0.75, blue: b * 0.75, alpha: 1), renderingMode: .alwaysOriginal) {
                let cadre = CGRect(
                    x: (taille.width - feuille.size.width) / 2,
                    y: (taille.height - feuille.size.height) / 2,
                    width: feuille.size.width,
                    height: feuille.size.height
                )
                feuille.draw(in: cadre)
            }
        }
        return image.pngData() ?? Data()
    }

    // MARK: - Chemin de NetworkManager

    /// Session privée, ouverte après l'installation : sa configuration porte
    /// donc le protocole d'interception.
    private static let session = URLSession(configuration: .ephemeral)

    private static func donnees(endpoint: String, method: HTTPMethod, body: [String: Any]?) async throws -> Data {
        guard let url = URL(string: AppConfig.baseURL + endpoint) else { throw NetworkError.invalidURL }
        var requete = URLRequest(url: url)
        requete.httpMethod = method.rawValue
        if let body {
            requete.setValue("application/json", forHTTPHeaderField: "Content-Type")
            requete.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }

        let (corps, reponse) = try await session.data(for: requete)
        guard let http = reponse as? HTTPURLResponse else {
            throw NetworkError.serverError("réponse factice illisible")
        }
        switch http.statusCode {
        case 200...299: return corps
        case 404: throw NetworkError.notFound
        default: throw NetworkError.serverError("Status code: \(http.statusCode)")
        }
    }

    /// Remplace `NetworkManager.request` et `requestWithoutAuth` : même
    /// décodeur, mais ni clé d'API, ni jeton Firebase, ni session réelle.
    static func requete<T: Decodable>(endpoint: String, method: HTTPMethod, body: [String: Any]?) async throws -> T {
        let corps = try await donnees(endpoint: endpoint, method: method, body: body)
        let decodeur = JSONDecoder()
        decodeur.dateDecodingStrategy = .iso8601
        do {
            return try decodeur.decode(T.self, from: corps)
        } catch {
            MockGarden.journal.error("décodage factice en échec sur \(endpoint, privacy: .public) : \(String(describing: error), privacy: .public)")
            throw NetworkError.decodingError(error)
        }
    }

    static func dictionnaire(endpoint: String, method: HTTPMethod, body: [String: Any]?) async throws -> [String: Any] {
        let corps = try await donnees(endpoint: endpoint, method: method, body: body)
        guard let objet = try JSONSerialization.jsonObject(with: corps) as? [String: Any] else {
            throw NetworkError.decodingError(NSError(domain: "MockGarden", code: -1))
        }
        return objet
    }
}

/// Répond localement ou refuse. Ne laisse jamais passer une requête.
final class MockGardenURLProtocol: URLProtocol {

    override class func canInit(with request: URLRequest) -> Bool {
        guard let schema = request.url?.scheme?.lowercased() else { return false }
        return ["http", "https", "ws", "wss"].contains(schema)
    }

    override class func canInit(with task: URLSessionTask) -> Bool {
        guard let requete = task.currentRequest ?? task.originalRequest else { return false }
        return canInit(with: requete)
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let reponse = MockGardenReseau.reponse(a: request) else {
            MockGardenReseau.consigner(request, verdict: "bloquee", statut: 0)
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }

        MockGardenReseau.consigner(request, verdict: "locale", statut: reponse.statut)
        let delai = MockGardenReseau.delai(pour: request)
        guard delai <= 0 else {
            DispatchQueue.global().asyncAfter(deadline: .now() + delai) { [weak self] in
                self?.repondre(url: url, reponse: reponse)
            }
            return
        }
        repondre(url: url, reponse: reponse)
    }

    private func repondre(url: URL, reponse: MockGardenReseau.Reponse) {
        let entetes = ["Content-Type": reponse.type, "Content-Length": String(reponse.corps.count)]
        guard let http = HTTPURLResponse(url: url, statusCode: reponse.statut, httpVersion: "HTTP/1.1", headerFields: entetes) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: reponse.corps)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

extension URLSessionConfiguration {
    /// Après l'échange, ces deux méthodes portent l'implémentation d'origine
    /// sous leur propre nom : l'appel « récursif » rend la vraie configuration.
    @objc dynamic class func mockGarden_default() -> URLSessionConfiguration {
        let configuration = mockGarden_default()
        configuration.protocolClasses = [MockGardenURLProtocol.self] + (configuration.protocolClasses ?? [])
        return configuration
    }

    @objc dynamic class func mockGarden_ephemeral() -> URLSessionConfiguration {
        let configuration = mockGarden_ephemeral()
        configuration.protocolClasses = [MockGardenURLProtocol.self] + (configuration.protocolClasses ?? [])
        return configuration
    }
}
#endif
