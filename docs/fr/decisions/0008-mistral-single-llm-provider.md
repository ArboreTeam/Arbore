# ADR 0008 — Mistral AI comme fournisseur d'IA unique

- **Statut** : Accepted
- **Date** : 2026-11-29 (PR #871)
- **Décideurs** : Équipe Arbore

## Contexte

Deux routes du back appellent un modèle de langage : l'assistant (`POST /chat`) et le diagnostic de santé des plantes (`POST /diagnose`). Elles transportent des photos prises par les utilisateurs chez eux. Le back passe par l'abstraction `LLMProvider` (`ArboreBackend/llmprovider.go`).

Mistral est en service depuis le 2026-09-20 (#555, #556). Gemini restait pourtant implémenté et sélectionnable par la variable `AI_PROVIDER`. Or la politique de confidentialité publiée (version 2.5) affirme que l'assistant et le diagnostic passent par Mistral AI, hébergé dans l'Union européenne, sans transfert hors UE. Une seule valeur d'environnement suffisait à contredire ce texte.

Facteurs de décision :

- tenir la promesse de la politique de confidentialité par construction, pas par la vigilance de qui déploie ;
- régime des données : le palier gratuit de Gemini prévoit la relecture humaine et demande de ne pas lui soumettre d'informations personnelles ;
- hébergement dans l'UE.

## Décision

**Mistral AI est le seul fournisseur d'IA.** Gemini est supprimé du code (son implémentation, ses tests et ses variables `GEMINI_*`). `AI_PROVIDER` vaut `mistral` par défaut, et toute autre valeur, `gemini` compris, **fait échouer le démarrage** avec un message qui en donne la raison. Un test verrouille ce comportement.

Côté console Mistral, deux réglages restent désactivés : l'usage des données pour améliorer les services, et les modèles Labs, dont l'activation annule le premier réglage.

## Conséquences

### Positives

- La politique de confidentialité ne peut plus être contredite par une variable d'environnement : il n'existe plus de second destinataire.
- Une seule implémentation à tester (`ArboreBackend/mistral_provider_test.go`).
- L'abstraction `LLMProvider` reste : ajouter un fournisseur ne touche pas les handlers.

### Négatives

- Aucun repli automatique : une panne ou un quota épuisé chez Mistral coupe l'assistant et le diagnostic. Le fournisseur est figé au démarrage.
- Rétablir un autre fournisseur demande de republier la politique et d'en informer les utilisateurs.
- Une seule clé partagée par tous les utilisateurs ; elle est protégée par les quotas par utilisateur et par l'étranglement global (`ArboreBackend/llm_throttle.go`).

### Neutres

- Les deux routes partagent le même modèle (`ministral-8b-2512` au 2026-11-29).

## Alternatives considérées

- **Garder Gemini comme repli** — écarté : un repli sélectionnable est une porte ouverte vers un traitement hors du cadre annoncé, et son palier gratuit prévoit la relecture humaine des contenus.
- **Repli silencieux sur Mistral quand `AI_PROVIDER` vaut une autre valeur** — écarté : il donnerait une fausse certitude à qui pose cette valeur et masquerait une configuration à corriger.

## Liens

- [Fournisseurs LLM — état, quotas et bascule](../operations/fournisseurs-llm.md)
- [PR #871 — retirer Gemini](https://github.com/ArboreTeam/Arbore/pull/871)
- [PR #556 — implémenter le fournisseur Mistral](https://github.com/ArboreTeam/Arbore/pull/556)
- [`ArboreBackend/mistral_provider.go`](../../../ArboreBackend/mistral_provider.go)
