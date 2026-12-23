#!/usr/bin/env bash
#
# deploy.sh — Déploiement automatisé d'Arbore (backend + web) sur le VPS.
#
# Enchaîne :
#   1. git pull --ff-only, ou checkout d'une release (ARBORE_DEPLOY_TAG)
#   2. mongodump pre-deploy → backups/daily/arbore-predeploy-<ISO>.tar.gz
#   3. rotation des snapshots > 14 jours
#   4. tirage des images ghcr (repli : build local)
#   5. docker compose up -d  (backend + web + profils declares par ARBORE_PROFILS),
#      puis releve des conteneurs en marche sur une image perimee
#   6. health check backend (/health) + web, sur les ports de $ARBORE_ENV
#
# Codes de sortie :
#   0   succès
#   1   git pull, build, up, ou health check ont échoué
#   2   mongodump pre-deploy a échoué (refuse de continuer sans backup)
#   3   prérequis manquants (mongodump, docker, MONGODB_URI dans .env)
#
# À exécuter depuis la racine du dépôt sur le VPS, idéalement via SSH.
# Voir https://github.com/ArboreTeam/Arbore/issues/155 pour le contexte.
#

set -euo pipefail

# Couleurs ANSI (no-op si stdout n'est pas un terminal)
if [ -t 1 ]; then
    GREEN='\033[0;32m'; BLUE='\033[0;34m'; YELLOW='\033[1;33m'
    RED='\033[0;31m'; NC='\033[0m'
else
    GREEN=''; BLUE=''; YELLOW=''; RED=''; NC=''
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# Empreinte du script avant tout pull, pour détecter qu'il s'est mis à jour
# lui-même (cf. do_git_pull).
SELF_SHA_BEFORE_PULL="$(sha256sum "$0" 2>/dev/null | cut -d" " -f1 || echo unknown)"

# Arguments du script capturés au niveau global : `do_git_pull` est appelée
# sans paramètres, donc `$@` y serait vide et la ré-exécution les perdrait.
SCRIPT_ARGS=("$@")

SNAPSHOT_DIR="$SCRIPT_DIR/backups/daily"
SNAPSHOT_RETENTION_DAYS=14
# Préfixe de privilège isolé du reste de la commande : il faut pouvoir insérer
# une assignation de variable APRÈS `sudo`, car sudo réinitialise
# l'environnement — un préfixe `VAR=val sudo …` est silencieusement perdu
# (vérifié sur le VPS). Vider ce tableau suffit si docker tourne sans sudo.
DOCKER_PRIVILEGE=( sudo )

# ───── L'utilisateur réel derrière `sudo` ─────────────────────────────────
#
# Ce script se lance sous `sudo`, et `sudo` fait DEUX choses qui ont chacune
# produit une panne silencieuse (#690) :
#
#   1. il remplace `$HOME` par `/root`. `apply_secrets` y cherchait la clé age,
#      ne la trouvait pas, AVERTISSAIT puis rendait 0 — le déploiement
#      s'annonçait « terminé » en tournant sur les ANCIENS secrets. Relevé le
#      2026-11-02 : `ARBORE_INTERNAL_KEY` valait zéro caractère dans le
#      conteneur, et les routes concernées répondaient 503 ;
#
#   2. il fait écrire les fichiers par root. `git pull` déposait donc des
#      objets root dans un dépôt appartenant à l'utilisateur — 167 entrées sur
#      1021. Le déploiement continuait de fonctionner, root écrivant partout ;
#      la panne n'apparaissait qu'au premier `git pull` fait À LA MAIN, soit
#      exactement quand on veut mettre à jour sans redéployer toute la pile.
#
# Les deux viennent de la même cause, d'où une seule correction : retrouver
# l'utilisateur réel et travailler sous son identité pour ce qui lui
# appartient.
UTILISATEUR_REEL="${SUDO_USER:-$(id -un)}"
FOYER_REEL="$(getent passwd "$UTILISATEUR_REEL" 2>/dev/null | cut -d: -f6 || true)"
[ -n "$FOYER_REEL" ] || FOYER_REEL="$HOME"

# git sous l'identité du propriétaire du checkout.
#
# N'intervient QUE si l'on est root et que l'utilisateur réel ne l'est pas :
# lancé sans sudo, le script garde son comportement d'avant, à l'octet près.
git_reel() {
    if [ "$(id -u)" -eq 0 ] && [ "$UTILISATEUR_REEL" != "root" ]; then
        sudo -u "$UTILISATEUR_REEL" git "$@"
    else
        git "$@"
    fi
}
# Un projet compose PAR ENVIRONNEMENT (#434). Sans nom de projet, compose le
# déduit du nom du répertoire — identique pour les deux piles, qui se
# recycleraient mutuellement : démarrer dev arrêterait la production, sans
# qu'aucune commande n'échoue.
ARBORE_ENV="${ARBORE_ENV:-prod}"
COMPOSE_PROJECT="arbore-$ARBORE_ENV"

# Un fichier d'environnement PAR déploiement. Les deux piles partagent le
# répertoire, donc le `.env` unique d'avant : un déploiement dev y aurait écrit
# ses valeurs, et la production les aurait reprises à son redémarrage suivant.
#
# La production garde `.env` tel quel — pas de migration, pas de risque sur
# l'existant. Les autres environnements prennent `.env.<nom>`.
if [ "$ARBORE_ENV" = "prod" ]; then
    ENV_FILE="$SCRIPT_DIR/.env"
else
    ENV_FILE="$SCRIPT_DIR/.env.$ARBORE_ENV"
fi

# ARBORE_ENV est passée en ARGUMENT de sudo, pas exportée : sudo efface
# l'environnement. Un simple `export` n'atteindrait jamais compose, et
# `container_name` résoudrait toujours vers `arbore-prod-…` — déployer dev
# recyclerait donc les conteneurs de PRODUCTION, sans qu'aucune commande
# n'échoue. Même raison que pour GIT_COMMIT et ARBORE_IMAGE_TAG.
DOCKER_COMPOSE=( "${DOCKER_PRIVILEGE[@]}" ARBORE_ENV="$ARBORE_ENV" docker compose -p "$COMPOSE_PROJECT" --env-file "$ENV_FILE" )

step() { printf '%b[%s/7]%b %s\n' "$YELLOW" "$1" "$NC" "$2"; }
ok()   { printf '%b✅ %s%b\n' "$GREEN" "$1" "$NC"; }
fail() { printf '%b❌ %s%b\n' "$RED" "$1" "$NC" >&2; }
warn() { printf '%b⚠️  %s%b\n' "$YELLOW" "$1" "$NC"; }

banner() {
    printf '%b========================================%b\n' "$BLUE" "$NC"
    printf '%b  Arbore — Déploiement Auto             %b\n' "$BLUE" "$NC"
    printf '%b========================================%b\n' "$BLUE" "$NC"
    echo
}

# ───── Prérequis ──────────────────────────────────────────────────
require_prereqs() {
    local missing=0
    if ! command -v mongodump >/dev/null 2>&1; then
        fail "mongodump introuvable — installe mongodb-database-tools"
        missing=1
    fi
    if ! command -v docker >/dev/null 2>&1; then
        fail "docker introuvable"
        missing=1
    fi
    # Le fichier d'environnement peut légitimement ne pas exister encore :
    # c'est `apply_secrets`, à l'étape 2, qui le produit en déchiffrant
    # `ops/secrets/<env>.enc.env`. Exiger sa présence ici rendait impossible
    # l'AMORÇAGE d'un environnement — le script refusait de démarrer sur la
    # chose qu'il allait créer, ce qui contredisait le critère de #401 §1
    # (« git clone, fournir les secrets, déployer »).
    #
    # On accepte donc l'une OU l'autre des deux sources. Si aucune n'est là,
    # rien ne pourra produire la configuration et l'échec est justifié.
    local enc_source="$SCRIPT_DIR/ops/secrets/$ARBORE_ENV.enc.env"
    local age_key="${SOPS_AGE_KEY_FILE:-$HOME/.config/sops/age/arbore-$ARBORE_ENV.txt}"
    if [ ! -f "$ENV_FILE" ]; then
        if [ -f "$enc_source" ] && [ -f "$age_key" ]; then
            warn "$(basename "$ENV_FILE") absent — sera produit par apply_secrets depuis $(basename "$enc_source")"
        else
            fail "$(basename "$ENV_FILE") manquant, et rien pour le produire"
            [ -f "$enc_source" ] || fail "  → $(basename "$enc_source") introuvable"
            [ -f "$age_key" ] || fail "  → clé age introuvable ($age_key)"
            missing=1
        fi
    fi
    [ "$missing" -eq 0 ] || exit 3
}

