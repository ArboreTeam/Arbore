#!/usr/bin/env python3
"""Vérifie que le jardin factice n'existe qu'en DEBUG.

Pour chaque fichier Swift de l'app, retire ce qui est compris entre `#if DEBUG`
et son `#else` ou `#endif` (les blocs imbriqués sont suivis), puis cherche
`MockGarden` dans ce qui reste : ce reste est exactement ce qu'une
configuration sans le drapeau DEBUG (Release, Dev) compile. La moindre
occurrence fait échouer.

Usage : garde_release.py <dossier des sources>
"""
import pathlib
import re
import sys

SI = re.compile(r"^\s*#if\b(.*)$")
SINON = re.compile(r"^\s*#else\b")
SINON_SI = re.compile(r"^\s*#elseif\b")
FIN = re.compile(r"^\s*#endif\b")


def hors_debug(texte):
    """Lignes compilées quand DEBUG n'est pas défini."""
    gardees = []
    pile = []  # True = la branche courante est compilée hors DEBUG
    for numero, ligne in enumerate(texte.splitlines(), 1):
        si = SI.match(ligne)
        if si:
            condition = si.group(1).strip()
            # `#if DEBUG` et `#if DEBUG && X` ne sont pas compilés hors DEBUG ;
            # toute autre condition est tenue pour possiblement vraie.
            exclue = bool(re.match(r"^DEBUG\b(\s*&&.*)?$", condition))
            pile.append(not exclue)
            continue
        if SINON.match(ligne) and pile:
            pile[-1] = not pile[-1]
            continue
        if SINON_SI.match(ligne) and pile:
            pile[-1] = True
            continue
        if FIN.match(ligne) and pile:
            pile.pop()
            continue
        if all(pile):
            gardees.append((numero, ligne))
    return gardees


def main():
    sources = pathlib.Path(sys.argv[1])
    fautes = []
    fichiers = 0
    accroches = 0
    for fichier in sorted(sources.rglob("*.swift")):
        texte = fichier.read_text(encoding="utf-8", errors="replace")
        if "MockGarden" not in texte:
            continue
        fichiers += 1
        accroches += texte.count("MockGarden")
        for numero, ligne in hors_debug(texte):
            sans_commentaire = ligne.split("//", 1)[0]
            if "MockGarden" in sans_commentaire:
                fautes.append(f"{fichier.relative_to(sources)}:{numero}: {ligne.strip()}")
    if fautes:
        print("Références au jardin factice hors de #if DEBUG :")
        print("\n".join(fautes))
        sys.exit(1)
    print(f"{fichiers} fichiers citent MockGarden, toujours sous #if DEBUG : rien n'en subsiste sans le drapeau DEBUG")


if __name__ == "__main__":
    main()
