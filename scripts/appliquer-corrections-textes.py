#!/usr/bin/env python3
"""Applique à une base les corrections de textes relues dans `data/corrections/`.

C'est le pendant, pour les textes, de `appliquer-ops-mongo.py` : la préparation
se relit sans risque, l'écriture non. Ce script ne décide de rien, il applique
des lignes « avant → après » déjà produites et relues.

## Pourquoi un script à part, et non une section de plus

`appliquer-ops-mongo.py` écrit ce qu'on lui donne, sans regarder ce qu'il
remplace. Pour un `modelURL` c'est juste : la valeur est décidée ailleurs. Pour
un texte, non. Une correction a été relue **contre une valeur précise** ; si la
base a bougé depuis, la proposition ne vaut plus rien, et l'écrire remplacerait
un texte que personne n'a lu par la correction d'un autre.

D'où la seule règle de ce script : **il n'écrit que si la valeur en base est
exactement celle qui a été relue.**

## Ce que devient chaque ligne

| état | la base porte | ce que fait le script |
|---|---|---|
| à écrire | exactement `avant` | écrit `apres` |
| déjà appliquée | exactement `apres` | rien : le script est rejouable |
| divergente | autre chose | rien, et la ligne est nommée |
| introuvable | pas de fiche, ou pas de champ | rien, et la ligne est nommée |
| en attente | (statut « à relire ») | rien : une proposition non relue ne s'écrit pas |

Le garde-fou n'est pas seulement une lecture préalable : l'écriture elle-même
filtre sur `avant`. Entre la simulation et l'écriture, une fiche modifiée par
quelqu'un d'autre n'est donc pas écrasée.

## Ce qu'il refuse de lire

Avant d'ouvrir la base, chaque fichier est contrôlé, et un seul écart fait
refuser le lot entier :

  - **un champ hors de la liste blanche.** Seuls les textes s'écrivent :
    `description`, `translations.<langue>.…` et le `detail` des deux faits de
    toxicité. Le verdict (`value`), les drapeaux (`flags`) et la provenance
    (`evidence`) ne sont pas des textes : ce sont des valeurs closes ou des
    faits, et aucune correction rédactionnelle n'a à y toucher (#778, #781).
  - un `apres` vide, un `avant` égal à l'`apres`, deux lignes pour le même champ
    de la même fiche, un statut inconnu.

## Garde-fous repris de `appliquer-ops-mongo.py`

  - `--base` est obligatoire et se nomme explicitement, sans valeur par défaut.
  - sans `--appliquer`, le script ne fait que compter ce qu'il ferait.
  - l'URI ne transite jamais par la ligne de commande : elle est lue dans
    `MONGODB_URI`.

  MONGODB_URI=... python3 scripts/appliquer-corrections-textes.py \\
      --corrections data/corrections/securite-foyer.tsv \\
      --corrections data/corrections/tutoiement-fr.tsv \\
      --base arbore_dev [--appliquer] [--journal ecrit.tsv] [--inverser]
"""
from __future__ import annotations

import argparse
import os
import re
import sys
from pathlib import Path

COLONNES = ("type", "id", "plante", "champ", "statut", "motif", "avant", "apres")

# Une ligne ne s'écrit que si quelqu'un l'a validée, par règle ou à la main.
STATUTS_ECRITS = ("auto", "relu")
STATUTS = STATUTS_ECRITS + ("à relire",)

# Liste blanche des champs. Tout ce qui n'y est pas est refusé à la lecture.
RX_CHAMP = re.compile(
    r"^(?:description"
    r"|translations\.(?:fr|en|es|de)\.[A-Za-z]+(?:\.[A-Za-z]+)?(?:\.\d+)?"
    r"|botanicalProfile\.(?:petToxicity|childToxicity)\.detail)$")

A_ECRIRE, DEJA, DIVERGENTE, INTROUVABLE, EN_ATTENTE = (
    "à écrire", "déjà appliquée", "divergente", "introuvable", "en attente")


def desechapper(v: str) -> str:
    """Inverse de l'échappement des fichiers de corrections (\\t, \\n, \\r, \\\\)."""
    return re.sub(r"\\([tnr\\])", lambda m: {"t": "\t", "n": "\n", "r": "\r", "\\": "\\"}[m.group(1)], v)