# ───── [1/7] Git pull ─────────────────────────────────────────────
#
# Données hors bande : fichiers que git suit encore (ils ont été committés avant
# que la règle `.gitignore` n'existe) mais qui sont en réalité gérés directement
# sur le serveur — les modèles 3D sont regénérés et nettoyés en place.
#
# Historiquement le garde-fou refusait tout checkout non vierge. Comme ces
# fichiers sont modifiés en permanence, `deploy.sh` était inutilisable en
# pratique : les déploiements le contournaient à la main, et sautaient donc le
# `mongodump` pre-deploy — le seul filet de sécurité, Atlas M0 n'ayant aucun
# backup automatique. Le garde-fou distingue maintenant les modifications de
# code (bloquantes) des données hors bande (attendues). Cf. #341.
OUT_OF_BAND_PATHS=( "ArboreBackend/models/" )

# is_out_of_band <chemin> — vrai si le chemin est sous un préfixe hors bande.
is_out_of_band() {
    local path="$1" prefix
    for prefix in "${OUT_OF_BAND_PATHS[@]}"; do
        case "$path" in "$prefix"*) return 0 ;; esac
    done
    return 1
}

do_git_pull() {
    step 1 "Git pull..."

    # Garde-fou de branche (#384). `git pull --ff-only` suit la branche COURANTE
    # du checkout : si quelqu'un en laisse une autre en place sur la machine, le
    # script la déploierait sans rien signaler. La dérive ne serait visible qu'en
    # aval, par le commit exposé dans /health.
    #
    # Paramétrable plutôt que codé en dur : #401 vise plusieurs environnements,
    # et une machine de staging déploierait légitimement `dev`. La production ne
    # définit pas la variable et refuse donc tout sauf `main`.
    # Deux modes de déploiement, exclusifs.
    #
    #   BRANCHE  (défaut)  suit la tête de `main` — le flux quotidien
    #   RELEASE  ARBORE_DEPLOY_TAG=v1.2.0 — déploie une étiquette figée
    #
    # Le mode release existe parce qu'une branche est une cible MOUVANTE :
    # « déployer main » ne désigne pas la même chose selon l'heure. Une release
    # nomme un artefact précis, ce qui rend le retour arrière évident — on
    # redéploie `v1.2.0`, on ne cherche pas un SHA dans un journal.
    local deploy_tag="${ARBORE_DEPLOY_TAG:-}"

    if [ -z "$deploy_tag" ]; then
        # Garde-fou de branche (#384). `git pull --ff-only` suit la branche
        # COURANTE du checkout : si quelqu'un en laisse une autre en place, le
        # script la déploierait sans rien signaler.
        local expected_branch="${ARBORE_DEPLOY_BRANCH:-main}"
        local current_branch
        current_branch="$(git rev-parse --abbrev-ref HEAD)"
        if [ "$current_branch" != "$expected_branch" ]; then
            fail "Checkout sur '$current_branch', attendu '$expected_branch' — déploiement refusé"
            fail "Pour déployer une autre branche : ARBORE_DEPLOY_BRANCH=<branche> ./deploy.sh"
            fail "Pour déployer une release       : ARBORE_DEPLOY_TAG=v1.2.0 ./deploy.sh"
            exit 1
        fi
    fi

    # Trois catégories, traitées différemment :
    #   - fichier SUIVI modifié hors données hors bande  → bloquant (du code)
    #   - fichier SUIVI modifié sous un chemin hors bande → toléré, signalé
    #   - fichier NON SUIVI                              → toléré, signalé
    #     (un fichier non suivi ne peut pas faire échouer un fast-forward)
    local blocking=() out_of_band=0 untracked=0
    local line entry_status entry_path
    while IFS= read -r line; do
        [ -z "$line" ] && continue
        entry_status="${line:0:2}"
        entry_path="${line:3}"
        # Un renommage s'écrit « ancien -> nouveau » : seule la destination compte.
        # À faire AVANT de retirer les guillemets, sinon celui qui ouvre la
        # destination survit et le préfixe hors bande n'est plus reconnu.
        case "$entry_status" in R*) entry_path="${entry_path##* -> }" ;; esac
        # git entoure de guillemets les chemins contenant des espaces.
        entry_path="${entry_path%\"}"
        entry_path="${entry_path#\"}"

        if [ "$entry_status" = "??" ]; then
            untracked=$((untracked + 1))
        elif is_out_of_band "$entry_path"; then
            out_of_band=$((out_of_band + 1))
        else
            blocking+=("$entry_status $entry_path")
        fi
    done < <(git status --porcelain)

    if [ "${#blocking[@]}" -gt 0 ]; then
        fail "Le checkout contient des modifications de fichiers suivis — déploiement refusé"
        printf '     %s\n' "${blocking[@]}" >&2
        fail "Committer ou annuler ces changements avant de déployer"
        exit 1
    fi

    # `if` explicite plutôt que `[ ... ] && warn ...` : sous `set -e`, un test
    # faux en fin de fonction ferait sortir le script.
    if [ "$out_of_band" -gt 0 ]; then
        warn "$out_of_band fichier(s) de données hors bande modifiés (${OUT_OF_BAND_PATHS[*]}) — ignorés, gérés hors git"
    fi
    if [ "$untracked" -gt 0 ]; then
        warn "$untracked fichier(s) non suivis présents — ignorés (sans effet sur un fast-forward)"
    fi

    if [ -n "$deploy_tag" ]; then
        # Mode release : on récupère les étiquettes puis on se place dessus en
        # HEAD détachée. Pas de `git pull` — il n'a pas de sens hors d'une
        # branche, et une release ne doit surtout pas bouger.
        if ! git_reel fetch --tags --force --quiet origin; then
            fail "Impossible de récupérer les étiquettes"
            exit 1
        fi
        if ! git rev-parse -q --verify "refs/tags/$deploy_tag" > /dev/null; then
            fail "Release '$deploy_tag' introuvable"
            fail "Étiquettes disponibles : $(git tag --list 'v*' --sort=-version:refname | head -5 | tr '\n' ' ')"
            exit 1
        fi
        if ! git_reel checkout --quiet --detach "refs/tags/$deploy_tag"; then
            fail "Impossible de se placer sur '$deploy_tag'"
            exit 1
        fi
        ok "Release $deploy_tag ($(git rev-parse --short HEAD))"
    elif ! git_reel pull --ff-only; then
        fail "Erreur lors du git pull"
        if [ "$out_of_band" -gt 0 ]; then
            fail "Si un commit entrant touche ${OUT_OF_BAND_PATHS[*]}, git refuse d'écraser les"
            fail "modifications locales : sauvegarder ces fichiers puis les restaurer après le pull"
        fi
        exit 1
    fi
    if [ -z "$deploy_tag" ]; then
        ok "Git pull réussi"
    fi

    # Le script vient peut-être de se remplacer lui-même. bash lit le fichier
    # au fil de l'exécution : sans ré-exécution, on continuerait avec l'ANCIENNE
    # version, et toute modification de deploy.sh ne prendrait effet qu'au
    # déploiement SUIVANT. Constaté en production le 2026-09-05 — l'étape
    # `ops/` nouvellement ajoutée n'avait pas tourné, et rien ne le signalait
    # hormis les libellés « [2/6] » au lieu de « [2/7] ».
    #
    # ARBORE_DEPLOY_REEXECED garde contre une boucle : après ré-exécution, le
    # script ne se relance pas une seconde fois.
    if [ -z "${ARBORE_DEPLOY_REEXECED:-}" ]; then
        local after
        after="$(sha256sum "$0" 2>/dev/null | cut -d" " -f1 || true)"
        if [ -n "$after" ] && [ "$after" != "$SELF_SHA_BEFORE_PULL" ]; then
            warn "deploy.sh a été mis à jour par le pull — ré-exécution avec la nouvelle version"
            echo
            export ARBORE_DEPLOY_REEXECED=1
            # Forme `${x[@]+...}` : sans elle, un tableau vide déclencherait
            # « unbound variable » sous `set -u`.
            exec "$0" ${SCRIPT_ARGS[@]+"${SCRIPT_ARGS[@]}"}
        fi
    fi
    echo
}

