# Pièces RNCP

Pièces rédigées pour le dossier de certification, relevées le 23/12/2026. Elles synthétisent et renvoient vers la documentation technique du dépôt ([`../fr/README.md`](../fr/README.md)), qui reste la référence. Ces pièces sont en français seulement.

Une valeur introuvable dans le dépôt, sur GitHub ou dans les comptes rendus cités est marquée « à compléter » ou « non mesuré ».

| Pièce | Compétence | Contenu |
|---|---|---|
| [`PLAN_DE_TESTS.md`](PLAN_DE_TESTS.md) | C25 | phases de test dans l'ordre, déclencheurs, critères de passage, ce qui bloque une fusion et ce qui ne la bloque pas |
| [`OUTILS_DE_TEST.md`](OUTILS_DE_TEST.md) | C26 | besoin, outil retenu, raison, alternative écartée |
| [`PLAN_ASSURANCE_QUALITE.md`](PLAN_ASSURANCE_QUALITE.md) | C28 | normes visées, processus, indicateurs datés, accessibilité dans le UI Kit |
| [`HEBERGEMENT.md`](HEBERGEMENT.md) | C30 | choix d'hébergement, justification et limites assumées |
| [`PIPELINE.md`](PIPELINE.md) | C31 | chaîne du code à la production, étapes automatiques et manuelles |
| [`CHANGELOG.md`](CHANGELOG.md) | C31 | historique des versions de l'app et du serveur |
| [`AUDIT_SECURITE.md`](AUDIT_SECURITE.md) | C30, BC06 | audit de sécurité interne du serveur : constats, gravité, préconisation, statut |
| [`AUDIT_ACCESSIBILITE.md`](AUDIT_ACCESSIBILITE.md) | C28 | audit d'accessibilité de l'app iOS : méthode, 18 défauts, statut |

Décisions d'architecture ajoutées avec ces pièces, au même endroit et au même format que les précédentes ([`../fr/decisions/_index.md`](../fr/decisions/_index.md)) :

| ADR | Sujet | Pièces qui s'y appuient |
|---|---|---|
| [0008](../fr/decisions/0008-mistral-single-llm-provider.md) | Mistral AI comme fournisseur d'IA unique | hébergement |
| [0009](../fr/decisions/0009-cloudflare-origin-firewall.md) | Cloudflare devant le serveur, origine limitée à Cloudflare | hébergement, pipeline |
| [0010](../fr/decisions/0010-in-code-intrusion-tests.md) | Tests d'intrusion dans le code plutôt que depuis l'extérieur | plan de tests, outils de test |
| [0011](../fr/decisions/0011-filesystem-model-storage.md) | Modèles 3D servis depuis le disque du serveur | hébergement |

Les comptes rendus d'audit sont versionnés ici : [`AUDIT_SECURITE.md`](AUDIT_SECURITE.md) (sécurité du serveur, 23/12/2026, version expurgée) et [`AUDIT_ACCESSIBILITE.md`](AUDIT_ACCESSIBILITE.md) (app iOS, 21 et 22/12/2026, synthèse). Le test de charge k6 est dans [`../../scripts/charge-k6/`](../../scripts/charge-k6/README.md). Restent hors du dépôt, comme preuves du dossier : l'ATP Epitech, le protocole d'utilisabilité avec SUS et le test de message R1 à R10 (voir [`PLAN_DE_TESTS.md`](PLAN_DE_TESTS.md), section 7).