def lire_corrections(chemin: Path) -> list[dict]:
    """Lit un fichier de corrections. Lève ValueError s'il n'a pas la forme attendue."""
    lignes = []
    with open(chemin, encoding="utf-8", newline="") as f:
        entete = f.readline().rstrip("\n").split("\t")
        if tuple(entete) != COLONNES:
            raise ValueError(f"{chemin} : en-tête inattendu {entete}")
        for no, brut in enumerate(f, start=2):
            brut = brut.rstrip("\n")
            if not brut:
                continue
            cellules = brut.split("\t")
            if len(cellules) != len(COLONNES):
                raise ValueError(f"{chemin}:{no} : {len(cellules)} colonnes, {len(COLONNES)} attendues")
            ligne = {c: desechapper(v) for c, v in zip(COLONNES, cellules)}
            ligne["origine"] = f"{chemin.name}:{no}"
            lignes.append(ligne)
    return lignes


def ecarts(lignes: list[dict]) -> list[str]:
    """Nomme ce qui rend un lot irrecevable. Une liste vide vaut feu vert."""
    fautes, vus = [], set()
    for ligne in lignes:
        ou = ligne.get("origine", "?")
        if not RX_CHAMP.match(ligne["champ"]):
            fautes.append(f"{ou} : champ hors liste blanche « {ligne['champ']} »")
        if ligne["statut"] not in STATUTS:
            fautes.append(f"{ou} : statut inconnu « {ligne['statut']} »")
        if not re.fullmatch(r"[0-9a-f]{24}", ligne["id"]):
            fautes.append(f"{ou} : identifiant de fiche mal formé « {ligne['id']} »")
        if ligne["statut"] in STATUTS_ECRITS:
            if not ligne["apres"].strip():
                fautes.append(f"{ou} : « apres » vide")
            if ligne["avant"] == ligne["apres"]:
                fautes.append(f"{ou} : « avant » et « apres » identiques")
        cle = (ligne["id"], ligne["champ"])
        if cle in vus:
            fautes.append(f"{ou} : deuxième ligne pour {ligne['id']} {ligne['champ']}")
        vus.add(cle)
    return fautes


def inverser(lignes: list[dict]) -> list[dict]:
    """Rend le lot qui défait celui-ci : chaque « apres » redevient l'« avant »."""
    return [dict(ligne, avant=ligne["apres"], apres=ligne["avant"])
            for ligne in lignes if ligne["statut"] in STATUTS_ECRITS]


_ABSENT = object()


def valeur(doc, chemin: str):
    """Valeur portée par `doc` au chemin pointé, ou `_ABSENT`.

    Un segment numérique désigne un rang de liste, comme dans un `$set` Mongo.
    """
    courant = doc
    for segment in chemin.split("."):
        if isinstance(courant, dict) and segment in courant:
            courant = courant[segment]
        elif isinstance(courant, list) and segment.isdigit() and int(segment) < len(courant):
            courant = courant[int(segment)]
        else:
            return _ABSENT
    return courant


def classer(doc: dict | None, ligne: dict) -> str:
    """Dit ce qu'il advient d'une ligne face à la fiche telle qu'elle est en base."""
    if ligne["statut"] not in STATUTS_ECRITS:
        return EN_ATTENTE
    if doc is None:
        return INTROUVABLE
    actuelle = valeur(doc, ligne["champ"])
    if actuelle is _ABSENT:
        return INTROUVABLE
    if actuelle == ligne["avant"]:
        return A_ECRIRE
    if actuelle == ligne["apres"]:
        return DEJA
    return DIVERGENTE


def planifier(plants, lignes: list[dict], vers_id) -> dict[str, list[dict]]:
    """Range chaque ligne dans son état, en ne lisant chaque fiche qu'une fois."""
    plan: dict[str, list[dict]] = {e: [] for e in (A_ECRIRE, DEJA, DIVERGENTE, INTROUVABLE, EN_ATTENTE)}
    fiches: dict[str, dict | None] = {}
    for ligne in lignes:
        if ligne["statut"] in STATUTS_ECRITS and ligne["id"] not in fiches:
            fiches[ligne["id"]] = plants.find_one({"_id": vers_id(ligne["id"])})
        plan[classer(fiches.get(ligne["id"]), ligne)].append(ligne)
    return plan


