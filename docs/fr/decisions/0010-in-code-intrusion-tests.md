# ADR 0010 — Tests d'intrusion dans le code plutôt que depuis l'extérieur

- **Statut** : Accepted
- **Date** : 2026-12-23 (PR #986)
- **Décideurs** : Équipe Arbore

## Contexte

Arbore devait être soumis à un test d'intrusion. Une première version du périmètre prévoyait des tests depuis l'extérieur : scan des ports de la machine et outils comme ZAP contre les domaines de production et de dev. Ces tests auraient visé aussi l'infrastructure de tiers (Cloudflare, l'hébergeur), et demandé leur autorisation. Ils auraient pu gêner les testeurs de l'app, et n'auraient tourné qu'une fois.

Facteurs de décision :

- ne rien viser qui n'appartienne pas au projet ;
- aucune donnée réelle et aucune requête vers la production ou le dev ;
- un résultat rejoué à chaque modification, pas un instantané ;
- couvrir les familles d'attaque d'une API : authentification, accès aux données d'un autre, injections, limitation de débit, en-têtes, fuites d'information.

## Décision

**Aucun test depuis l'extérieur.** Le test d'intrusion est réparti en deux volets :

- **Volet A, audit interne du serveur** : lecture seule, depuis une session sur la machine, sans rien installer ni modifier. Chaque correctif passe ensuite par sa propre PR.
- **Volet B, tests d'intrusion applicatifs** : `ArboreBackend/intrusion_test.go`, exécuté par `go test` dans le job `backend` de la CI, donc à chaque PR qui touche le back. Les tests frappent le **routeur réel** (`buildRouter`) avec la vraie chaîne de gardes (clé d'API, vérification du jeton par le SDK Firebase en mode émulateur, limiteur, plafond de corps). Les seules simulations sont dans le processus : un faux émulateur Firebase en `httptest` et MongoDB simulé par `mtest`.

Règle du périmètre : un test qui révèle une faille n'est pas accompagné de sa correction ; il est marqué `t.Skip` avec la référence du constat, et la correction suit dans une PR à part.

## Conséquences

### Positives

- Les attaques sont rejouées à chaque PR du back : une régression de sécurité casse la CI.
- Aucun risque pour la production, ses utilisateurs ou des tiers.
- Le premier passage a révélé un constat réel (S1 : aucun en-tête de sécurité sur l'API, partie API du constat [SEC-14](../../rncp/AUDIT_SECURITE.md) de l'audit du serveur), corrigé ensuite et désormais vérifié par `TestIntrusion_EnTetesDeSecurite`.

### Négatives

- La configuration réelle en bordure (Cloudflare, TLS, nginx, pare-feu) n'est pas éprouvée par ces tests ; elle relève de l'audit interne en lecture.
- Le mode émulateur Firebase ne vérifie pas la signature : le refus d'un jeton forgé repose sur le SDK en production et n'est pas prouvé ici.
- La base est simulée : les tests d'accès croisé vérifient le filtre envoyé à la base, pas le comportement d'un vrai MongoDB.

## Alternatives considérées

- **Scan externe et ZAP contre la production ou le dev** — écarté : vise l'infrastructure de tiers, touche les utilisateurs, ne se rejoue pas à chaque PR.

## Liens

- [Tests Backend — inventaire, dont `intrusion_test.go`](../testing/backend.md)
- [PR #986 — tests d'intrusion applicatifs sur le routeur réel](https://github.com/ArboreTeam/Arbore/pull/986)
- [`ArboreBackend/intrusion_test.go`](../../../ArboreBackend/intrusion_test.go)
- ADR 0005 — Self-authz via token uid (ce que les tests d'accès croisé éprouvent)
