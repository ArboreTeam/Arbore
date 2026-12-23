#!/usr/bin/env bash
# relancer-conteneurs-malades.sh — relance un conteneur Arbore « unhealthy ».
#
# Constat 8 de l'audit BC06 (23/12/2026). `restart: unless-stopped` relance un
# conteneur qui S'ARRÊTE, pas un conteneur qui tourne en échouant à son
# contrôle de santé : Docker marque l'état et n'agit pas. Ce script, lancé
# toutes les 2 minutes par relancer-conteneurs-malades.timer, comble ce trou.
#
# Pourquoi pas `autoheal` en conteneur : il faut lui monter
# /var/run/docker.sock, ce qui donne à un conteneur tiers un accès équivalent
# à root sur la machine.
#
# Gardes :
#   - seuls `arbore-*-backend` et `arbore-*-web` sont concernés, pas les
#     vignettes ni rien d'autre ;
#   - au plus $PLAFOND relances par heure et par conteneur. Au-delà, la cause
#     est extérieure (Atlas, réseau, disque) et relancer en boucle n'y changerait
#     rien : le script abandonne, le journalise en erreur et sort en échec, ce
#     qui rend l'unité « failed » dans `systemctl --failed`.
#
# Journal : `journalctl -t relance-conteneurs`.
set -euo pipefail

ETAT="${ARBORE_RELANCES_ETAT:-/var/lib/arbore-relances}"
PLAFOND="${ARBORE_RELANCES_PLAFOND:-3}"
FENETRE_S=3600
DOCKER="${DOCKER:-docker}"
ETIQUETTE="relance-conteneurs"

journaliser() { # priorité, message
    logger -p "user.$1" -t "$ETIQUETTE" -- "$2" 2>/dev/null || true
    printf '%s %s\n' "$1" "$2"
}

mkdir -p "$ETAT"
chmod 700 "$ETAT"

maintenant="$(date +%s)"
seuil=$((maintenant - FENETRE_S))
echec=0

noms="$("$DOCKER" ps --filter health=unhealthy --format '{{.Names}}')"
for nom in $noms; do
    case "$nom" in
        arbore-*-backend|arbore-*-web) ;;
        *) continue ;;
    esac

    trace="$ETAT/$nom"
    touch "$trace"
    # Ne garder que l'heure écoulée : le fichier ne grossit pas.
    awk -v seuil="$seuil" '$1 > seuil' "$trace" > "$trace.tmp" && mv "$trace.tmp" "$trace"
    recentes="$(wc -l < "$trace" | tr -d ' ')"

    if [ "$recentes" -ge "$PLAFOND" ]; then
        journaliser err "$nom unhealthy, $recentes relances dans l'heure : abandon, intervention requise"
        echec=1
        continue
    fi

    journaliser warning "relance de $nom (unhealthy), $((recentes + 1))/$PLAFOND dans l'heure"
    echo "$maintenant" >> "$trace"
    if ! "$DOCKER" restart --time 20 "$nom" > /dev/null; then
        journaliser err "échec de la relance de $nom"
        echec=1
    fi
done

exit "$echec"
