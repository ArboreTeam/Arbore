# Test de charge k6 du back Arbore, en local seulement

Scénario écrit et mesuré le 23/12/2026 : résultats dans [`RESULTATS.md`](RESULTATS.md). Il se lance à la main, hors CI.

Le scénario vise **uniquement un back lancé sur la boucle locale (127.0.0.1)**, avec une base Mongo jetable. Il ne touche **jamais** la production, le dev, Atlas, Firebase, Mistral, Sentry ni aucun service tiers. `scenario.js` refuse de démarrer si `BASE_URL` n'est pas `http://127.0.0.1:<port>`.

Fichiers :
- `scenario.js` : le scénario k6 (3 routes, 4 phases) ;
- `seed.js` : données synthétiques (123 plantes, 20 jardins), qui refuse de tourner ailleurs que sur `127.0.0.1/arbore_k6` ;
- ce `README.md` ;
- `RESULTATS.md` : la mesure du 23/12/2026 et ses limites.

---

## Pas de « Mongo simulé » pour un serveur qui tourne

Le Mongo simulé des tests Go (`mtest`) n'existe **qu'à l'intérieur de `go test`**. Il remplace le pilote dans un test unitaire et ne peut pas servir un back lancé comme un vrai serveur. Le back exige un `MONGODB_URI` au démarrage et s'arrête sans.

**L'équivalent le plus proche est un MongoDB jetable en conteneur, sur la boucle locale.**
- Il démarre vide.
- On le remplit avec `seed.js` (données inventées).
- On le détruit à la fin avec `docker rm -f`.
- Aucune donnée réelle, aucun accès à Atlas.

---

## Deux pièges du back local, et comment le scénario les évite

**1. Le back charge `ArboreBackend/.env` pour chaque variable absente.**
- Sur un poste de développement, ce fichier contient de vraies valeurs (`MONGODB_URI`, `FIREBASE_SERVICE_ACCOUNT_PATH`, `MISTRAL_API_KEY`, clés Apple…).
- Lancé depuis `ArboreBackend/`, le back récupérerait toute variable qu'on aurait oubliée, et pourrait se connecter à de vrais services.
- **Parade :**
  - on compile le binaire, puis on le lance **depuis un dossier vide** ;
  - on passe par **`env -i`**, qui vide l'environnement ;
  - on fournit seulement les variables listées plus bas.

**2. Sans Firebase, toutes les requêtes ont le même utilisateur.**
- Hors mode release, si Firebase n'est pas configuré, le back accepte n'importe quel jeton et pose l'uid fixe `unauthenticated` (mode « dev only », refusé en production).
- Le limiteur de l'API authentifiée (120 requêtes/min **par utilisateur**, codé en dur) compte donc **toutes** les requêtes de k6 ensemble.
- Conséquence : on ne peut pas mesurer la **capacité** de `/plants` ou `/gardens` au-delà de 120 requêtes/min sans recevoir des 429. Le scénario sépare donc :
  - la **latence sous la limite** ;
  - la **tenue du limiteur** en rafale ;
  - la **capacité brute** sur `/health`, qui n'a pas de limiteur.

  Pour une vraie mesure de capacité de `/plants`, il faudrait l'une des deux options de la fin de ce document. Elles sont **à décider**.

---

## Le scénario

| Phase | Route | Charge | Ce qu'on mesure | Seuils (échec si dépassés) |
|---|---|---|---|---|
| **A. Socle** (0 → 4 min 30) | `GET /health` | Montée de 10 à **300 requêtes/s**, palier d'une minute | Capacité brute de Gin et du réseau, sans base ni limiteur | p95 < 50 ms ; p99 < 150 ms ; < 0,1 % d'erreurs |
| **B. Catalogue** (0 → 5 min, en parallèle) | `GET /plants?lang=fr` | **72 requêtes/min**, constant | Latence de la route la plus utilisée : clé API, auth, limiteur, lecture de 123 documents, composition du catalogue | p95 < 250 ms ; 0 erreur ; 123 entrées par réponse |
| **C. Jardins** (0 → 5 min, en parallèle) | `GET /gardens` | **36 requêtes/min**, constant (B + C = 108/min, sous la limite de 120) | Lecture filtrée par utilisateur et triée | p95 < 150 ms ; 0 erreur |
| **Limite** (6 min 30 → 7 min 30) | `GET /plants?lang=fr` | **5 requêtes/s** (300/min), une fois la fenêtre précédente passée | Le limiteur tient sous concurrence : environ 120 réponses 200 et environ 180 réponses 429, sans 5xx, avec des refus rapides | 200 ou 429 seulement ; p95 des 429 < 20 ms |

Durée totale : environ 7 min 30. Les seuils sont des **premières valeurs** : à ajuster après une première mesure, et à noter dans le dossier avec la machine utilisée.

Pourquoi ces trois routes :
- **`/plants`** est l'appel le plus fréquent : chaque ouverture du catalogue ou de l'assistant de création ;
- **`/gardens`** est appelé à chaque retour à l'accueil ;
- **`/health`** donne le plafond de la pile HTTP seule, qui sert de référence pour lire les deux autres.

