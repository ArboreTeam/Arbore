//
//  AppConfig.swift
//  ArboreUi
//
//  Created by Matribuk on 20/01/2026.
//

import Foundation

struct AppConfig {
    // MARK: - Security Configuration

    /// Clé API pour authentifier l'application iOS auprès du backend
    /// Chargée depuis Secrets.xcconfig via Info.plist
    static let apiKey: String = {
        guard let key = Bundle.main.object(forInfoDictionaryKey: "ARBORE_API_KEY") as? String,
              !key.isEmpty,
              key != "$(ARBORE_API_KEY)" else {
            fatalError("❌ ARBORE_API_KEY non configurée dans Secrets.xcconfig")
        }
        return key
    }()

    // MARK: - Backend Configuration

    /// URL de base du serveur backend
    /// Chargée depuis Secrets.xcconfig via Info.plist (ou valeur par défaut)
    static let baseURL: String = {
        // Lire le protocole et le host depuis Info.plist
        let protocolScheme = Bundle.main.object(forInfoDictionaryKey: "ARBORE_BACKEND_PROTOCOL") as? String
        let host = Bundle.main.object(forInfoDictionaryKey: "ARBORE_BACKEND_HOST") as? String

        // Vérifier que les valeurs sont valides (pas vides, pas les placeholders)
        if let protocolScheme = protocolScheme,
           let host = host,
           !protocolScheme.isEmpty,
           !host.isEmpty,
           protocolScheme != "$(ARBORE_BACKEND_PROTOCOL)",
           host != "$(ARBORE_BACKEND_HOST)" {
            return "\(protocolScheme)://\(host)"
        }

        // Fallback HTTPS via Cloudflare (#121), en DEBUG comme en release :
        // l'accès direct à l'origine est fermé par le firewall, on passe donc
        // toujours par api.arbore.app. Le TLD .app impose HSTS preload —
        // URLSession refuserait de toute façon tout HTTP.
        return "https://api.arbore.app"
    }()

    // MARK: - API Endpoints

    /// Endpoint pour les utilisateurs
    static let usersEndpoint = "\(baseURL)/users"

    /// Endpoint pour les plantes
    static let plantsEndpoint = "\(baseURL)/plants"

    /// Endpoint pour les jardins
    static let gardensEndpoint = "\(baseURL)/gardens"

    /// Endpoint pour les consentements RGPD
    static let consentsEndpoint = "\(baseURL)/consents"

    // MARK: - RGPD Configuration

    /// Version actuelle de la politique de confidentialité.
    ///
    /// Bumpée à 2.5 (20 septembre 2026) : le diagnostic santé et l'assistant
    /// ne passent plus par Google (Gemini) mais par Mistral AI, hébergé dans
    /// l'Union européenne (#555). Changement matériel à double titre — le
    /// destinataire des photos change, et le transfert hors UE disparaît pour
    /// ces deux traitements.
    ///
    /// Historique : 2.3 (23 juillet 2026) précisait l'autorisation parentale
    /// requise sous l'âge local de consentement numérique ; 2.4 (9 septembre)
    /// annonçait les rapports de plantage anonymes.
    ///
    /// https://arbore.app/privacy et https://arbore.app/terms. Les nouveaux
    /// consentements sont horodatés avec cette version.
    ///
    /// 2.7 (21 décembre 2026) nomme tous les prestataires (OVHcloud, connexion
    /// Google et Apple, geo.api.gouv.fr, Météo-France, géocodage et iCloud Mail
    /// d'Apple), précise le transit par Cloudflare et fixe les journaux du
    /// serveur à 30 jours. La 2.6 ne concernait que le site.
    ///
    /// 2.8 (23 décembre 2026) décrit l'accès invité (session anonyme, jardins
    /// perdus à la déconnexion ou environ 30 jours après la création de la
    /// session, même utilisée, puis effacés par
    /// `reconcile-guests`) et complète Sentry : parcours dans l'app même sans
    /// accord, mesures de performance avec l'accord.
    static let privacyPolicyVersion = "2.8"

