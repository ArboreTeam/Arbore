# VPS Bootstrap — Provisionnement d'un serveur Arbore

Procédure pour reconstruire le backend Arbore sur un VPS vierge.

Ce runbook est conçu pour être exécuté en condition de récupération (la VM
existante est perdue) ou de migration (passage sur un nouveau provider).
Chaque étape est idempotente — la re-jouer sur un système déjà configuré
ne casse rien.

> **Le corps de ce runbook vise Debian 12 bookworm**, la distribution des deux
> piles en service (utilisateur `debian`, maison `/home/debian`, interface
> `ens3`).
>
> | | distribution | utilisateur | maison | interface |
> |---|---|---|---|---|
> | **en service** | Debian 12 bookworm | `debian` | `/home/debian` | `ens3` |
> | **repli, sans trafic** | Fedora 40 Cloud | `fedora` | `/home/debian` | `eth0` |
>
> L'ancienne machine Fedora est encore allumée comme repli au 2026-11-13, mais
> ne sert plus rien. Ses commandes d'installation sont conservées en
> [annexe](#annexe--fedora-40-ancienne-machine), pour qu'un retour en arrière
> reste possible ; tout le reste du runbook leur est commun.
>
> Dans les chemins, **`/home/debian` suit l'utilisateur**. Le code, lui, ne le
> suppose pas — `deploy.sh` dérive `arbore-data/` du répertoire du checkout, et
> les `*_HOST_PATH` du `.env` sont explicites.
>
> Autres hypothèses : `sudo` NOPASSWD, accès SSH par clé publique, IP publique
> routable.

> ⚠️ **Fedora 40 est en fin de vie depuis mai 2025** et ne reçoit plus de mise
> à jour de sécurité. Son annexe documente une machine qu'on éteint, pas un
> choix à reconduire.

---

## Vue d'ensemble

Composants installés à la fin de la procédure :

| Composant | Rôle |
|---|---|
| Docker + Compose | Exécute `arbore-backend` (Go/Gin, `:8080`) et `arbore-web` (Next.js standalone, `:3000`) |
| Nginx | Reverse proxy `:80` + `:443` (TLS, Cloudflare Origin cert) : `api.arbore.app` → `127.0.0.1:8080` (backend) et `web.arbore.app` → `127.0.0.1:3000` (web) |
| MongoDB Atlas | DB hébergée (pas de Mongo local) ; `mongosh` et `mongodump` côté VPS pour cleanup et backups |
| cron | Lance les quatre tâches planifiées de `ops/crontab` (03:00 et 04:00 UTC quotidiennes, 04:00 et 05:00 UTC le dimanche) |
| gh CLI | Utilisé par `cleanup-test-db.sh` (optionnel, fallback curl) |

Le web appelle le backend sur `http://backend:8080` via le réseau Docker
`arbore-net`, depuis son proxy serveur. Ces ports sont exposés sur l'hôte mais leur accès
externe direct est bloqué par le firewall (cf. annexe pare-feu) ; le trafic
public passe par Nginx sur `:80`/`:443`, eux-mêmes restreints aux IP Cloudflare.

---

## 1. Préparation système

**Debian 12**

```bash
sudo apt-get -y update && sudo apt-get -y upgrade
sudo apt-get -y install \
    git curl wget jq vim ca-certificates gnupg \
    cron \
    nginx \
    iptables \
    rsync \
    python3
sudo systemctl enable --now cron
```

`iptables` est explicite : la machine neuve ne l'a pas, et le pare-feu
d'origine en dépend. Debian 12 le fournit adossé à nftables, ce qui convient.

> ⚠️ **Le `nginx` des dépôts Debian ne suffit pas.** Bookworm livre 1.22.1 et y
> restera : la directive `http2 on;` n'existe que depuis 1.25.1, et nos
> configurations l'utilisent. `nginx -t` échoue sur
> `unknown directive "http2"`, et `deploy.sh` restaure alors la configuration
> précédente sans démarrer la pile.

Il faut donc le nginx de l'amont, pour la même raison que Docker plus bas :
le projet suit les binaires officiels, pas les paquets de la distribution.

```bash
curl -fsSL https://nginx.org/keys/nginx_signing.key \
  | sudo gpg --dearmor -o /usr/share/keyrings/nginx-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/nginx-archive-keyring.gpg] http://nginx.org/packages/debian bookworm nginx" \
  | sudo tee /etc/apt/sources.list.d/nginx.list > /dev/null
sudo apt-get -y update
# --force-confnew : le nginx.conf de l'amont n'inclut que conf.d/, ce que nos
# configurations attendent, et c'est la disposition de l'ancienne machine.
sudo DEBIAN_FRONTEND=noninteractive \
  apt-get -y -o Dpkg::Options::=--force-confnew install nginx
```

Deux reliquats du paquet Debian restent ensuite à retirer, sinon `conf.d/`
contient des fichiers que le dépôt ne gère pas :

```bash
sudo rm -f /etc/nginx/conf.d/default.conf   # page d'accueil de l'amont
sudo rm -f /etc/nginx/sites-enabled/default # second « listen 80 default_server »
sudo nginx -t
```

Le second mérite l'explication : le `nginx.conf` de Debian inclut
`sites-enabled/`, et son site par défaut déclare `listen 80 default_server`
— ce que `arbore.conf` déclare aussi. Le `nginx.conf` de l'amont n'inclut que
`conf.d/`, ce qui rend le lien inerte ; on le retire pour qu'il ne redevienne
pas actif à la prochaine réinstallation du paquet Debian.

Le `nginx.conf` de l'amont n'est qu'un point de départ : le premier
`./deploy.sh` le remplace par `ops/nginx/racine/nginx.conf`. Sa seule
différence est le `log_format`, qui journalise les IP tronquées à l'aide de
`ops/nginx/00-journaux-anonymes.conf` (politique de confidentialité 2.7).
Les deux fichiers sont installés ensemble, et aucun réglage n'est à faire à la
main.

> La mise à jour du paquet **arrête nginx et ne le relance pas.** La
> configuration reste valide, le site n'est servi par personne, et jusqu'à
> #652 le déploiement se terminait quand même en vert — ses health checks
> n'interrogent que les conteneurs. `apply_nginx` démarre désormais nginx
> quand il le trouve arrêté.

`gh` n'est pas dans les dépôts Debian ; il est **optionnel**
(`cleanup-test-db.sh` se replie sur `curl`). Pour l'installer :

```bash
sudo mkdir -p -m 755 /etc/apt/keyrings
curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
  | sudo tee /etc/apt/keyrings/githubcli-archive-keyring.gpg > /dev/null
sudo chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
  | sudo tee /etc/apt/sources.list.d/github-cli.list > /dev/null
sudo apt-get -y update && sudo apt-get -y install gh
```

Vérification :

```bash
systemctl is-active cron    # « crond » sur Fedora, cf. annexe
gh --version                # 2.x, si installé

# nginx et iptables vivent dans /usr/sbin, qui n'est PAS dans le PATH d'un
# utilisateur non-root sur Debian — contrairement à Fedora. Un `command -v`
# les dit absents alors qu'ils sont bien là. Vérifier en chemin complet :
/usr/sbin/nginx -v          # nginx/1.22.1
/usr/sbin/iptables --version  # v1.8.9 (nf_tables)
```

Le `(nf_tables)` est attendu : Debian 12 fournit la commande `iptables`
adossée à nftables, et le pare-feu d'origine s'en accommode.

---

## 2. Docker + Compose

Le projet utilise les binaires officiels Docker, compose v2 inclus, et non
les paquets de la distribution.

**Debian 12**

```bash
sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg \
  | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
sudo chmod a+r /etc/apt/keyrings/docker.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/debian $(. /etc/os-release && echo $VERSION_CODENAME) stable" \
  | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
sudo apt-get -y update
sudo apt-get -y install docker-ce docker-ce-cli containerd.io docker-compose-plugin
sudo systemctl enable --now docker
```

Ajouter l'utilisateur au groupe `docker` est **optionnel** ; le projet appelle
`sudo docker` partout (cf. `deploy.sh`), donc on peut s'en passer si on
préfère garder la séparation de privilèges.

Vérification :

```bash
sudo docker --version            # une version s'affiche, pas une erreur
sudo docker compose version      # compose v2 est bien le sous-commande
sudo docker run --rm hello-world # le démon répond et sait tirer une image
```

---

## 3. MongoDB tools (mongosh + mongodump)

`mongodump` vient du paquet `mongodb-database-tools`. Ni lui ni `mongosh` ne
sont dans les dépôts des deux distributions — il faut ajouter celui de MongoDB.

**Debian 12**

```bash
curl -fsSL https://pgp.mongodb.com/server-7.0.asc \
  | sudo gpg --dearmor -o /usr/share/keyrings/mongodb-server-7.0.gpg
echo "deb [signed-by=/usr/share/keyrings/mongodb-server-7.0.gpg] https://repo.mongodb.org/apt/debian bookworm/mongodb-org/7.0 main" \
  | sudo tee /etc/apt/sources.list.d/mongodb-org-7.0.list > /dev/null
sudo apt-get -y update
sudo apt-get -y install mongodb-database-tools mongodb-mongosh
```

Vérification :

```bash
mongosh --version       # 2.8.x
mongodump --version | head -1
```

> **Rien n'installe `mongod`, et c'est voulu** : la base est hébergée chez
> Atlas. Seuls les outils client servent, pour le nettoyage nocturne et les
> instantanés d'avant déploiement.

---

## 3 bis. sops + age — sans eux, rien ne démarre

`deploy.sh` produit chaque `.env` en déchiffrant `ops/secrets/<env>.enc.env`.
**Sans `sops` et `age`, aucun fichier d'environnement n'est écrit et aucun
conteneur ne part.** Le runbook ne les installait pas, alors qu'ils sont le
premier prérequis du déploiement.

**Debian 12**

```bash
sudo apt-get -y install age

# La version est DÉRIVÉE, jamais écrite en dur : un numéro gelé dans une doc
# se périme en silence et renvoie un 404 le jour où on en a besoin.
SOPS_TAG=$(curl -fsSL https://api.github.com/repos/getsops/sops/releases/latest | jq -r .tag_name)
curl -fsSL "https://github.com/getsops/sops/releases/download/${SOPS_TAG}/sops-${SOPS_TAG}.linux.amd64" -o /tmp/sops
sudo install -m 0755 /tmp/sops /usr/local/bin/sops && rm -f /tmp/sops
```

Vérification :

```bash
age --version    # 1.1.1
sops --version   # 3.13.x
```

> **La clé age privée ne s'installe pas, elle se transporte.**
> `deploy.sh` la cherche dans `~/.config/sops/age/arbore-<env>.txt`. C'est le
> seul secret à copier d'une machine à l'autre — tout le reste se régénère
> depuis les fichiers `*.enc.*` du dépôt. Voir `ops/secrets/README.md`, et son
> avertissement sur les retours à la ligne qu'un gestionnaire de mots de passe
> aplatit silencieusement.

---

## 4. Nginx reverse proxy

```bash
sudo tee /etc/nginx/conf.d/arbore.conf > /dev/null << 'EOF'
server {
    listen 80;
    server_name _;

    # Le diagnostic envoie une photo en base64 ; conserver une marge proxy
    # au-dessus de la limite API maximale (10 Mio côté Go).
    client_max_body_size 16m;

    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
    }
}
EOF

sudo nginx -t                # syntaxe OK ?
sudo systemctl enable --now nginx
```

> En production, deux vhosts distincts sont servis derrière Cloudflare :
> `api.arbore.app` → `127.0.0.1:8080` (backend) et `web.arbore.app` →
> `127.0.0.1:3000` (container `arbore-web`). Le bloc ci-dessus est le squelette
> backend (`:80`) ; ajouter un `server { ... server_name web.arbore.app; location / { proxy_pass http://127.0.0.1:3000; ... } }`
> équivalent pour le web, et les directives `:443 ssl` correspondantes.

> HTTPS (issue #121) : **fait**. Le trafic public passe par Cloudflare en
> mode `Full (strict)`. L'origine sert un vhost `:443 ssl http2` avec un
> **Cloudflare Origin Certificate** (`/etc/ssl/cloudflare/origin.{pem,key}`,
> cf. `arbore.conf`) ; nginx écoute en `:80` **et** `:443`, tous deux
> restreints aux IP Cloudflare (cf. annexe pare-feu). L'exception ATS HTTP
> côté iOS a été retirée — l'app ne parle plus qu'en HTTPS à `api.arbore.app`.

---

## 5. Cloner le dépôt et configurer l'environnement

```bash
cd ~                                                      # /home/debian
git clone git@github.com:ArboreTeam/Arbore.git
cd Arbore
```

Si la clé SSH n'est pas encore enregistrée sur le compte GitHub de la
machine, utiliser le clone HTTPS puis remplacer le remote :

```bash
git clone https://github.com/ArboreTeam/Arbore.git
cd Arbore && git remote set-url origin git@github.com:ArboreTeam/Arbore.git
```

---

## 6. Reconstruire le `.env`

Le fichier `/home/debian/Arbore/.env` n'est **jamais commité**. Variables
attendues (sources de vérité indiquées) :

| Variable | Source de vérité | Notes |
|---|---|---|
| `MONGODB_URI` | Atlas → Database → Connect → Drivers | URI prod avec user `arbore_backend_user` |
| `MONGODB_URI_TEST` | Atlas → idem, base `arbore_test`, user `arbore_test_user` | Optionnelle, n'active la DB test que si présente |
| `ARBORE_API_KEY` | GitHub Settings → Secrets → `ARBORE_API_KEY` | Clé applicative trafic prod |
| `ARBORE_API_KEY_TEST` | GitHub Settings → Secrets → `ARBORE_API_KEY_TEST` | Clé qui route vers `arbore_test` |
| `FIREBASE_SERVICE_ACCOUNT_HOST_PATH` | Chemin absolu du JSON Firebase | Voir étape 7 ; monté en lecture seule |
| `MASTER_ENCRYPTION_KEY` | Secret opérateur | Clé 32 octets **encodée en hexadécimal** (64 caractères), pour les jetons Apple. Générer avec `openssl rand -hex 32`. ⚠️ Pas du base64 : `parseMasterEncryptionKey` fait un `hex.DecodeString`. Préférer le fichier, cf. `MASTER_ENCRYPTION_KEY_PATH` |
| `MASTER_ENCRYPTION_KEY_PATH` / `..._HOST_PATH` | Secret opérateur | **Source recommandée** de la clé maître : un fichier plutôt qu'une variable, cf. plus bas |
| `MONGODB_URI_PATH`, `ARBORE_API_KEY_PATH`, `MISTRAL_API_KEY_PATH` (+ `..._HOST_PATH`) | Secret opérateur | Même source fichier, étendue aux secrets restants (#338 constat 4). Laisser vide conserve la variable : la bascule se fait machine par machine |
| `APPLE_TEAM_ID` / `APPLE_KEY_ID` | Apple Developer → Keys | Identifiants de la clé Sign in with Apple |
| `APPLE_SIWA_CLIENT_ID` | Bundle ID | `com.arboreteam.arbore` pour le flux iOS natif |
| `APPLE_SIWA_KEY_HOST_PATH` | Chemin absolu du `.p8` Apple | Fichier `0600`, hors Git |
| `ARBORE_ADMIN_UIDS` | Firebase Authentication | UIDs administrateurs séparés par des virgules |
| `MODELS_HOST_PATH` | Stockage persistant du VPS | Dossier USDZ, indépendant du checkout de code |
| `THUMBNAILS_HOST_PATH` | Stockage persistant du VPS | Dossier de miniatures générées |
| `LEGACY_COMMUNITY_UPLOADS_HOST_PATH` | Stockage persistant du VPS | Conservé uniquement pour l'effacement RGPD |
| `MISTRAL_API_KEY` | admin.mistral.ai → API Keys | **Fournisseur en service** pour `/chat` et `/diagnose` |
| `AI_PROVIDER` | Constante config | `mistral`, seule valeur acceptée depuis le retrait de Gemini. Toute autre fait échouer le démarrage |
| `GIN_MODE` | Constante config | `release` en prod |
| `PORT` | Constante config | `8080` |

Template à recopier :

```bash
cat > /home/debian/Arbore/.env << 'EOF'
# Mongo
MONGODB_URI=mongodb+srv://arbore_backend_user:PASSWORD@arbore.cew6l.mongodb.net/arbore?retryWrites=true&w=majority&appName=Arbore
MONGODB_URI_TEST=mongodb+srv://arbore_test_user:PASSWORD@arbore.cew6l.mongodb.net/arbore_test?retryWrites=true&w=majority&appName=Arbore

# API keys applicatives
ARBORE_API_KEY=arbore_ios_v1_xxxxxxxxxxxxxxxxxxxx
ARBORE_API_KEY_TEST=arbore_test_v1_xxxxxxxxxxxxxxxxxxxx
ARBORE_ADMIN_UIDS=uid_firebase_admin

# Secrets et données persistantes (chemins hôte absolus)
FIREBASE_SERVICE_ACCOUNT_HOST_PATH=/home/debian/arbore-data/secrets/firebase-adminsdk.json
# Clé maître : le fichier est préféré à la variable (cf. encadré ci-dessous).
MASTER_ENCRYPTION_KEY=
MASTER_ENCRYPTION_KEY_PATH=/run/secrets/master-encryption.key
MASTER_ENCRYPTION_KEY_HOST_PATH=/home/debian/arbore-data/secrets/master-encryption.key
APPLE_TEAM_ID=XXXXXXXXXX
APPLE_KEY_ID=XXXXXXXXXX
APPLE_SIWA_CLIENT_ID=com.arboreteam.arbore
APPLE_SIWA_KEY_HOST_PATH=/home/debian/arbore-data/secrets/AuthKey_XXXXXXXXXX.p8
MODELS_HOST_PATH=/home/debian/arbore-data/models
THUMBNAILS_HOST_PATH=/home/debian/arbore-data/models/thumbnails
LEGACY_COMMUNITY_UPLOADS_HOST_PATH=/home/debian/arbore-data/uploads/community
# Origines navigateur autorisées. Vide = CORS désactivé, le bon réglage ici :
# le web appelle l'API via son proxy Next.js côté serveur (#338 constat 5).
CORS_ALLOWED_ORIGINS=

# Fournisseur d'IA. Avant de poser mistral, vérifier sur
# admin.mistral.ai/plateforme/privacy que « Data usage for improving our
# services » ET « Enable Labs models » sont DÉSACTIVÉS : le palier gratuit est
# opté-in à l'entraînement par défaut, et un modèle Labs annule l'opt-out (#555).
AI_PROVIDER=mistral
MISTRAL_API_KEY=...

# Config Gin
GIN_MODE=release
PORT=8080
EOF
chmod 600 /home/debian/Arbore/.env
```

### Clé maître en fichier plutôt qu'en variable

Une variable d'environnement est lisible par `docker inspect` et dans
`/proc/<pid>/environ`. Le projet refuse déjà pour cette raison de charger la clé
Apple `.p8` depuis l'environnement — or `MASTER_ENCRYPTION_KEY` **déchiffre
justement** les refresh tokens Apple : elle était moins protégée que ce qu'elle
protège (#338 constat 4). D'où la source fichier :

```bash
mkdir -p /home/debian/arbore-data/secrets
# Depuis une clé EXISTANTE, reprendre sa valeur telle quelle (ne PAS en générer
# une nouvelle : les tokens déjà chiffrés deviendraient indéchiffrables).
printf '%s' "$MASTER_ENCRYPTION_KEY" > /home/debian/arbore-data/secrets/master-encryption.key
# Première installation uniquement :
#   openssl rand -hex 32 > /home/debian/arbore-data/secrets/master-encryption.key
chmod 600 /home/debian/arbore-data/secrets/master-encryption.key
```

Puis renseigner `MASTER_ENCRYPTION_KEY_PATH` et `MASTER_ENCRYPTION_KEY_HOST_PATH`
dans le `.env`, et vider `MASTER_ENCRYPTION_KEY`. La bascule est réversible :
tant que `MASTER_ENCRYPTION_KEY_PATH` est vide, le backend lit la variable. Un
chemin défini mais **illisible est une erreur** et non un repli silencieux — en
`GIN_MODE=release`, `validateReleaseSecurityConfig` refuse alors le démarrage.

---

## 7. Firebase service account

1. Console Firebase → Project settings → Service accounts → **Generate new
   private key**. Télécharger le JSON.
2. Renommer en `arbore-firebase-adminsdk.json`.
3. Uploader à la racine du dépôt :

```bash
scp arbore-firebase-adminsdk.json debian@<VPS>:/home/debian/Arbore/
chmod 600 /home/debian/Arbore/arbore-firebase-adminsdk.json
```

Le bind mount dans `docker-compose.yml` monte ce fichier en lecture seule dans
`/run/secrets/firebase-adminsdk.json`. Le chemin hôte est fourni par
`FIREBASE_SERVICE_ACCOUNT_HOST_PATH`.

---

## 8. Premier déploiement

Les images sont construites par la CI (`.github/workflows/deploy.yml`) à chaque
push sur `main` et publiées sur ghcr, étiquetées `sha-<commit>`. Le VPS les tire
au lieu de les rebâtir : trois builds coûtaient ~10 min de CPU et plusieurs Go
de couches intermédiaires sur un disque déjà tendu (#425).

L'authentification se fait par **PAT classique appartenant à un compte
machine**, jamais par une App ni par un compte personnel.

Une GitHub App ne fonctionne pas ici : ghcr n'accepte pas les jetons
d'installation d'App et `packages: read` ne donne pas le droit de tirer. C'est
une limitation de plateforme reconnue par GitHub
([discussion #171423](https://github.com/orgs/community/discussions/171423)),
éprouvée sur ce projet le 2026-09-07 — `docker login` réussit, la lecture du
manifeste renvoie 403.

`deploy.sh` lit `GHCR_USER` / `GHCR_TOKEN` dans le `.env` (portée
`read:packages` uniquement, cf. `ops/secrets/README.md`). Absents, le
déploiement ne casse pas : le tirage est tenté en anonyme, puis bascule sur un
build local **en le signalant**.

```bash
cd /home/debian/Arbore
./deploy.sh                   # tire les images, ou builde en repli
sudo docker compose ps        # backend + web → Up (healthy)
```

Pour un premier démarrage à la main, avant que `deploy.sh` ne soit en place :

```bash
export ARBORE_IMAGE_TAG="sha-$(git rev-parse HEAD)"
sudo docker compose pull backend web
sudo -E docker compose up -d
```

Le commit servi est vérifiable sans accès au serveur — c'est ce qui rend une
dérive prod ↔ `main` détectable (#341) :

```bash
curl -s https://api.arbore.app/health | jq -r .commit
```

Health check end-to-end :

```bash
curl -fsS http://localhost:8080/health
# → {"status":"ok","service":"arbore-backend","commit":"<sha>"}
curl -fsS http://localhost:3000/   # web (Next.js)
curl -fsS http://<VPS_IP>/health   # via nginx
```

Le champ `commit` est le SHA git réellement déployé. C'est le seul moyen de
savoir si la production suit `main` :

```bash
curl -s https://api.arbore.app/health | jq -r .commit   # ce qui tourne
git rev-parse origin/main                               # ce qui devrait tourner
```

À partir de maintenant, les déploiements suivants passent par
`./deploy.sh` (qui prend un snapshot Mongo avant chaque rebuild).

**Configuration nginx.** Versionnée dans `ops/nginx/` et appliquée par
`deploy.sh`, validée par `nginx -t` **avant** rechargement — une configuration
fautive interrompt le déploiement sans couper le service en cours.

⚠️ Les **certificats** `/etc/ssl/cloudflare/origin.{pem,key}` restent hors dépôt :
ce sont des secrets. Une machine neuve doit les recevoir avant que les blocs
`listen 443` ne fonctionnent, faute de quoi nginx refusera de démarrer.

⚠️ **Liste blanche MongoDB Atlas.** Un test depuis une machine extérieure indique
que le cluster n'est pas restreint par IP. **À confirmer dans le tableau de bord
Atlas** (*Network Access*) avant toute migration : si une restriction existe, une
machine neuve serait refusée et le backend échouerait au démarrage sur la
connexion Mongo — un symptôme qui n'oriente pas vers sa cause.

**Garde-fou de branche.** `deploy.sh` refuse de déployer si le checkout n'est pas
sur la branche attendue (#384). `git pull --ff-only` suit la branche **courante** :
une branche de travail laissée en place sur la machine serait déployée sans que
rien ne le signale, et la dérive n'apparaîtrait qu'en aval, dans le commit exposé
par `/health`.

La branche attendue est `main` par défaut, et se change par
`ARBORE_DEPLOY_BRANCH` — paramétrable plutôt que codée en dur, pour qu'un
environnement de staging puisse déployer `dev` sans modifier le script (#401) :

```bash
ARBORE_DEPLOY_BRANCH=dev ./deploy.sh
```

**Garde-fou du checkout.** `deploy.sh` refuse de déployer si un fichier **suivi**
par git est modifié — c'est du code non committé, donc une divergence
silencieuse. En revanche il **tolère** deux choses : les fichiers non suivis (ils
ne peuvent pas faire échouer un fast-forward) et les modifications sous
`ArboreBackend/models/`, déclarées comme données hors bande dans
`OUT_OF_BAND_PATHS`. Ces modèles 3D sont regénérés et nettoyés directement sur le
serveur ; les exiger propres rendait `deploy.sh` inutilisable, et les
déploiements le contournaient — en sautant le snapshot Mongo pre-deploy, seul
filet de sécurité puisque Atlas M0 n'a aucun backup automatique (cf. #341).

Les USDZ, miniatures, anciens uploads et secrets sont censés vivre dans
`/home/debian/arbore-data` grâce aux chemins absolus du `.env`, pour qu'un
nouveau checkout de release ne puisse ni les écraser ni les supprimer.

> ✅ **Bascule effectuée le 05/09/2026** (#341 cause 3, #401 étape 2).
> `MODELS_HOST_PATH=/home/debian/arbore-data/models` est défini dans le `.env`
> du VPS, et le conteneur monte bien ce chemin — vérifié par `docker inspect`
> et par comparaison d'empreintes entre le conteneur et un manifeste de
> référence.
>
> Les 38 `.usdz` qui restaient suivis par git ont été retirés du suivi. **Une
> opération git ne peut donc plus modifier ce que l'app télécharge**, ce qui
> était l'objet de #341.

---

## 9. Tâches planifiées et configuration système

> **Rien à installer à la main.** `deploy.sh` applique `ops/` à chaque
> déploiement (étape 2/7) : entrées cron, unités systemd, scripts privilégiés.
> Une modification faite directement sur la machine est **écrasée** au
> déploiement suivant — le dépôt fait autorité.
>
> Pour changer une tâche planifiée : éditer `ops/crontab`, puis déployer.

Contenu appliqué, détaillé dans [`ops/README.md`](../../../ops/README.md) :

| Tâche | Fréquence |
|---|---|
| `menage-docker.sh` (#652) | quotidienne, 03:00 UTC |
| `cleanup-test-db.sh` | quotidienne, 04:00 UTC |
| `cleanup-test-users.sh` (#160) | dimanche 04:00 UTC |
| `reconcile-guests.sh --apply` (#393) | dimanche 05:00 UTC |
| `cf-http-firewall.service` | au démarrage |
| `cf-update-ranges.timer` | dimanche 04:00 UTC |
| `relancer-conteneurs-malades.timer` | toutes les 2 minutes (5 min après le démarrage) : relance un back ou un web « unhealthy », au plus 3 fois par heure et par conteneur, puis abandonne et passe l'unité en échec |

Le crontab précédent est sauvegardé dans `logs/crontab.bak.<horodatage>` avant
tout écrasement.

### Rétention Docker — ce qui a tué la machine précédente

C'est la tâche la moins spectaculaire et la plus nécessaire. Mesure du
2026-10-20 sur l'ancien VPS, disque de 49 Go :

```
Images          184   10,02 Go   dont 9,835 Go recuperables (98 %)
Build Cache     164   23,10 Go   dont 23,10 Go recuperables
```

**34 Go récupérables sur 49**, alors que les vraies données faisaient 14 Go. La
pression sur le disque qui a justifié la migration ne venait donc presque pas
des données.

Et la démonstration n'a pas tardé. Mesure du 2026-11-05 sur la machine
**neuve**, deux semaines après sa mise en service :

```
Build Cache     136   27,80 Go   dont 24,68 Go recuperables
```

Déjà plus de cache que l'ancienne n'en avait jamais accumulé. **Un disque plus
grand sans rétention, c'est un robinet de plus sur une baignoire sans bonde.**

Le cache vient du chemin de **repli** de `deploy.sh`, qui construit localement
quand les images `sha-` ne sont pas encore publiées sur ghcr. Chaque repli
laisse des couches que rien ne reprend jamais : le déploiement suivant tire
l'image depuis ghcr.

| | fenêtre | pourquoi |
|---|---|---|
| cache de compilation | **72 h** | ne sert qu'au repli ; passé quelques jours les images `sha-` sont publiées et il ne sera plus relu |
| images inutilisées | **14 jours** | permet un retour arrière sans retélécharger |

Les deux portent un filtre `until=`, donc **un build en cours n'est jamais
touché** : son cache a zéro heure d'âge. Aucune image utilisée par un conteneur
n'est retirée — c'est une garantie du moteur, pas une précaution du script. Et
rien n'est perdu : une image retirée vit sur ghcr, un cache retiré se
reconstruit.

> Les fenêtres se règlent par `RETENTION_CACHE_HEURES` et
> `RETENTION_IMAGES_HEURES`, utiles pour éprouver le script sans rien
> supprimer : une valeur démesurée le fait tout mesurer et ne rien retirer.

Le journal porte le disque en clair à chaque passage —
`logs/menage-docker.log` — parce que c'est la seule ligne qu'on relira six mois
plus tard pour savoir si la rétention suffit encore.

### Vérifier après un déploiement

```bash
crontab -l
systemctl is-enabled cf-http-firewall.service cf-update-ranges.timer relancer-conteneurs-malades.timer
systemctl is-active relancer-conteneurs-malades.timer   # active : enable ne le démarre pas avant un redémarrage
```

### Réconciliation Firebase ↔ Mongo — première exécution

Le job supprime des données de production sur la foi d'un système externe. **Le
faire tourner en simulation avant de se fier au cron**, qui lui passe `--apply` :

```bash
# Ne supprime rien : compte et journalise.
/home/debian/Arbore/ArboreBackend/scripts/reconcile-guests.sh
```

Quatre gardes le protègent, et il **sort en erreur sans rien supprimer** si
l'une n'est pas satisfaite :

| Garde | Ce qu'elle empêche |
|---|---|
| Fail-closed sur toute erreur Firebase | interpréter « je ne sais pas » comme « supprime » |
| Refus d'une énumération Firebase vide | vider la base si le service account est mauvais |
| Période de grâce de 7 jours | supprimer un compte créé après le snapshot Firebase |
| Simulation par défaut | une suppression déclenchée par inadvertance |

Les journaux ne contiennent que des totaux, jamais d'`uid` : un `uid` est une
donnée personnelle, et le journal a sa propre durée de conservation (#385).

⚠️ **Aucune garde ne protège contre un pointage vers le mauvais projet
Firebase.** Sur un environnement autre que la production, vérifier
`FIREBASE_SERVICE_ACCOUNT_PATH` et `MONGODB_URI` avant tout `--apply`.

---

## 10. Restauration depuis un backup Mongo

`deploy.sh` produit un snapshot dans `backups/daily/` avant chaque
rebuild. Pour restaurer un backup précis (catastrophe, rollback) :

```bash
cd /home/debian/Arbore/backups/daily
ls -lt | head -5                                   # repérer le snapshot voulu
SNAPSHOT="arbore-predeploy-2026-05-13T22-15-06Z"
tar -xzf "${SNAPSHOT}.tar.gz"

source /home/debian/Arbore/.env
mongorestore --uri="$MONGODB_URI" --drop --nsInclude="arbore.*" "$SNAPSHOT/arbore"
```

> `--drop` remplace la DB **prod**. Pour restaurer en `arbore_test`,
> ajouter `--nsFrom='arbore.*' --nsTo='arbore_test.*'` et utiliser
> `MONGODB_URI_TEST`.

---

## 11. Sanity checklist post-bootstrap

Cocher ces points avant de considérer le VPS opérationnel :

- [ ] `systemctl is-active docker cron nginx` → tous `active` (`crond` sur Fedora)
- [ ] `sudo docker compose ps` → `arbore-backend` + `arbore-web` healthy
- [ ] `curl -fsS http://localhost:8080/health` → 200 OK
- [ ] `curl -fsS http://localhost:3000/` → 200 OK (web)
- [ ] `curl -fsS http://<VPS_IP>/health` → 200 OK (via nginx)
- [ ] `mongosh "$MONGODB_URI" --quiet --eval 'db.users.countDocuments()'` → entier > 0
- [ ] `crontab -l` contient les **quatre** entrées, posées par `deploy.sh` depuis `ops/crontab` — jamais à la main
- [ ] `logs/menage-docker.log` existe après 24 h, et la ligne `disque :` montre que la rétention mord
- [ ] `systemctl is-enabled cf-http-firewall.service cf-update-ranges.timer` → `enabled`
- [ ] **`systemctl start cf-update-ranges.service && systemctl is-failed cf-update-ranges.service`
      → `inactive`**, et `/etc/cf-http-firewall/cf-ranges-v4.txt` existe.
      `enabled` ne veut pas dire *qui marche* : sur la machine de migration le
      service échouait à chaque déclenchement depuis trois semaines, faute de
      son répertoire, **sans aucun symptôme** — `cf-http-firewall.sh` retombe
      sur son repli codé en dur, donc le pare-feu restait correct mais figé.
      Un changement de plages chez Cloudflare serait passé inaperçu jusqu'à ce
      que du trafic légitime soit rejeté (#652)
- [ ] `/home/debian/Arbore/scripts/cleanup-test-db.sh` finit en exit 0
- [ ] `ls /home/debian/Arbore/backups/daily/` ne plante pas (le dossier est créé au 1er `deploy.sh`)
- [ ] Une PR de test sur GitHub déclenche la CI ; les tests passent en
      pointant vers `arbore_test`

---

## Annexe — Fedora 40 (ancienne machine)

La machine Fedora 40 n'a plus de trafic depuis la bascule du 2026-11-04 et
reste allumée comme repli. Ces commandes sont conservées pour ce seul cas :
elles ne doivent servir qu'à remonter cette machine-là, jamais à en
provisionner une neuve — Fedora 40 est en fin de vie depuis mai 2025.

Le reste du runbook (nginx, `.env`, Firebase, déploiement, sauvegardes,
pare-feu) est commun aux deux distributions ; seul le gestionnaire de
paquets change, et `crond` y remplace `cron`.

### Pour l'étape « 1. Préparation système »

**Fedora 40**

```bash
sudo dnf -y update
sudo dnf -y install \
    git curl wget jq vim \
    cronie crontabs \
    nginx \
    gh \
    python3
sudo systemctl enable --now crond
```

### Pour l'étape « 2. Docker + Compose »

**Fedora 40**

```bash
sudo dnf -y install dnf-plugins-core
sudo dnf-3 config-manager --add-repo https://download.docker.com/linux/fedora/docker-ce.repo
sudo dnf -y install docker-ce docker-ce-cli containerd.io docker-compose-plugin
sudo systemctl enable --now docker
```

### Pour l'étape « 3. MongoDB tools (mongosh + mongodump) »

**Fedora 40**

```bash
sudo tee /etc/yum.repos.d/mongodb-org-7.0.repo > /dev/null << 'EOF'
[mongodb-org-7.0]
name=MongoDB Repository
baseurl=https://repo.mongodb.org/yum/redhat/9/mongodb-org/7.0/x86_64/
gpgcheck=1
enabled=1
gpgkey=https://pgp.mongodb.com/server-7.0.asc
EOF

sudo dnf -y install mongodb-database-tools mongodb-mongosh
```

### Pour l'étape « 3 bis. sops + age — sans eux, rien ne démarre »

**Fedora 40**

```bash
sudo dnf -y install age
SOPS_TAG=$(curl -fsSL https://api.github.com/repos/getsops/sops/releases/latest | jq -r .tag_name)
curl -fsSL "https://github.com/getsops/sops/releases/download/${SOPS_TAG}/sops-${SOPS_TAG}.linux.amd64" -o /tmp/sops
sudo install -m 0755 /tmp/sops /usr/local/bin/sops && rm -f /tmp/sops
```

---
## Annexe — Pare-feu / cloud provider

Selon le provider, le pare-feu au niveau de la VM peut être géré par :

- **`cf-http-firewall.service`** (en place sur la VM actuelle) : règles
  `iptables` qui restreignent `:80` **et** `:443` aux seules **IP Cloudflare**
  (chaîne `CF-HTTP`, plages auto-rafraîchies chaque semaine par
  `cf-update-ranges.timer` avec validation + rollback) et **bloquent l'accès
  externe direct** à `:8080`/`:8000` (chaîne `DOCKER-USER`, v4 + v6, scope
  `eth0`). En IPv6, la chaîne `ARBORE-IN6`, en tête d'`INPUT`, ne laisse
  entrer sur l'hôte que SSH, l'ICMPv6 et les réponses aux connexions sortantes :
  sans elle, tout service écoutant sur `[::]` était joignable (audit du
  2026-12-23). Script : `/usr/local/sbin/cf-http-firewall.sh`.
- Les règles "Network" du dashboard cloud (Oracle Cloud, OVH, etc.), le cas échéant.

Ports publics : **22** (SSH), **80** et **443** (via nginx, **Cloudflare-only**).
**Ne PAS exposer** `:8080`, `:8000` ni `:3000` : joignables uniquement en
localhost (via nginx pour `:8080` et `:3000`) et en inter-conteneurs — l'accès
externe direct est bloqué par le firewall ci-dessus.

---

### Pointer l'app iOS vers dev

Le projet Xcode porte **trois** configurations de build :

| Configuration | Backend | Usage |
|---|---|---|
| `Debug` | `api.arbore.app` | débogage **contre la production** — reproduire un bug de bêta-testeur |
| `Dev` | `api-dev.arbore.app` | développement courant |
| `Release` | `api.arbore.app` | archive TestFlight |

Une troisième configuration plutôt que « Debug = dev » : sans elle, on perdrait
la possibilité de déboguer contre la production, qui est le seul moyen de
reproduire fidèlement un incident remonté par un utilisateur.

**Mise en place, une fois :**

```bash
cp ArboreUi/Secrets.dev.xcconfig.example ArboreUi/Secrets.dev.xcconfig
sops ops/secrets/dev.enc.env   # y lire ARBORE_API_KEY
```

Renseigner `ARBORE_API_KEY` avec cette valeur. Le fichier est gitignoré.

> La source est bien **`dev.enc.env`**, pas la variable `ARBORE_API_KEY_TEST` de
> la production. Les deux portent la même valeur aujourd'hui — dev en est
> dérivé — mais ce sont deux réglages indépendants : le jour où l'un est tourné
> sans l'autre, seule `dev.enc.env` dit ce que le backend de dev accepte.

**À l'usage :** sélectionner le schéma **« ArboreUi Dev »** dans Xcode avant de
lancer sur l'appareil. Le schéma `ArboreUi` reste sur la production.

Sentry est laissé vide en dev : sans DSN il ne démarre pas, et les événements de
test ne polluent pas les rapports de production.

## Releases — déployer une cible figée plutôt qu'une branche

`main` est une cible **mouvante** : « déployer main » ne désigne pas la même
chose selon l'heure. Une release nomme un artefact précis, ce qui rend le retour
arrière évident — on redéploie `v1.2.0`, on ne cherche pas un SHA dans un
journal.

### Publier une release

```bash
git checkout main && git pull
git tag -a v1.2.0 -m "Accès invité, tirage d'images"
git push origin v1.2.0
```

Deux workflows réagissent : `deploy.yml` publie les images étiquetées `1.2.0`,
`1.2` et `sha-<commit>` ; `release.yml` crée la release GitHub avec ses notes.

### Déployer une release

```bash
cd /home/debian/Arbore
ARBORE_DEPLOY_TAG=v1.2.0 ./deploy.sh
```

Le checkout passe en HEAD détachée sur l'étiquette. Pas de `git pull` : il n'a
pas de sens hors d'une branche, et une release ne doit pas bouger.

### Revenir en arrière

```bash
ARBORE_DEPLOY_TAG=v1.1.0 ./deploy.sh
```

C'est tout. L'image de `v1.1.0` existe encore : la rétention conserve
**indéfiniment** les versions portant une étiquette `v*`, et ne purge que les
`sha-` de branche au-delà des dix plus récentes (#442).

### Revenir au suivi de branche

```bash
git checkout main && ./deploy.sh
```

Le mode branche est le défaut ; il suffit de ne pas définir `ARBORE_DEPLOY_TAG`.

## Environnement de dev — seconde pile sur la même machine

Depuis #434, la machine porte deux piles indépendantes. Elles partagent le
noyau, le disque et le projet Firebase ; elles ne partagent **ni la version
déployée, ni les ports, ni le fichier d'environnement**.

| | production | dev |
|---|---|---|
| Checkout | `/home/debian/Arbore-prod` | `/home/debian/Arbore` |
| Branche | `main` | `dev` |
| Projet compose | `arbore-prod` | `arbore-dev` |
| Conteneurs | `arbore-prod-*` | `arbore-dev-*` |
| Ports | 8080 / 3000 | 8081 / 3001 |
| Fichier d'environnement | `.env` | `.env.dev` |
| Base Mongo | `arbore` | `arbore_dev` |
| Clé age | `arbore-prod.txt` | `arbore-dev.txt` |

> Relevé le 2026-11-13. Trois valeurs de ce tableau étaient fausses depuis la
> bascule : les deux checkouts (la production est dans `Arbore-prod`, dev dans
> `Arbore` — l'inverse de l'ancienne machine), la base de dev (`arbore_dev` et
> non `arbore_test`, qui est la base des tests d'intégration), et une troisième
> colonne de ports `8000 / 8001` qui était celle du générateur IA, déposé le
> 2026-09-20 (#558).

**Un checkout par environnement est nécessaire, pas confortable** :
`deploy.sh` calcule l'étiquette d'image depuis `git rev-parse HEAD`. Un checkout
partagé ferait déployer le même commit des deux côtés, ce qui annulerait
l'intérêt d'avoir deux environnements.

Déployer dev :

```bash
cd /home/debian/Arbore
ARBORE_ENV=dev ARBORE_DEPLOY_BRANCH=dev ./deploy.sh
```

Vérifier que les deux servent bien des commits distincts :

```bash
curl -s http://localhost:8080/health | jq -r .commit   # prod
curl -s http://localhost:8081/health | jq -r .commit   # dev
```

**Un environnement non primaire ne touche pas à la configuration hôte** —
crontab, unités systemd, nginx. Le crontab est rendu avec le chemin du checkout
courant : appliqué depuis `Arbore-dev`, il ferait pointer les tâches de la
production vers ce répertoire, job de réconciliation compris. Seul
`ARBORE_PRIMARY_ENV` (défaut `prod`) les applique.

## Annexe — Rotation des secrets

En cas de fuite (cf. historique des issues #117, #119) :

1. **API key applicative** : générer une nouvelle valeur, mettre à jour
   `ARBORE_API_KEY` dans `.env`, redéployer (`sudo docker compose up -d
   backend`). Mettre à jour `Secrets.xcconfig` côté iOS et les secrets
   GitHub Actions.
2. **MongoDB user** : Atlas → Database Access → Edit → nouveau password.
   Mettre à jour `MONGODB_URI` dans `.env`, redéployer.
3. **Firebase service account** : Console Firebase → révoquer la clé
   compromise, en générer une nouvelle, remplacer le JSON sur le VPS,
   redéployer.
4. **Re-scanner l'historique git** avec `gitleaks detect --config
   .gitleaks.toml` pour s'assurer que la nouvelle valeur n'est pas, à son
   tour, dans un commit.