`/chat` et `/diagnose` sont **exclus volontairement** : ils appellent Mistral. Les inclure demanderait un faux Mistral local (le back sait changer d'adresse avec `MISTRAL_BASE_URL`). C'est possible plus tard, mais ce n'est pas proposé ici.

---

## Mode opératoire

Prérequis : Docker, Go (version de `ArboreBackend/go.mod`), `mongosh`, `k6` (`brew install k6`).

```sh
# 0. Dossiers de travail hors du dépôt
DEPOT="$(git rev-parse --show-toplevel)"
TRAVAIL="$(mktemp -d)/run-$(date +%Y%m%d-%H%M)"
mkdir -p "$TRAVAIL/bin" "$TRAVAIL/vide"

# 1. Mongo jetable, lié à la boucle locale uniquement
docker run -d --rm --name arbore-k6-mongo -p 127.0.0.1:27017:27017 mongo:7

# 2. Données synthétiques
mongosh "mongodb://127.0.0.1:27017/arbore_k6" "$DEPOT/scripts/charge-k6/seed.js"

# 3. Compiler le back (sans rien modifier dans le dépôt)
( cd "$DEPOT/ArboreBackend" && go build -o "$TRAVAIL/bin/arbore-back" . )

# 4. Lancer le back depuis un dossier VIDE, environnement VIDÉ
cd "$TRAVAIL/vide"
test ! -e .env || { echo "STOP : un .env traîne ici"; exit 1; }
env -i PATH="/usr/bin:/bin" HOME="$TRAVAIL/vide" \
  GIN_MODE=test \
  PORT=18080 \
  MONGODB_URI="mongodb://127.0.0.1:27017" \
  MONGODB_DB=arbore_k6 \
  ARBORE_API_KEY=cle-locale-k6 \
  "$TRAVAIL/bin/arbore-back" > "$TRAVAIL/back.log" 2>&1 &
echo $! > "$TRAVAIL/back.pid"
sleep 3
grep -E "Sentry désactivé|auth Firebase désactivée|Serveur démarré" "$TRAVAIL/back.log"
# Les trois lignes doivent apparaître : Sentry et Firebase désactivés, serveur sur 18080.
curl -fsS http://127.0.0.1:18080/health

# 5. Le test
cd "$TRAVAIL"
k6 run -e BASE_URL=http://127.0.0.1:18080 -e API_KEY=cle-locale-k6 \
  "$DEPOT/scripts/charge-k6/scenario.js" | tee k6.txt

# 6. Ménage
kill "$(cat "$TRAVAIL/back.pid")"
docker rm -f arbore-k6-mongo
```

**Notes sur le mode opératoire :**
- `ARBORE_API_KEY=cle-locale-k6` est une valeur **inventée**, valable seulement pour ce back local. Ce n'est pas une clé du projet.
- Le back écoute sur toutes les interfaces du Mac (`:18080`), car le code ne sait pas se limiter à la boucle locale. Le pare-feu de macOS doit être actif, ou le test doit se faire hors d'un réseau partagé. Le Mongo, lui, n'écoute que sur 127.0.0.1.
- Les variables d'IA (`AI_PROVIDER`, `MISTRAL_API_KEY`) restent absentes. D'après le code, le back démarre quand même : la clé n'est vérifiée qu'à l'appel de `/chat` ou `/diagnose`, que le scénario n'appelle pas. Aucune requête ne part donc vers Mistral. Si le back refusait malgré tout de démarrer, on s'arrête et on lit le message, **sans** reprendre les valeurs du `.env`.
- k6 et le back tournent sur la **même machine** : les chiffres mesurent le Mac, pas le VPS. Pour le dossier, on note le modèle de Mac, la charge à vide et la version du commit.
- **Ne pas lancer pendant une compilation Xcode** : les chiffres mesureraient la compilation.
- La mesure du 23/12/2026 a lancé le back dans un conteneur, port publié sur 127.0.0.1 seulement, pour qu'il ne soit pas joignable depuis le réseau local (voir `RESULTATS.md`).

---

## Résultats attendus et lecture

`k6.txt` et `resultat-k6.json` donnent, pour chaque phase :
- les percentiles de latence (p50, p90, p95, p99) ;
- le taux d'erreurs ;
- le débit atteint ;
- les seuils réussis ou échoués.

Pour le dossier BC05, on rapporte :
- le plafond de `/health` (le débit où la p95 dépasse 50 ms) ;
- la latence de `/plants` et de `/gardens` sous la charge réelle attendue ;
- la preuve que le limiteur tient en rafale : nombre de 200 et de 429 dans la minute.

---

## Pour mesurer la vraie capacité de `/plants` (non retenu à ce jour)

| Option | Principe | Coût et risque |
|---|---|---|
| **1. Limites configurables hors release** | Une PR qui lit les limites du limiteur dans des variables d'environnement, **seulement** quand `GIN_MODE` n'est pas `release` (valeurs actuelles par défaut) | Petite PR testable. Risque : une erreur de garde exposerait la prod à des limites relevées, d'où un test unitaire de la garde |
| **2. Émulateur Firebase Auth local** | `firebase emulators:start --only auth` (logiciel local, sans appel au service Firebase), un jeton par utilisateur virtuel, donc un compteur par utilisateur | Le SDK Go sait viser l'émulateur (`FIREBASE_AUTH_EMULATOR_HOST`), mais le back exige aussi un fichier de compte de service au démarrage : à vérifier avec un compte factice. Plus long à monter |