    /// URL publique de la politique de confidentialité (FR/EN).
    /// Champ obligatoire App Store Connect + liens in-app.
    static let privacyPolicyURL = "https://arbore.app/privacy"

    /// URL publique des conditions générales d'utilisation (FR/EN).
    static let termsOfServiceURL = "https://arbore.app/terms"

    /// Version des CGU, alignée sur `terms.html` d'Arbore_SiteVitrine, qui est
    /// le document de référence — l'app le miroite.
    ///
    /// 2.3 (14 novembre 2026) ajoute la section « Nature des informations
    /// fournies » : les verdicts de toxicité et les sorties d'IA sont donnés à
    /// titre informatif, l'absence d'avertissement n'est pas une garantie
    /// d'innocuité, et les filtres écartent le connu, pas le non établi (#841).
    ///
    /// Historique : 2.2 (13 novembre 2026) corrigeait la mention TestFlight et
    /// retirait sept clés d'abonnement sans objet (#822).
    ///
    /// Les deux côtés doivent monter ENSEMBLE : un document légal dont le
    /// contenu change sans que sa version bouge n'est plus opposable.
    static let termsVersion = "2.3"

    /// Version du document auquel se rapporte un consentement donné.
    ///
    /// Le registre horodatait TOUT avec `privacyPolicyVersion`, y compris le
    /// consentement `terms` — qui se retrouvait estampillé « 2.5 » quand les
    /// CGU en sont à la 2.3. Une preuve de consentement qui désigne la version
    /// d'un autre document ne prouve rien : c'est l'accountability de
    /// l'Art. 5(2) qui tombe, pas un détail de cosmétique.
    ///
    /// Les consentements granulaires (analytics, marketing, caméra,
    /// notifications) relèvent bien de la politique de confidentialité : c'est
    /// elle qui décrit ces traitements. Seul `terms` change de référence.
    static func documentVersion(forConsentType type: String) -> String {
        switch type {
        case "terms":
            return termsVersion
        default:
            return privacyPolicyVersion
        }
    }

    // MARK: - App Information

    /// Version de l'application
    static let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"

    /// Numéro de build
    static let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"

    // MARK: - AI Chatbot

    // MARK: - Observability (Sentry — issue #205)

    /// Environnement reporté à Sentry pour filtrer les events.
    /// DEBUG = "debug" (builds Xcode locaux), sinon "production" (TestFlight / App Store).
    static var environment: String {
        #if DEBUG
        return "debug"
        #else
		return "production"
        #endif
    }

    /// Nom de release Sentry, au format `version+build` (ex. "1.0+10").
    /// Doit matcher le release créé à l'upload des dSYM pour la symbolication.
    static var sentryReleaseName: String { "\(appVersion)+\(buildNumber)" }

    /// DSN Sentry reconstruit depuis 3 champs de Secrets.xcconfig.
    ///
    /// Un DSN est une URL `https://<publicKey>@<host>/<projectID>`. Or les
    /// fichiers .xcconfig traitent `//` comme un commentaire : on ne peut pas y
    /// stocker l'URL telle quelle (même raison que le split protocol/host pour
    /// le backend). On stocke donc les 3 composants séparément et on
    /// reconstruit le DSN ici.
    ///
    /// Retourne "" si non configuré → Sentry reste désactivé (cf. SentryManager).
    static var sentryDSN: String {
        func value(_ key: String) -> String? {
            guard let v = Bundle.main.object(forInfoDictionaryKey: key) as? String,
                  !v.isEmpty, !v.hasPrefix("$(") else { return nil }
            return v
        }
        guard let publicKey = value("SENTRY_DSN_PUBLIC_KEY"),
              let host = value("SENTRY_DSN_HOST"),
              let projectID = value("SENTRY_DSN_PROJECT_ID") else {
            return ""
        }
        return "https://\(publicKey)@\(host)/\(projectID)"
    }
}