# apply_secrets — déchiffre les secrets versionnés vers leurs emplacements.
#
# SANS EFFET si la clé privée age est absente : le `.env` en place est alors
# conservé tel quel, et le déploiement continue. C'est la propriété la plus
# importante de cette fonction — une machine sans clé doit se déployer comme
# avant, pas échouer ni se retrouver sans configuration.
#
# `ARBORE_ENV` choisit le jeu de secrets (`prod` par défaut), ce qui prépare
# les environnements multiples visés par #401.
apply_secrets() {
    local env_name="${ARBORE_ENV:-prod}"
    local enc_dir="$SCRIPT_DIR/ops/secrets"
    # `$FOYER_REEL`, et non `$HOME` : sous sudo ce dernier vaut `/root`, où la
    # clé n'est pas. Voir le bloc « utilisateur réel » en tête de fichier.
    local key_file="${SOPS_AGE_KEY_FILE:-$FOYER_REEL/.config/sops/age/arbore-$env_name.txt}"

    [ -d "$enc_dir" ] || return 0

    if ! command -v sops > /dev/null 2>&1; then
        warn "sops absent — secrets non déchiffrés, configuration en place conservée"
        return 0
    fi
    if [ ! -f "$key_file" ]; then
        warn "Clé age introuvable ($key_file) — secrets non déchiffrés, configuration en place conservée"
        return 0
    fi

    # Les fichiers en clair ne doivent jamais être lisibles par autrui, même
    # une fraction de seconde.
    umask 077

    # Dérivé, jamais en dur : `arbore-data/` est le frère du checkout. Un chemin
    # contenant « fedora » enfermait le script sur une machine dont l'utilisateur
    # porte ce nom — or le dépôt doit produire un déploiement sur N machines
    # (#401), et celles d'après février n'auront pas cet utilisateur.
    local data_dir="${ARBORE_DATA_DIR:-$(dirname "$SCRIPT_DIR")/arbore-data}"

    # Suffixé par l'environnement, SAUF le primaire qui garde le chemin
    # historique. (#434)
    #
    # Le chemin était commun aux deux piles, et c'est le point le plus coûteux
    # du cloisonnement : il était à UN FICHIER de la panne. Les trois mappings
    # autres que `.enc.env` sont sautés faute de source — `ops/secrets/` ne
    # porte aujourd'hui que `dev.enc.env` —, donc rien n'écrase rien. Le jour
    # où quelqu'un ajoute `dev.enc.json` pour donner à dev son propre projet
    # Firebase, un déploiement de DEV écraserait le compte de service de la
    # PROD. Et le job de réconciliation (#393) tourne chaque dimanche avec
    # `--apply`.
    #
    # Le primaire ne bouge pas, donc il n'y a aucun fichier à déplacer sur les
    # machines déjà déployées : la correction est sans effet observable
    # aujourd'hui, et la panne n'existe plus demain. Même convention que
    # `thumbnails-dev` et `uploads-community-dev`.
    #
    # Ce que ça ne fait PAS : séparer les secrets que les conteneurs LISENT.
    # Ceux-là viennent des `*_HOST_PATH` du fichier d'environnement, et dev
    # pointe délibérément sur ceux de prod — le projet Firebase est commun, et
    # #434 le liste comme partage accepté. Ce qui est corrigé ici est
    # l'ÉCRITURE, pas la lecture.
    local secrets_dir="$data_dir/secrets"
    if [ "$env_name" != "${ARBORE_PRIMARY_ENV:-prod}" ]; then
        secrets_dir="$data_dir/secrets-$env_name"
    fi

    # Créé ici, parce que rien d'autre ne le crée : sur une machine vierge
    # `install` échoue faute de répertoire, le repli `sudo install` échoue pour
    # la même raison, et `set -euo pipefail` tue alors le déploiement à
    # l'étape 2 — avant même que la pile démarre. Le mode 0700 est délibéré :
    # ces fichiers naissent en 0600 et personne d'autre n'a à lister le dossier.
    [ -d "$secrets_dir" ] || mkdir -p -m 700 "$secrets_dir"
    # source_chiffrée:destination
    local mappings=(
        "$enc_dir/$env_name.enc.env:$ENV_FILE"
        "$enc_dir/$env_name.enc.json:$secrets_dir/firebase-adminsdk.json"
        "$enc_dir/$env_name.enc.p8:$secrets_dir/apple-siwa.p8"
        "$enc_dir/$env_name.enc.key:$secrets_dir/master-encryption.key"
    )

    local applied=0 unchanged=0 entry src dst tmp
    for entry in "${mappings[@]}"; do
        src="${entry%%:*}"
        dst="${entry#*:}"
        [ -f "$src" ] || continue

        tmp="$(mktemp)"
        # Déchiffrement vérifié AVANT toute écriture sur la destination : un
        # échec ne doit jamais laisser un fichier tronqué ou vide en place.
        if ! SOPS_AGE_KEY_FILE="$key_file" sops --decrypt "$src" > "$tmp" 2> /dev/null; then
            rm -f "$tmp"
            fail "Déchiffrement de $(basename "$src") échoué — destination inchangée"
            return 1
        fi
        if [ ! -s "$tmp" ]; then
            rm -f "$tmp"
            fail "$(basename "$src") déchiffré vide — destination inchangée"
            return 1
        fi

        if [ -f "$dst" ] && cmp -s "$tmp" "$dst"; then
            unchanged=$((unchanged + 1))
            rm -f "$tmp"
            continue
        fi

        # Sauvegarde avant remplacement : une valeur posée à la main sur la
        # machine resterait ainsi récupérable.
        if [ -f "$dst" ]; then
            cp -a "$dst" "$SCRIPT_DIR/logs/$(basename "$dst").bak.$(date -u +%Y%m%dT%H%M%SZ)" 2> /dev/null || true
        fi
        install -m 0600 "$tmp" "$dst" 2> /dev/null || sudo install -m 0600 "$tmp" "$dst"
        rm -f "$tmp"
        applied=$((applied + 1))
    done

    if [ "$applied" -gt 0 ]; then
        ok "Secrets déchiffrés ($env_name) : $applied appliqué(s), $unchanged inchangé(s)"
    else
        ok "Secrets déjà conformes ($env_name)"
    fi
}

