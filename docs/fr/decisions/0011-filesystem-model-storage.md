# ADR 0011 — Modèles 3D servis depuis le disque du serveur plutôt que depuis R2

- **Statut** : Accepted
- **Date** : 2026-10-21 (PR #656)
- **Décideurs** : Équipe Arbore

## Contexte

Le back sert les modèles 3D (USDZ) et les photos de fiche. Il sait les lire sur le disque (`filesystem`) ou dans un stockage objet compatible S3 (`r2`, `s3`). La production était passée sur Cloudflare R2 le 2026-09-11 : R2 ne facture pas la sortie, ce qui convient à une app qui télécharge des modèles lourds.

Le palier gratuit de R2 plafonne à 10 Go, alors que les modèles vont dépasser 30 Go.

Facteurs de décision :

- coût : rester dans des offres gratuites tant que le projet n'a pas de revenus ;
- volume prévu des modèles ;
- simplicité d'exploitation : pas d'URL signée ni de second service à surveiller.

## Décision

**La production et le dev servent les modèles depuis le disque du VPS** (`STORAGE_PROVIDER=filesystem`, chemin `MODELS_HOST_PATH`). La configuration R2 est conservée en repli, documentée avec l'ordre de migration à suivre pour y revenir.

## Conséquences

### Positives

- Aucun plafond de 10 Go ni coût de stockage objet.
- Le back répond directement, sans redirection vers une URL signée.

### Négatives

- La bande passante des téléchargements passe par le VPS.
- Les modèles sont hors dépôt et déployés à part : ils dépendent du disque d'une seule machine.
- La place disque du VPS devient une contrainte à surveiller.

## Alternatives considérées

- **Rester sur R2** — écarté : son palier gratuit plafonne à 10 Go pour plus de 30 Go de modèles prévus. La configuration est gardée en repli.

## Liens

- [Stockage des assets](../operations/stockage-assets.md)
- [PR #656 — sortir la production de R2](https://github.com/ArboreTeam/Arbore/pull/656)