def ecrire(plants, lignes: list[dict], vers_id) -> tuple[list[dict], list[dict]]:
    """Écrit les lignes une par une. Rend (écrites, manquées).

    Le filtre porte la valeur attendue : une fiche modifiée entre la lecture et
    l'écriture ne correspond plus, l'écriture ne touche rien et la ligne est
    rendue comme manquée plutôt que comptée à tort.
    """
    ecrites, manquees = [], []
    for ligne in lignes:
        resultat = plants.update_one(
            {"_id": vers_id(ligne["id"]), ligne["champ"]: ligne["avant"]},
            {"$set": {ligne["champ"]: ligne["apres"]}})
        (ecrites if resultat.matched_count == 1 else manquees).append(ligne)
    return ecrites, manquees


def echapper(v: str) -> str:
    return v.replace("\\", "\\\\").replace("\t", "\\t").replace("\n", "\\n").replace("\r", "\\r")


def ecrire_journal(lignes: list[dict], chemin: Path) -> None:
    with open(chemin, "w", encoding="utf-8", newline="") as f:
        f.write("\t".join(COLONNES) + "\n")
        for ligne in lignes:
            f.write("\t".join(echapper(ligne[c]) for c in COLONNES) + "\n")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--corrections", required=True, action="append", type=Path,
                    help="fichier de corrections ; peut être répété")
    ap.add_argument("--base", required=True, help="nom de la base, à nommer explicitement")
    ap.add_argument("--appliquer", action="store_true", help="sans ce drapeau, rien n'est écrit")
    ap.add_argument("--inverser", action="store_true",
                    help="défait le lot : remet « avant » là où la base porte « apres »")
    ap.add_argument("--journal", type=Path, help="écrit ici les lignes réellement écrites")
    args = ap.parse_args()

    lignes: list[dict] = []
    for chemin in args.corrections:
        lignes.extend(lire_corrections(chemin))
    fautes = ecarts(lignes)
    if fautes:
        print(f"lot refusé, {len(fautes)} écart(s) :", file=sys.stderr)
        for faute in fautes[:20]:
            print(f"    {faute}", file=sys.stderr)
        return 2
    if args.inverser:
        lignes = inverser(lignes)

    uri = os.environ.get("MONGODB_URI", "").strip()
    if not uri:
        print("MONGODB_URI absente de l'environnement", file=sys.stderr)
        return 2

    from pymongo import MongoClient  # importé tard : absent des machines sans ce besoin
    from bson import ObjectId

    plants = MongoClient(uri)[args.base]["plants"]
    plan = planifier(plants, lignes, ObjectId)

    print(f"  base                   : {args.base}{'  (lot inversé)' if args.inverser else ''}", file=sys.stderr)
    print(f"  lignes lues            : {len(lignes)}", file=sys.stderr)
    for etat in (A_ECRIRE, DEJA, EN_ATTENTE, DIVERGENTE, INTROUVABLE):
        print(f"  {etat:<22} : {len(plan[etat])}", file=sys.stderr)
    for etat in (DIVERGENTE, INTROUVABLE):
        for ligne in plan[etat][:15]:
            print(f"      {etat} : {ligne['id']} {ligne['champ']} ({ligne['origine']})", file=sys.stderr)
        if len(plan[etat]) > 15:
            print(f"      … et {len(plan[etat]) - 15} autres", file=sys.stderr)

    if not args.appliquer:
        print("  simulation : rien n'a été écrit (ajouter --appliquer)", file=sys.stderr)
        return 0

    ecrites, manquees = ecrire(plants, plan[A_ECRIRE], ObjectId)
    print(f"  écrit dans {args.base} : {len(ecrites)} champ(s)", file=sys.stderr)
    for ligne in manquees:
        print(f"      MANQUÉE (fiche modifiée entre-temps) : {ligne['id']} {ligne['champ']}", file=sys.stderr)
    if args.journal:
        ecrire_journal(ecrites, args.journal)
        print(f"  journal : {args.journal}", file=sys.stderr)
    return 1 if (manquees or plan[DIVERGENTE] or plan[INTROUVABLE]) else 0


if __name__ == "__main__":
    sys.exit(main())