# apply_nginx — installe la configuration du reverse-proxy.
#
# Validée par `nginx -t` AVANT rechargement : une configuration fautive
# interrompt le déploiement sans toucher au service en cours. Sans cette
# vérification, un rechargement sur une syntaxe invalide couperait le site.
#
# Sans effet si nginx n'est pas installé — une machine qui n'en a pas se
# déploie comme avant.
apply_nginx() {
    local src_dir="$SCRIPT_DIR/ops/nginx"
    [ -d "$src_dir" ] || return 0

    # `sudo` d'abord : la fonction ne fait RIEN sans lui, et c'est aussi par lui
    # qu'on détecte nginx — sinon la détection et l'usage ne regardent pas au
    # même endroit.
    if ! sudo -n true 2>/dev/null; then
        warn "sudo indisponible — configuration nginx non appliquée"
        return 0
    fi
    # Détecté SOUS sudo, et non dans le PATH de l'appelant.
    #
    # Sur Debian, `/usr/sbin` n'est pas dans le PATH d'un utilisateur non-root,
    # contrairement à Fedora. Un `command -v nginx` sans élévation le déclarait
    # donc absent sur une machine où il tourne — et le reverse proxy n'était
    # jamais configuré, sans erreur, le script poursuivant son chemin.
    #
    # Constaté le 2026-10-21 sur la machine de migration (#652). Même mode de
    # défaillance que l'interface du pare-feu : ce qui manquait ne se signalait
    # pas. Les appels qui suivent passent tous par `sudo nginx -t`, donc
    # détecter autrement qu'eux n'avait pas de sens.
    # `sh -c` et non `sudo command -v` directement : `command` est une PRIMITIVE
    # du shell, pas un exécutable. Fedora livre par ailleurs un binaire
    # `/usr/bin/command`, Debian non — si bien que la forme sans shell
    # fonctionnait sur l'ancienne machine par accident et échouait sur la neuve.
    if ! sudo -n sh -c 'command -v nginx' > /dev/null 2>&1; then
        warn "nginx absent — configuration non appliquée"
        return 0
    fi

    local changed=0 src name dst backup_dir
    backup_dir="$SCRIPT_DIR/logs/nginx.bak.$(date -u +%Y%m%dT%H%M%SZ)"

    for src in "$src_dir"/*.conf; do
        [ -e "$src" ] || continue
        name="$(basename "$src")"
        dst="/etc/nginx/conf.d/$name"
        if sudo cmp -s "$src" "$dst" 2>/dev/null; then
            continue
        fi
        # Sauvegarde avant écrasement : un réglage posé à la main reste
        # récupérable.
        if [ -f "$dst" ]; then
            mkdir -p "$backup_dir"
            sudo cp -a "$dst" "$backup_dir/$name" 2>/dev/null || true
        fi
        sudo install -m 0644 "$src" "$dst"
        changed=1
    done

    # `nginx.conf` racine, rangé à part dans `ops/nginx/racine/` : la boucle
    # ci-dessus installe chaque `*.conf` de `ops/nginx/` DANS `conf.d/`, où un
    # fichier qui porte ses propres blocs `events` et `http` casserait `nginx -t`.
    #
    # Il est versionné parce que son `log_format` lit les variables tronquées
    # de `00-journaux-anonymes.conf` (IP en /24 et /48, politique de
    # confidentialité 2.7). Posés à la main le 2026-12-22, ces deux fichiers
    # n'existaient que sur la machine : une machine refaite par ce script aurait
    # journalisé les adresses complètes. L'un ne va pas sans l'autre — le
    # `log_format` seul fait échouer `nginx -t` (variables inconnues).
    local racine_src="$src_dir/racine/nginx.conf"
    local racine_dst="/etc/nginx/nginx.conf"
    if [ -f "$racine_src" ] && ! sudo cmp -s "$racine_src" "$racine_dst" 2>/dev/null; then
        if [ -f "$racine_dst" ]; then
            mkdir -p "$backup_dir/racine"
            sudo cp -a "$racine_dst" "$backup_dir/racine/nginx.conf" 2>/dev/null || true
        fi
        sudo install -m 0644 "$racine_src" "$racine_dst"
        changed=1
    fi

    if [ "$changed" -eq 0 ]; then
        # « Conforme » ne veut pas dire « en service ». Une mise à jour du
        # paquet nginx l'arrête et ne le relance pas : la configuration reste
        # juste, le site n'est servi par personne, et comme le health check de
        # l'étape 7 n'interroge que les conteneurs, le déploiement se termine
        # en vert. Observé sur la machine de migration (#652).
        if ! systemctl is-active --quiet nginx; then
            sudo systemctl start nginx
            ok "nginx déjà conforme, mais arrêté — démarré"
        else
            ok "nginx déjà conforme"
        fi
        return 0
    fi

    # Validation APRÈS installation mais AVANT rechargement : nginx ne sait
    # tester qu'une arborescence en place. En cas d'échec, on restaure.
    if ! sudo nginx -t > /dev/null 2>&1; then
        fail "Configuration nginx invalide — restauration"
        if [ -d "$backup_dir" ]; then
            # `-f` et non `-e` : le dossier `racine/` de la sauvegarde ne doit
            # pas partir vers `conf.d/` (un `install` sur un dossier échoue, et
            # `set -e` interromprait la restauration à mi-chemin).
            for name in "$backup_dir"/*; do
                [ -f "$name" ] && sudo install -m 0644 "$name" "/etc/nginx/conf.d/$(basename "$name")"
            done
            if [ -f "$backup_dir/racine/nginx.conf" ]; then
                sudo install -m 0644 "$backup_dir/racine/nginx.conf" /etc/nginx/nginx.conf
            fi
        fi
        sudo nginx -t > /dev/null 2>&1 && fail "État précédent restauré" || fail "ATTENTION : nginx reste invalide"
        return 1
    fi

    # `reload` échoue sur une unité arrêtée, et `set -e` tuerait le
    # déploiement juste après avoir installé une configuration valide.
    sudo systemctl reload-or-restart nginx
    ok "nginx mis à jour et rechargé"
}

# ───── [2/7] Configuration système déclarative ────────────────────
#
# `ops/` est la source de vérité de tout ce qui vit hors des conteneurs :
# entrées cron, unités systemd, scripts privilégiés. Cette étape les
# applique à CHAQUE déploiement, de façon idempotente.
#
# Pourquoi : ces éléments étaient auparavant posés à la main en suivant un
# runbook, donc invisibles au dépôt et impossibles à vérifier. La doc a
# dérivé sans que personne ne le voie — elle a décrit un seul cron pendant
# des mois alors que la machine en avait deux (#393, #400, #401).
#
# Conséquence assumée : une modification faite à la main sur la machine est
# ÉCRASÉE au déploiement suivant. C'est le comportement voulu — le dépôt
# fait autorité.
do_apply_ops() {
    # Crontab, unités systemd et nginx sont GLOBAUX à la machine, pas propres à
    # un environnement. Le crontab en particulier est rendu avec `$SCRIPT_DIR` :
    # appliqué depuis un checkout secondaire, il ferait pointer les tâches de la
    # PRODUCTION vers ce checkout — le job de réconciliation compris.
    #
    # Seul l'environnement primaire les applique. Les autres déploient leur pile
    # et laissent la configuration hôte tranquille (#434).
    local apply_host_config=1
    if [ "$ARBORE_ENV" != "${ARBORE_PRIMARY_ENV:-prod}" ]; then
        apply_host_config=0
    fi

    step 2 "Configuration système (ops/)..."

    if [ ! -d "$SCRIPT_DIR/ops" ]; then
        warn "ops/ absent — étape ignorée (checkout antérieur à #401 ?)"
        echo
        return 0
    fi

    # --- Crontab ---
    # `__ARBORE_ROOT__` rend le fichier indépendant de l'emplacement du
    # checkout, condition pour qu'un second environnement puisse l'utiliser.
    if [ "$apply_host_config" -eq 1 ] && [ -f "$SCRIPT_DIR/ops/crontab" ]; then
        local rendered previous
        rendered="$(mktemp)"
        sed "s|__ARBORE_ROOT__|$SCRIPT_DIR|g" "$SCRIPT_DIR/ops/crontab" > "$rendered"

        previous="$(crontab -l 2>/dev/null || true)"
        if [ "$previous" = "$(cat "$rendered")" ]; then
            ok "Crontab déjà conforme"
        else
            # Sauvegarde avant écrasement : une entrée posée à la main serait
            # perdue autrement, et on veut pouvoir la retrouver.
            if [ -n "$previous" ]; then
                # `logs/` n'existe pas dans un clone frais : sans ce mkdir, la
                # redirection échoue et `set -e` tue le déploiement à l'étape 2.
                mkdir -p "$SCRIPT_DIR/logs"
                printf '%s\n' "$previous" > "$SCRIPT_DIR/logs/crontab.bak.$(date -u +%Y%m%dT%H%M%SZ)"
            fi
            crontab "$rendered"
            ok "Crontab installé ($(grep -cE '^[^#]' "$rendered" | tr -d ' ') entrées)"
        fi
        rm -f "$rendered"
    fi

    # --- Scripts privilégiés + unités systemd ---
    # Non bloquant : sans sudo, le déploiement applicatif doit continuer.
    if [ "$apply_host_config" -eq 0 ]; then
        ok "Configuration hôte inchangée (environnement $ARBORE_ENV, non primaire)"
        apply_secrets
        echo
        return 0
    fi

    if ! sudo -n true 2>/dev/null; then
        warn "sudo indisponible — systemd et /usr/local/sbin non appliqués"
        echo
        return 0
    fi

    local changed=0
    for src in "$SCRIPT_DIR"/ops/sbin/*.sh; do
        [ -e "$src" ] || continue
        local dst="/usr/local/sbin/$(basename "$src")"
        if ! sudo cmp -s "$src" "$dst" 2>/dev/null; then
            sudo install -m 0755 "$src" "$dst"
            changed=1
        fi
    done

    local units_changed=0
    for src in "$SCRIPT_DIR"/ops/systemd/*; do
        [ -e "$src" ] || continue
        local dst="/etc/systemd/system/$(basename "$src")"
        if ! sudo cmp -s "$src" "$dst" 2>/dev/null; then
            sudo install -m 0644 "$src" "$dst"
            units_changed=1
        fi
    done

    apply_secrets
    apply_nginx

    if [ "$units_changed" -eq 1 ]; then
        sudo systemctl daemon-reload
    fi

    # Activation INCONDITIONNELLE, et non réservée au passage où les unités
    # changent. Sinon il suffit qu'une étape postérieure échoue ce jour-là
    # — `apply_nginx` l'a fait sur la machine de migration (#652) — pour que
    # les unités restent installées et jamais activées : les passages suivants
    # les voient « déjà conformes » et n'y reviennent plus. Le pare-feu
    # d'origine tourne alors jusqu'au prochain redémarrage, puis disparaît
    # sans que rien ne le signale.
    #
    # `systemctl enable` est idempotent, donc le rejouer ne coûte rien.
    for src in "$SCRIPT_DIR"/ops/systemd/*.service "$SCRIPT_DIR"/ops/systemd/*.timer; do
        [ -e "$src" ] || continue
        sudo systemctl enable "$(basename "$src")" > /dev/null 2>&1 || true
    done

    if [ "$units_changed" -eq 1 ]; then
        ok "Unités systemd mises à jour et activées"
    elif [ "$changed" -eq 1 ]; then
        ok "Scripts /usr/local/sbin mis à jour"
    else
        ok "systemd et scripts déjà conformes"
    fi

    # Rejouer les services `oneshot` quand leur script ou leur unité a changé.
    #
    # Sans ceci, installer un script ne l'exécute jamais : le fichier change sur
    # disque, le comportement pas. Un correctif de pare-feu resterait sans effet
    # jusqu'au prochain redémarrage de la machine — et rien ne le signalerait.
    # C'est le mode d'échec de #341 appliqué à ops/ (#434).
    #
    # Restreint aux `oneshot` : rejouer un service au long cours couperait le
    # service qu'il rend. Ceux-ci sont idempotents par conception, et
    # cf-http-firewall.sh porte sa propre liste de repli, donc il ne dépend pas
    # d'un rafraîchissement préalable des plages.
    if [ "$changed" -eq 1 ] || [ "$units_changed" -eq 1 ]; then
        local unit name replayed=0
        for unit in "$SCRIPT_DIR"/ops/systemd/*.service; do
            [ -e "$unit" ] || continue
            grep -q '^Type=oneshot' "$unit" || continue
            name="$(basename "$unit")"
            if sudo systemctl restart "$name" 2>/dev/null; then
                replayed=$((replayed + 1))
            else
                warn "$name n'a pas pu être rejoué — voir journalctl -u $name"
            fi
        done
        [ "$replayed" -gt 0 ] && ok "Services oneshot rejoués : $replayed"
    fi
    echo
}

# ───── [3/7] Pre-deploy DB snapshot ───────────────────────────────
#
# Mongo Atlas M0 (tier gratuit) n'a pas de backup automatique. Ce
# mongodump local sert de filet de sécurité juste avant tout redémarrage
# du backend. La récupération est manuelle via mongorestore.
#
# Le dump et le tar tournent dans un tmpdir puis le résultat compressé
# est déplacé dans backups/daily/. Si l'une des étapes échoue, on abort
# pour ne pas déployer une nouvelle version sans filet.
do_db_snapshot() {
    step 3 "Pre-deploy DB snapshot..."

    local mongo_uri
    mongo_uri="$(grep '^MONGODB_URI=' "$ENV_FILE" | sed 's/^MONGODB_URI=//' || true)"
    if [ -z "$mongo_uri" ]; then
        fail "MONGODB_URI absente du .env — snapshot impossible"
        exit 3
    fi

    mkdir -p "$SNAPSHOT_DIR"
    local snapshot_name="arbore-predeploy-$(date -u +%Y-%m-%dT%H-%M-%SZ).tar.gz"
    local snapshot_path="$SNAPSHOT_DIR/$snapshot_name"
    local tmp_dump
    tmp_dump="$(mktemp -d)"

    # mongodump --quiet pour limiter les logs, sortie dans tmp_dump
    if ! mongodump --uri="$mongo_uri" --out="$tmp_dump" --quiet; then
        fail "mongodump a échoué — abort du deploy"
        rm -rf "$tmp_dump"
        exit 2
    fi

    if ! tar -czf "$snapshot_path" -C "$tmp_dump" .; then
        fail "Compression du dump a échoué — abort du deploy"
        rm -rf "$tmp_dump"
        rm -f "$snapshot_path"
        exit 2
    fi

    chmod 600 "$snapshot_path"
    rm -rf "$tmp_dump"

    local size
    size="$(du -h "$snapshot_path" | cut -f1)"
    ok "Snapshot : $snapshot_name ($size)"

    # Rotation des anciens snapshots
    local purged
    purged="$(find "$SNAPSHOT_DIR" -maxdepth 1 -name 'arbore-predeploy-*.tar.gz' \
              -type f -mtime "+$SNAPSHOT_RETENTION_DAYS" -print -delete | wc -l | tr -d ' ')"
    if [ "$purged" -gt 0 ]; then
        warn "Rotation : $purged snapshot(s) > ${SNAPSHOT_RETENTION_DAYS}j supprimé(s)"
    fi
    echo
}

# ───── [4/7] Images (tirage ghcr, repli build local) ──────────────
#
# Le VPS buildait les trois images à chaque déploiement : ~10 min de CPU et
# plusieurs Go de couches intermédiaires sur un disque déjà tendu, pour
# reproduire un build que la CI vient de faire sur `main` (#425).
#
# On tire donc l'image publiée pour le commit courant. Le repli sur un build
# local est délibéré : un déploiement ne doit pas dépendre de la disponibilité
# de ghcr, et une image peut manquer (workflow en cours, `fail-fast: false` qui
# a laissé passer un service). Le repli est bruyant, jamais silencieux — c'est
# exactement le mode d'échec de #341, où la prod a dérivé sans que rien ne le
# signale.
IMAGE_TAG="latest"

# Authentification ghcr.
#
# ⚠️ Une GitHub App NE FONCTIONNE PAS ici, et ce n'est pas une erreur de
# configuration. La permission `packages: read` d'une App ne donne pas le droit
# de tirer depuis ghcr, et ghcr n'accepte pas les jetons d'installation d'App.
# C'est une limitation de plateforme reconnue par GitHub :
#   https://github.com/orgs/community/discussions/171423
#
# Éprouvé ici le 2026-09-07 avec l'App `arbore-vps-deploy` (permissions
# `metadata: read`, `packages: read`, package correctement rattaché au dépôt) :
# `docker login` réussit, puis la lecture du manifeste renvoie 403 et l'API REST
# 404. L'authentification passe, l'autorisation non.
#
# Les seuls modes acceptés pour un package PRIVÉ sont le PAT classique et le
# `GITHUB_TOKEN` interne à Actions — indisponible hors runner. D'où le PAT.
#
# Il DOIT appartenir à un compte machine, pas à une personne : une production
# ne doit pas dépendre d'un compte individuel qui part avec son propriétaire.
ghcr_login() {
    local token user
    token="$(grep '^GHCR_TOKEN=' "$ENV_FILE" | sed 's/^GHCR_TOKEN=//' || true)"
    user="$(grep '^GHCR_USER=' "$ENV_FILE" | sed 's/^GHCR_USER=//' || true)"

    if [ -z "$token" ] || [ -z "$user" ]; then
        return 1
    fi

    # --password-stdin : le jeton ne passe ni par argv (visible dans ps) ni par
    # l'environnement.
    if ! printf '%s' "$token" \
        | "${DOCKER_PRIVILEGE[@]}" docker login ghcr.io -u "$user" --password-stdin >/dev/null 2>&1; then
        warn "docker login ghcr refusé — jeton expiré ou révoqué ?"
        return 1
    fi
    return 0
}

do_docker_images() {
    local git_sha
    git_sha="$(git rev-parse HEAD)"
    step 4 "Images pour le commit ${git_sha:0:7}..."

    local wanted="sha-$git_sha"

    # L'authentification est tentée mais n'est PAS une condition du tirage : un
    # package public se tire sans identifiants. Conditionner le pull au login
    # ferait rebâtir en local à chaque déploiement, sans que rien ne le dise.
    if ghcr_login; then
        ok "Authentifié sur ghcr"
    else
        warn "Pas d'authentification ghcr — tirage tenté en anonyme"
    fi

    # ARBORE_IMAGE_TAG est consommée par docker-compose.yml. L'assignation vient
    # après DOCKER_PRIVILEGE, cf. le commentaire à sa définition.
    if "${DOCKER_PRIVILEGE[@]}" ARBORE_ENV="$ARBORE_ENV" ARBORE_IMAGE_TAG="$wanted" \
        docker compose -p "$COMPOSE_PROJECT" --env-file "$ENV_FILE" pull backend web; then
        IMAGE_TAG="$wanted"
        ok "Images tirées depuis ghcr ($wanted)"
        echo
        return 0
    fi

    warn "Tirage ghcr échoué pour $wanted — repli sur un build local"

    # Repli. On étiquette avec le même nom que l'image attendue : `up` retrouve
    # alors l'image en local et ne retente pas de la tirer.
    # GIT_COMMIT est injecté dans le binaire backend puis renvoyé par GET /health :
    # c'est ce qui rend une dérive prod ↔ main détectable d'un simple curl (#341).
    if ! "${DOCKER_PRIVILEGE[@]}" ARBORE_ENV="$ARBORE_ENV" GIT_COMMIT="$git_sha" ARBORE_IMAGE_TAG="$wanted" \
        docker compose -p "$COMPOSE_PROJECT" --env-file "$ENV_FILE" build backend web; then
        fail "docker compose build a échoué"
        exit 1
    fi
    IMAGE_TAG="$wanted"
    ok "Build local réussi"
    echo
}

# ───── [5/7] Docker compose up ────────────────────────────────────
# Conteneurs de l'ancienne pile, antérieure au nommage par projet (#434).
#
# Renommer le projet compose ORPHELINE l'ancienne pile au lieu de la remplacer :
# compose ne la connaît plus, donc ne l'arrête pas, et ses conteneurs retiennent
# les ports. Le `up` échoue alors sur « port is already allocated », en laissant
# l'ancienne pile debout — le service continue, mais le déploiement ne passe
# jamais.
#
# Idempotent : sans effet dès que la migration a eu lieu une fois.
# `arbore-prod-ai-generator` rejoint la liste : le service est déposé (#558),
# et un conteneur orphelin continuerait de tourner sans que rien ne le réclame.
LEGACY_CONTAINERS=( arbore-backend arbore-web arbore-ai-generator arbore-minio \
                    arbore-prod-ai-generator arbore-dev-ai-generator )

drop_legacy_containers() {
    local name found=0
    for name in "${LEGACY_CONTAINERS[@]}"; do
        if "${DOCKER_PRIVILEGE[@]}" docker ps -a --format '{{.Names}}' 2>/dev/null \
            | grep -qx "$name"; then
            "${DOCKER_PRIVILEGE[@]}" docker rm -f "$name" > /dev/null 2>&1 || true
            found=$((found + 1))
        fi
    done
    if [ "$found" -gt 0 ]; then
        warn "Ancienne pile retirée ($found conteneur(s) sans nom de projet) — migration #434"
    fi
}

# Dossier des artefacts de l'atelier de génération 3D (#610).
#
# Le service web tourne en `read_only`, sous l'utilisateur `nextjs` (uid 1001,
# cf. web/Dockerfile). Un montage hôte dont le dossier n'existe pas est créé
# par le démon Docker en `root:root` : le conteneur ne peut alors pas y écrire,
# et chaque mutation de la file échoue en EACCES — sur un service qui démarre,
# répond, et dit simplement « 503 » sans que la cause saute aux yeux.
#
# Idempotent, et sans effet si le dossier est déjà au bon propriétaire.
prepare_generator_dir() {
    # Lu dans le fichier d'environnement, pas dans le nôtre : le script ne
    # source jamais `.env`, il le passe à compose. Même mécanique que
    # MONGODB_URI plus haut. Le défaut suit celui de docker-compose.yml, où
    # `./data/generator` est relatif au répertoire du fichier compose.
    local dir
    dir="$(grep '^GENERATOR_DATA_HOST_PATH=' "$ENV_FILE" 2>/dev/null \
           | sed 's/^GENERATOR_DATA_HOST_PATH=//' || true)"
    [ -n "$dir" ] || dir="$SCRIPT_DIR/data/generator"

    # `apply_secrets` a posé `umask 077` à l'étape 2 et il tient toujours :
    # sans le neutraliser ici, le dossier naît en 0700, et déposer un GLB au
    # `scp` demande alors sudo — or c'est le flux prévu depuis Colab.
    [ -d "$dir" ] || ( umask 022; "${DOCKER_PRIVILEGE[@]}" mkdir -p "$dir" )

    # uid 1001 = `nextjs` dans web/Dockerfile. Le GROUPE reste celui de
    # l'utilisateur de déploiement et le bit setgid le conserve sur les
    # fichiers déposés ensuite : le conteneur écrit par l'uid, l'humain par le
    # groupe, et aucun des deux n'a besoin de sudo.
    local grp etat attendu
    grp="$(id -gn)"
    attendu="1001:$grp:2775"
    etat="$("${DOCKER_PRIVILEGE[@]}" stat -c '%u:%G:%a' "$dir" 2>/dev/null || echo inconnu)"
    if [ "$etat" != "$attendu" ]; then
        "${DOCKER_PRIVILEGE[@]}" chown -R "1001:$grp" "$dir"
        "${DOCKER_PRIVILEGE[@]}" chmod 2775 "$dir"
        # Le parent doit rester traversable, sinon le chemin est inatteignable
        # quelles que soient les permissions du dossier lui-même.
        "${DOCKER_PRIVILEGE[@]}" chmod o+rx "$(dirname "$dir")"
        ok "Dossier de l'atelier préparé ($dir, uid 1001, groupe $grp)"
    fi

    # Le `mkdir -p` ci-dessus, lancé avec les droits élevés, crée aussi le
    # parent `data/` en root:root. Or `data/` est dans le dépôt : le jour où un
    # commit y ajoute un dossier suivi (`data/corrections/`), le `git pull`
    # fait sous l'utilisateur de déploiement échoue en « Permission denied » à
    # mi-chemin et laisse le checkout entre deux versions (prod, 2026-12-14).
    # On rend donc ce seul dossier à l'utilisateur réel, SANS -R : son contenu
    # (dont l'atelier, uid 1001) garde ses propriétaires.
    local parent
    parent="$(dirname "$dir")"
    if [ "$parent" = "$SCRIPT_DIR/data" ]; then
        local proprio
        proprio="$(stat -c '%U' "$parent" 2>/dev/null || echo inconnu)"
        if [ "$proprio" != "$UTILISATEUR_REEL" ]; then
            "${DOCKER_PRIVILEGE[@]}" chown "$UTILISATEUR_REEL:$(id -gn "$UTILISATEUR_REEL")" "$parent"
            ok "Dossier $parent rendu à $UTILISATEUR_REEL (sans récursion)"
        fi
    fi
}

# Montages à ne pas partager entre deux environnements, et ce qu'on en fait.
#
# Format : VARIABLE|défaut relatif au compose|destination|sévérité
#
# Deux sévérités, parce que deux dangers de nature différente :
#
#   bloquant  montage en ÉCRITURE. Le partager, c'est laisser un environnement
#             réécrire les données d'un autre — les vignettes portent
#             l'identifiant de la fiche, pas celui de l'environnement. Échec,
#             pas avertissement : un avertissement se perd dans la sortie, et
#             c'est exactement ce qui est arrivé à celui des secrets (#690).
#
#   signalé   montage en LECTURE SEULE. Un environnement ne peut pas corrompre
#             l'autre à travers lui, mais déposer un fichier pour l'un le rend
#             visible chez l'autre — ce que la règle interdit. Ceux-là sont
#             partagés AUJOURD'HUI et le bloquer casserait tout déploiement
#             avant que les chemins ne soient séparés. On les RELÈVE donc à
#             chaque déploiement, ce qui vaut mieux que de ne pas les regarder.
#
# L'inventaire est complet à dessein : il n'y en avait que deux, et les six
# autres n'étaient contrôlés nulle part. Un montage absent de cette liste est
# un montage dont personne ne dit s'il est partagé.
MONTAGES_CLOISONNES=(
    "THUMBNAILS_HOST_PATH|./ArboreBackend/models/thumbnails|/app/thumbnails|bloquant"
    "LEGACY_COMMUNITY_UPLOADS_HOST_PATH|./ArboreBackend/uploads/community|/app/uploads/community|bloquant"
    # Écriture, mais partagé aujourd'hui et ce n'est PAS un cloisonnement à
    # faire : l'atelier est un outil, il ne doit tourner que sur UNE pile, et
    # le code le désactive là où ses clés ne sont pas posées. Une seule pile y
    # écrit donc. Signalé, pas bloquant, tant que la décision tient (#719).
    "GENERATOR_DATA_HOST_PATH|./data/generator|/data/generator|signalé"
    # 6,7 Go et 176 modèles contre 123 côté prod. La copie sera faite au
    # transfert des maillages de la bascule (#719 §2) : la faire maintenant
    # serait à refaire. Signalé jusque-là.
    "MODELS_HOST_PATH|./ArboreBackend/models|/app/models|signalé"
    "PHOTOS_HOST_PATH|./ArboreBackend/models/photos|/app/photos|signalé"
    # Lus par les deux piles à dessein : le projet Firebase est commun, et #434
    # le liste comme partage accepté. C'est l'ÉCRITURE qui est cloisonnée, dans
    # `apply_secrets`. Relevés pour que ce partage reste une décision visible.
    "FIREBASE_SERVICE_ACCOUNT_HOST_PATH|./arbore-firebase-adminsdk.json|/run/secrets/firebase-adminsdk.json|signalé"
    "APPLE_SIWA_KEY_HOST_PATH|./AuthKey_A4X35PAX94.p8|/run/secrets/apple-siwa.p8|signalé"
    "MASTER_ENCRYPTION_KEY_HOST_PATH|/dev/null|/run/secrets/master-encryption.key|signalé"
)

# Refuse de démarrer si un AUTRE environnement monte déjà le même répertoire de
# données en écriture. (#694, #434)
#
# Ce n'est pas théorique : les deux backends du nouveau VPS ont partagé leur
# répertoire de vignettes jusqu'au 2026-11-02. Et ce n'était pas une faute de
# configuration — les défauts de `docker-compose.yml` sont RELATIFS au fichier
# compose. L'ancien VPS, avec un checkout par environnement, les séparait tout
# seul ; un checkout unique pour deux piles les fait converger, en silence.
#
# Un échec, pas un avertissement : un avertissement se perd dans la sortie, et
# c'est précisément ce qui est arrivé à celui des secrets (#690).
verifier_cloisonnement() {
    local entree variable defaut destination severite voulu autre source
    local partages=0
    for entree in "${MONTAGES_CLOISONNES[@]}"; do
        IFS="|" read -r variable defaut destination severite <<< "$entree"

        voulu="$(grep "^$variable=" "$ENV_FILE" 2>/dev/null \
                 | sed "s/^$variable=//" || true)"
        [ -n "$voulu" ] || voulu="$SCRIPT_DIR/${defaut#./}"
        # `/dev/null` est le défaut de plusieurs secrets facultatifs : toujours
        # présent, donc aucun répertoire fantôme n'est créé. Deux piles qui
        # n'ont ni l'une ni l'autre le fichier y pointent toutes les deux, et
        # ce n'est PAS un partage de données — l'annoncer serait un faux
        # positif à chaque déploiement.
        [ "$voulu" = "/dev/null" ] && continue
        # Ancré sur le répertoire du fichier compose, et non sur le répertoire
        # COURANT : c'est ainsi que compose résout `./data/generator` ou
        # `../arbore-data/models`. Le script fait bien `cd "$SCRIPT_DIR"` en
        # tête, donc les deux coïncident aujourd'hui — mais le contrôle ne doit
        # pas dépendre de ça pour dire vrai.
        case "$voulu" in /*) ;; *) voulu="$SCRIPT_DIR/$voulu" ;; esac
        # `-m` : le répertoire peut ne pas exister encore, compose le créerait.
        voulu="$(realpath -m "$voulu")"

        for autre in $("${DOCKER_PRIVILEGE[@]}" docker ps --format '{{.Names}}' 2>/dev/null \
                       | grep -E '^arbore-.+-(backend|web)$' || true); do
            case "$autre" in
                "arbore-$ARBORE_ENV-backend"|"arbore-$ARBORE_ENV-web") continue ;;
            esac
            source="$("${DOCKER_PRIVILEGE[@]}" docker inspect "$autre" \
                --format "{{range .Mounts}}{{if eq .Destination \"$destination\"}}{{.Source}}{{end}}{{end}}" \
                2>/dev/null || true)"
            [ -n "$source" ] || continue
            [ "$(realpath -m "$source")" = "$voulu" ] || continue

            if [ "$severite" = "bloquant" ]; then
                fail "Données partagées avec $autre : $destination"
                fail "  répertoire : $voulu"
                fail "Deux environnements y écriraient les mêmes fichiers."
                fail "Poser $variable dans $ENV_FILE, propre à « $ARBORE_ENV »."
                exit 1
            fi
            warn "Partagé avec $autre : $destination ($voulu)"
            partages=$((partages + 1))
        done
    done

    if [ "$partages" -eq 0 ]; then
        ok "Montages cloisonnés (${#MONTAGES_CLOISONNES[@]} contrôlés)"
    else
        warn "$partages montage(s) en lecture partagé(s) — connus, suivis en #434"
    fi
}

# Profils compose que CET environnement déclare vouloir tenir à jour (#694).
#
# `docker-compose.yml` en porte trois, de natures différentes :
#
#   vignettes  ouvrier de rendu, service DURABLE qui doit suivre la pile
#   outils     `vignettes`, outil à passage unique — n'a rien à faire en `up -d`
#   dev        minio, qui ne sert a RIEN ici : prod ET dev sont sur
#              STORAGE_PROVIDER=filesystem, donc aucun support S3 a emuler
#
# Un `up -d` sans service nommé démarrerait les trois dès qu'un profil est
# actif : un MinIO dont personne ne veut, et un outil à passage unique qu'on
# relancerait en boucle. D'où une liste EXPLICITE plutôt qu'un
# `COMPOSE_PROFILES` global — même raison que pour `SENTRY_ENVIRONMENT` :
# l'environnement est fourni, jamais déduit.
#
# Vide par défaut : le comportement d'avant, à l'identique, pour qui n'a rien
# déclaré.
profils_declares() {
    grep -E "^ARBORE_PROFILS=" "$ENV_FILE" 2>/dev/null \
        | tail -1 | cut -d= -f2- | tr -d '"'"'"'\r' | tr ',' ' '
}

# Relève l'écart d'image, SANS le corriger (#694, option 2).
#
# L'option 1 ci-dessus ferme le cas de l'ouvrier. Celle-ci attrape ceux qu'on
# ajoutera demain, et c'est elle qui compte sur la durée : un conteneur de la
# pile qui tourne sur une image périmée est exactement le mode d'échec de #690
# — du code ancien en service, et rien qui le signale.
#
# Seuls les conteneurs EN MARCHE sont comparés : l'outil à passage unique
# dort légitimement sur une vieille image, ce n'est pas une dérive.
verifier_images_a_jour() {
    local attendu="$IMAGE_TAG" nom image ecarts=0 total=0
    while read -r nom image; do
        [ -z "$nom" ] && continue
        total=$((total + 1))
        case "$image" in
            *":$attendu") ;;
            *) warn "Image périmée : $nom sur ${image##*:} au lieu de $attendu"
               ecarts=$((ecarts + 1)) ;;
        esac
    done < <("${DOCKER_PRIVILEGE[@]}" docker ps \
                --filter "name=^${COMPOSE_PROJECT}-" \
                --format '{{.Names}} {{.Image}}' 2>/dev/null || true)

    if [ "$ecarts" -eq 0 ]; then
        ok "Images à jour ($total conteneur(s) en marche sur $attendu)"
    else
        warn "$ecarts conteneur(s) sur une image périmée — suivi en #694"
    fi
}

# Rattache l'ouvrier de vignettes aux réseaux des environnements qu'il publie.
#
# UN SEUL atelier publie sur N environnements, délibérément : deux ateliers
# voudraient deux `etat.json`, et « lequel dit vrai ? » avait produit 54
# empreintes fausses. C'est la correction du 2026-11-02 de #719, et elle prime
# sur le point « démarrer un ouvrier par environnement » de la même issue.
#
# Mais l'atelier joint à chaque tâche l'adresse INTERNE du backend visé (#696),
# et cette adresse est un nom de conteneur : `http://arbore-prod-backend:8080`.
# Or chaque pile a son réseau, et le port du backend n'est publié que sur
# `127.0.0.1`. Mesuré le 2026-11-05 depuis `arbore-dev-vignettes-ouvrier` :
#
#     backend-dev        200     (son propre réseau)
#     prod-par-nom       000     autre réseau
#     passerelle-hote    000     host.docker.internal
#     gateway-ip         000     172.17.0.1
#
# Sans rattachement, l'ouvrier ne joint donc que SON backend.
#
# Pourquoi pas l'URL publique : Cloudflare refuse l'agent de l'ouvrier. Mesuré
# sur dev, mêmes clés et même URL, `curl` 200 contre `Python-urllib` 403. Et
# faire sortir vers le CDN un robot qui tourne sur la même machine coûterait
# 2,6 Mo par plante, fois 123.
#
# `docker network connect` plutôt qu'une entrée du compose : le rattachement
# est CONDITIONNEL (seule la pile qui porte l'atelier en a besoin) et un réseau
# externe déclaré dans le compose devrait exister partout, y compris sur un
# poste de développement qui n'a qu'une pile.
rattacher_ouvrier_aux_reseaux() {
    local cibles conteneur reseau rattaches
    cibles="$(valeur_env_liste VIGNETTES_RESEAUX_CIBLES)"
    [ -z "$cibles" ] && return 0

    # TOUS les ouvriers de la pile, et non le seul principal : celui qui sert la
    # file de prod en est un seconds, et c'est LUI qui a besoin du réseau visé.
    local -a ouvriers=()
    local candidat
    for candidat in "arbore-${ARBORE_ENV}-vignettes-ouvrier" \
                    "arbore-${ARBORE_ENV}-vignettes-ouvrier-prod"; do
        "${DOCKER_PRIVILEGE[@]}" docker inspect "$candidat" >/dev/null 2>&1 \
            && ouvriers+=( "$candidat" )
    done

    if [ "${#ouvriers[@]}" -eq 0 ]; then
        warn "VIGNETTES_RESEAUX_CIBLES posée, mais aucun ouvrier ne tourne — rien à rattacher"
        return 0
    fi

    for conteneur in "${ouvriers[@]}"; do
    for reseau in $cibles; do
        [ -z "$reseau" ] && continue

        if ! "${DOCKER_PRIVILEGE[@]}" docker network inspect "$reseau" >/dev/null 2>&1; then
            # Non bloquant : la pile visée peut être arrêtée au moment où
            # celle-ci se déploie. L'atelier le dira à la première tâche.
            warn "Réseau « $reseau » absent — $conteneur non rattaché, les tâches vers cet environnement échoueront"
            continue
        fi

        rattaches="$("${DOCKER_PRIVILEGE[@]}" docker inspect "$conteneur" \
            --format '{{range $k,$v := .NetworkSettings.Networks}}{{$k}} {{end}}' 2>/dev/null)"
        case " $rattaches " in
            *" $reseau "*)
                ok "$conteneur déjà rattaché à « $reseau »"
                continue
                ;;
        esac

        if "${DOCKER_PRIVILEGE[@]}" docker network connect "$reseau" "$conteneur"; then
            ok "$conteneur rattaché à « $reseau »"
        else
            fail "Rattachement de $conteneur à « $reseau » impossible"
        fi
    done
    done
}

# Valeur d'une variable du fichier d'environnement, virgules et espaces rendus
# interchangeables. Même lecture que `profils_declares`, pour une liste.
valeur_env_liste() {
    # `|| true` indispensable : `grep` rend 1 quand il ne trouve rien, et avec
    # `set -o pipefail` le pipeline hérite de ce 1. L'affectation
    # `x="$(valeur_env_liste …)"` en prend alors le code, et `set -e` tue le
    # script — SANS un mot, puisque rien n'a été écrit. C'est exactement ce qui
    # a fait sortir le déploiement de prod en code 1 le 2026-11-05, après que
    # tout le travail utile était fait, en sautant le contrôle de santé final.
    #
    # `profils_declares` a la même forme et n'a jamais échoué : son appelant
    # l'emploie dans un `for … in $(…)`, position où le code de la substitution
    # ne déclenche pas `set -e`. Une affectation, elle, le déclenche.
    { grep -E "^${1}=" "$ENV_FILE" 2>/dev/null || true; } \
        | tail -1 | cut -d= -f2- | tr -d '"'"'"'\r' | tr ',' ' '
}

do_docker_up() {
    step 5 "Redémarrage des containers..."
    drop_legacy_containers
    prepare_generator_dir
    verifier_cloisonnement

    local -a services=( backend web )
    local -a drapeaux=()
    local profil
    for profil in $(profils_declares); do
        [ -z "$profil" ] && continue
        drapeaux+=( --profile "$profil" )
        case "$profil" in
            vignettes) services+=( vignettes-ouvrier ) ;;
            vignettes-prod) services+=( vignettes-ouvrier-prod ) ;;
            *) warn "Profil « $profil » déclaré mais sans service connu de deploy.sh" ;;
        esac
    done
    [ "${#drapeaux[@]}" -gt 0 ] && ok "Profils suivis : $(profils_declares)"

    if ! "${DOCKER_PRIVILEGE[@]}" ARBORE_ENV="$ARBORE_ENV" ARBORE_IMAGE_TAG="$IMAGE_TAG" \
        docker compose -p "$COMPOSE_PROJECT" --env-file "$ENV_FILE" \
        "${drapeaux[@]}" up -d "${services[@]}"; then
        fail "docker compose up a échoué"
        exit 1
    fi
    ok "Containers redémarrés"
    verifier_images_a_jour
    rattacher_ouvrier_aux_reseaux
    echo
}

# ───── [6/7] Logs de démarrage ────────────────────────────────────
do_show_logs() {
    step 6 "Logs de démarrage (10 dernières lignes)..."
    sleep 5
    "${DOCKER_COMPOSE[@]}" logs --tail 10 backend 2>&1 || true
    echo
}

# ───── [7/7] Health check ─────────────────────────────────────────
#
# Le backend expose /health en HTTP plain sur le port de son
# environnement (cf. issue #121 pour la migration HTTPS). Le check est
# bloquant : un health != 200 fait sortir en erreur pour signaler
# clairement qu'il faut intervenir.
# La communauté est désactivée avant publication. Un 404 confirme que
# l'ancienne surface publique n'est plus enregistrée par le backend.

# Ports publies par l'environnement DEPLOYE, et non ceux de la production.
#
# `docker-compose.yml` les tient de `PORT` et `WEB_PORT`, qui valent 8080 et
# 3000 par defaut et 8081 / 3001 cote dev. Les figer ici faisait interroger la
# pile PRIMAIRE a chaque deploiement non primaire : un `ARBORE_ENV=dev`
# annoncait « health 200 OK » en ayant mesure la production (#652).
env_port() {
    local nom="$1" defaut="$2" valeur=""
    valeur="$(grep -E "^${nom}=" "$ENV_FILE" 2>/dev/null | tail -1 | cut -d= -f2- | tr -d '"'"'"' \r')"
    case "$valeur" in
        ''|*[!0-9]*) printf '%s' "$defaut" ;;
        *)           printf '%s' "$valeur" ;;
    esac
}

check_community_disabled() {
    local code
    code="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 5 \
        http://localhost:$(env_port PORT 8080)/api/v1/community/feed || true)"

    if [ "$code" = "404" ]; then
        ok "Community disabled (404 attendu)"
    else
        fail "Community route: HTTP ${code:-000} (404 attendu tant que la modération n'est pas disponible)"
        exit 1
    fi
}

# Check web non bloquant : le conteneur Next écoute sur :3000. Un échec n'arrête
# pas le déploiement (le routage reverse-proxy / Cloudflare peut être posé après).
check_web() {
    local code
    code="$(curl -fsS -o /dev/null -w '%{http_code}' --max-time 5 http://localhost:$(env_port WEB_PORT 3000)/ || echo "000")"
    if [ "$code" = "200" ]; then
        ok "Web health 200 OK"
    else
        warn "Web: HTTP $code sur :3000 (non bloquant — voir 'sudo docker logs --tail 50 arbore-${ARBORE_ENV:-prod}-web')"
    fi
}

do_health_check() {
    step 7 "Health check..."
    local attempts=0
    local max_attempts=10
    local http_code=""

    while [ "$attempts" -lt "$max_attempts" ]; do
        http_code="$(curl -fsS -o /dev/null -w '%{http_code}' http://localhost:$(env_port PORT 8080)/health || echo "000")"
        if [ "$http_code" = "200" ]; then
            ok "Backend health 200 OK"
            check_community_disabled
            check_web
            echo
            return 0
        fi
        attempts=$((attempts + 1))
        sleep 2
    done

    fail "Health: HTTP $http_code (après ${max_attempts} essais espacés de 2s)"
    fail "Vérifier les logs : sudo docker logs --tail 50 arbore-${ARBORE_ENV:-prod}-backend"
    exit 1
}

# ───── Footer ─────────────────────────────────────────────────────
footer() {
    printf '%b========================================%b\n' "$GREEN" "$NC"
    printf '%b  ✅ Déploiement terminé                %b\n' "$GREEN" "$NC"
    printf '%b========================================%b\n' "$GREEN" "$NC"
}

# ───── Main ───────────────────────────────────────────────────────
main() {
    banner
    require_prereqs
    do_git_pull
    do_apply_ops
    do_db_snapshot
    do_docker_images
    do_docker_up
    do_show_logs
    do_health_check
    footer
}

main "$@"
