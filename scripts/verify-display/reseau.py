#!/usr/bin/env python3
"""Bilan réseau d'une passe de vérification.

Croise deux sources indépendantes :
  - le journal écrit par l'app (`tmp/mockgarden/reseau.jsonl`) : chaque requête
    que l'interception a vue, servie localement ou refusée ;
  - les sockets du processus relevées par `lsof` pendant la capture : toute
    connexion vers une adresse qui n'est pas la machine elle-même est une
    sortie réelle, que l'interception aurait manquée.

Usage : reseau.py <reseau.jsonl> <sockets.txt> <sortie.json>
"""
import collections
import json
import pathlib
import re
import sys

LOCAL = re.compile(r"(127\.0\.0\.1|\[::1\]|localhost|\[fe80:)")


def main():
    journal, sockets, sortie = map(pathlib.Path, sys.argv[1:4])
    compte = collections.Counter()
    if journal.exists():
        for ligne in journal.read_text().splitlines():
            try:
                r = json.loads(ligne)
            except ValueError:
                continue
            chemin = re.sub(r"mockplante\d+", "<plante>", r.get("chemin", ""))
            chemin = re.sub(r"mockgarden\d+", "<jardin>", chemin)
            compte[(r.get("verdict"), r.get("methode"), r.get("hote"), chemin, r.get("statut"))] += 1

    releves = 0
    releves_app = 0
    lignes_sockets = 0
    temoin = "absent"
    sorties = collections.Counter()
    if sockets.exists():
        for ligne in sockets.read_text().splitlines():
            if ligne.startswith("TEMOIN"):
                temoin = ligne.split()[-1]
                continue
            if ligne.startswith("RELEVE"):
                releves += 1
                releves_app += 1 if ligne.split()[-1] != "0" else 0
                continue
            if not ligne.startswith("SOCKET"):
                continue
            lignes_sockets += 1
            champs = ligne.split()
            nom = champs[-2] if champs and champs[-1].startswith("(") else (champs[-1] if champs else "")
            # Une socket d'écoute (`*:port`) ou locale n'est pas une sortie.
            if "->" not in nom:
                continue
            distant = nom.split("->", 1)[1]
            if LOCAL.search(distant):
                continue
            sorties[distant] += 1

    requetes = [
        {"verdict": k[0], "methode": k[1], "hote": k[2], "chemin": k[3], "statut": k[4], "nombre": n}
        for k, n in sorted(compte.items(), key=lambda kv: (str(kv[0][0]), str(kv[0][2]), str(kv[0][3])))
    ]
    bilan = {
        "interceptees": sum(compte.values()),
        "locales": sum(n for k, n in compte.items() if k[0] == "locale"),
        "bloquees": sum(n for k, n in compte.items() if k[0] == "bloquee"),
        "ecritures": sum(n for k, n in compte.items() if k[1] not in ("GET", "HEAD")),
        "sorties": len(sorties),
        "adressesSorties": dict(sorties),
        "releves": releves,
        "relevesAppEnVie": releves_app,
        "lignesDeSockets": lignes_sockets,
        "temoinLsof": temoin,
        "methode": "Deux sources indépendantes. 1) Le journal de l'interception (URLProtocol) : chaque requête que l'app a "
                   "tenté d'émettre, servie localement ou refusée. 2) Les sockets Internet des processus ArboreUi (app et "
                   f"lanceur de tests), relevées par lsof pendant toute la capture : {releves} relevés, dont {releves_app} "
                   f"avec l'app en vie, {lignes_sockets} lignes de sockets, {len(sorties)} vers une adresse extérieure à la "
                   f"machine. Témoin lsof (socket d'un processus connu) : {temoin}. Limite : un relevé toutes les 0,25 s "
                   "environ peut manquer une connexion plus brève ; le journal de l'interception, lui, ne manque rien de ce "
                   "qui passe par URLSession.",
        "requetes": requetes,
    }
    sortie.write_text(json.dumps(bilan, ensure_ascii=False, indent=1))
    print(f"{bilan['interceptees']} requêtes interceptées ({bilan['locales']} servies localement, {bilan['bloquees']} refusées), "
          f"{bilan['sorties']} connexion sortante observée sur {releves} relevés ({releves_app} avec l'app en vie, témoin lsof : {temoin})")
    for adresse, nombre in sorties.items():
        print(f"  SORTIE : {adresse} ({nombre} relevés)")


if __name__ == "__main__":
    main()
