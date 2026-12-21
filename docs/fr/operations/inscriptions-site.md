# Inscriptions du site vitrine : conservation, suppression, mesure

Le formulaire de la landing (`https://www.arbore.app`) envoie
`POST /public/inscriptions` au backend de **production**
(`ArboreBackend/inscriptions_site.go`). La route n'a pas de clé d'API, donc
elle écrit toujours dans la base `arbore`, jamais dans `arbore_dev`.

## Ce qui est stocké

| collection | contenu | durée |
|---|---|---|
| `inscriptions_site` | `email` (minuscules), `source` (section du site), `versionConsentement`, `creeLe` | 3 ans après l'inscription (index TTL) |
| `inscriptions_stats` | `jour` (AAAA-MM-JJ, UTC), `source`, `n` | sans limite : aucune donnée personnelle |

`source` vient d'une **liste fermée** (`sourcesInscription` dans
`inscriptions_site.go`) : toute autre valeur devient `inconnue`. Une nouvelle
section du site qui envoie le formulaire doit y être ajoutée avant d'être
publiée, sinon ses inscriptions sont comptées sous `inconnue`.

Ni IP, ni navigateur, ni nom. La limite de débit (10 requêtes par heure et par
IP) garde l'IP **en mémoire** le temps de la fenêtre, sans l'écrire nulle part.

## Purge automatique à 3 ans

L'index `creeLe_1_ttl` (`expireAfterSeconds` = 94 608 000, soit 3 × 365 jours)
est créé au démarrage du backend par `ensureIndexes` (`ArboreBackend/indexes.go`).
MongoDB supprime le document quand `creeLe` a plus de 3 ans ; sa tâche de fond
passe toutes les 60 secondes environ.

Le délai court depuis la **première** inscription : une seconde inscription de
la même adresse ne change rien (`$setOnInsert`). La politique de
confidentialité annonce « au plus 3 ans après notre dernier échange » : la
purge à 3 ans de l'inscription tient cette promesse.

Contrôle :

```sh
mongosh "$URI" --quiet --eval 'db = db.getSiblingDB("arbore");
  printjson(db.inscriptions_site.getIndexes())'
```

L'index `creeLe_1_ttl` doit porter `expireAfterSeconds: 94608000`.

## Supprimer une adresse sur demande

Une demande de désinscription ou d'effacement arrive à **support@arbore.app**
(ou en réponse à l'un de nos messages). Elle se traite à la main, dans le mois
(RGPD, art. 12.3).

Sur la machine de production (voir [`environnements.md`](environnements.md)),
lire l'URI sur le conteneur de prod, jamais dans un `.env` :

```sh
URI=$(sudo docker inspect arbore-prod-backend \
  --format '{{range .Config.Env}}{{println .}}{{end}}' | grep '^MONGODB_URI=' | cut -d= -f2-)
mongosh "$URI" --quiet --eval 'db = db.getSiblingDB("arbore");
  printjson(db.inscriptions_site.deleteOne({email: "adresse@exemple.fr"}))'
```

- Écrire l'adresse **en minuscules** : c'est la forme stockée.
- `deletedCount: 1` confirme la suppression ; `0` veut dire que l'adresse
  n'était pas (ou plus) inscrite. Répondre dans les deux cas.
- `inscriptions_stats` ne contient aucune adresse : rien à y retirer.
- Ne pas noter l'adresse ailleurs (ticket, issue, journal) en traitant la
  demande.

## Mesurer le taux de conversion

- **Numérateur** : la somme de `n` sur la période. Chaque inscription
  acceptée compte, adresse nouvelle ou déjà connue ; le pot de miel n'y
  compte pas, ni les refus (400, 413, 429).

  ```sh
  mongosh "$URI" --quiet --eval 'db = db.getSiblingDB("arbore");
    printjson(db.inscriptions_stats.aggregate([
      {$match: {jour: {$gte: "2026-12-22", $lte: "2027-01-04"}}},
      {$group: {_id: "$source", envois: {$sum: "$n"}}}]).toArray())'
  ```

  Pour les adresses distinctes : `db.inscriptions_site.countDocuments({creeLe: {$gte: ISODate("2026-12-22")}})`.
- **Dénominateur** : les visiteurs de `/` sur la même période, dans Cloudflare
  Web Analytics (sans cookie, déjà présent sur le site).

Le taux est le premier divisé par le second, sur des jours UTC.
