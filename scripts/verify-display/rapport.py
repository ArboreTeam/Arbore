#!/usr/bin/env python3
"""Analyse des captures et rapport de scripts/verify-display.sh.

Entrées (toutes produites par le script) :
  <travail>/captures/<variante>/<écran>__pNN.{png,json,mesures.json}
  <travail>/kit/ecrans.json et ses images
  <travail>/symboles-sf.json, <travail>/reseau.json, <travail>/manifeste.json

Sorties, dans le dossier de rapport :
  index.html              rapport autonome, kit | app | app en Accessibilité 3
  images/                 captures réduites (JPEG) et téléphones du kit
  resume.json             les signalements, par écran
  symboles-sf-restants.md la liste des symboles SF hors RA

Code de retour : 0 sans alerte, 1 s'il y en a au moins une.

Usage : rapport.py <travail> <rapport> <csv des icônes> [exceptions.json]
"""
import csv
import html
import json
import pathlib
import re
import shutil
import subprocess
import sys
import unicodedata
from datetime import datetime

VARIANTES = [
    ("clair-defaut", "clair", "défaut"),
    ("clair-ax3", "clair", "Accessibilité 3"),
    ("sombre-defaut", "sombre", "défaut"),
    ("sombre-ax3", "sombre", "Accessibilité 3"),
]

# Écran de l'app → (titre lisible, motifs cherchés dans les TITRES du kit, nom
# de l'écran dans le CSV des icônes). Les titres du kit ne sont pas recopiés
# ici : ils sont lus dans `kit/ecrans.json` et rapprochés par ces motifs.
ECRANS = [
    ("accueil", "Accueil", [r"^accueil"], "Accueil"),
    ("catalogue", "Catalogue", [r"^catalogue"], None),
    ("fiche", "Fiche plante", [r"^fiche plante"], "Fiche plante"),
    ("sante", "Page santé", [r"sante"], "Page santé"),
    ("guide-lumiere", "Guide · Lumière", [r"guide.*lumiere"], "Guide · Lumière"),
    ("guide-eau", "Guide · Eau", [r"guide.*eau"], "Guide · Eau"),
    ("guide-sol", "Guide · Sol et pot", [r"guide.*sol"], "Guide · Sol et pot"),
    ("guide-securite", "Guide · Sécurité du foyer", [r"guide.*securite"], "Guide · Sécurité du foyer"),
    ("guide-cycle", "Guide · Cycle de vie", [r"guide.*cycle"], "Guide · Cycle de vie"),
    ("guide-entretien", "Guide · Entretien", [r"guide.*entretien"], "Guide · Entretien"),
    ("profil", "Profil", [r"^profil"], "Profil"),
    ("questionnaire-intro", "Questionnaire · introduction", [], None),
    ("questionnaire-style", "Questionnaire · style", [r"questionnaire.*etape"], None),
    ("questionnaire-spaceType", "Questionnaire · choisir l'espace", [r"questionnaire.*etape"], "Questionnaire · une étape"),
    ("questionnaire-exposure", "Questionnaire · exposition", [r"questionnaire.*etape"], None),
    ("questionnaire-maintenance", "Questionnaire · entretien", [r"questionnaire.*etape"], None),
    ("questionnaire-safety", "Questionnaire · sécurité", [r"questionnaire.*etape"], None),
    ("questionnaire-soil", "Questionnaire · sol", [r"questionnaire.*etape"], None),
    ("questionnaire-scanMethod", "Questionnaire · méthode de mesure", [], None),
    ("questionnaire-aiSuggestion", "Questionnaire · jardin suggéré", [r"jardin suggere"], None),
    ("jardin-plan", "Mon jardin · Plan", [r"mon jardin.*plan"], "Mon jardin · Plan"),
    ("jardin-plan-toucher", "Mon jardin · Plan, plante touchée", [], None),
    ("jardin-soins", "Mon jardin · Soins", [r"mon jardin.*soins"], "Mon jardin · Soins"),
    ("celebration", "Jardin créé · célébration", [r"celebration"], "Jardin créé · célébration"),
]

COTES = ["haut", "droite", "bas", "gauche"]

# Le CSV nomme l'endroit comme la maquette ; l'app l'écrit parfois autrement.
# Identifiant du CSV → libellé réellement affiché, pour retrouver la ligne.
LIBELLES_DANS_L_APP = {
    "accueil.creer-un-nouveau-jardin": "Créer un futur jardin",
    "g-sol.sol-et-pot": "Substrat et pot",
    "profil.infos-personnelles": "Informations personnelles",
    "profil.mot-de-passe": "Changer le mot de passe",
    "profil.confidentialite": "Politique de confidentialité",
    "plan.orientation": "Orientation principale",
}


def norme(texte):
    texte = unicodedata.normalize("NFD", texte or "")
    texte = "".join(c for c in texte if unicodedata.category(c) != "Mn")
    texte = texte.replace("’", "'").replace("…", "...").lower()
    return re.sub(r"\s+", " ", texte).strip()


def alnum(texte):
    return re.sub(r"[^a-z0-9]", "", norme(texte))


def intersection(a, b):
    x = max(a[0], b[0])
    y = max(a[1], b[1])
    l = min(a[0] + a[2], b[0] + b[2]) - x
    h = min(a[1] + a[3], b[1] + b[3]) - y
    return (x, y, l, h) if l > 0 and h > 0 else None


def aire(c):
    return max(c[2], 0) * max(c[3], 0)


def contient(a, b, marge=0.0):
    return (b[0] >= a[0] - marge and b[1] >= a[1] - marge
            and b[0] + b[2] <= a[0] + a[2] + marge and b[1] + b[3] <= a[1] + a[3] + marge)


# Calques posés par le système (voile de la barre d'onglets) : ni images de
# l'app, ni contenu.
CALQUES_SYSTEME = {"AdditionalDimmingOverlay"}
SYMBOLE = re.compile(r"^[a-z0-9]+(\.[a-z0-9]+)*$")


def aplatir(arbre):
    """Liste à plat des nœuds, chacun avec ses ancêtres (types) et son parent."""
    noeuds = []

    def descendre(n, chemin, ancetres, parent, zone=None):
        if n.get("identifiant") in CALQUES_SYSTEME:
            return
        entree = {
            "type": n.get("type", "autre"),
            "libelle": n.get("libelle", ""),
            "identifiant": n.get("identifiant", ""),
            "cadre": n.get("cadre", [0, 0, 0, 0]),
            "chemin": chemin,
            "ancetres": ancetres,
            "parent": parent,
            # Cadre de la zone de défilement la plus proche qui contient ce
            # nœud : ce qui en sort est rogné par elle, donc pas affiché.
            "zone": zone,
        }
        noeuds.append(entree)
        if entree["type"] == "defilement" and aire(entree["cadre"]) > 0:
            zone = entree["cadre"]
        for rang, enfant in enumerate(n.get("enfants", [])):
            descendre(enfant, f"{chemin}/{rang}", ancetres + [entree["type"]], entree, zone)

    descendre(arbre, "", [], None)
    return noeuds


class Page:
    def __init__(self, fichier_json):
        self.base = fichier_json.with_suffix("")
        fiche = json.loads(fichier_json.read_text())
        self.ecran = fiche["ecran"]
        self.rang = fiche["page"]
        self.plante = fiche.get("plante")
        self.fenetre = fiche["fenetre"]
        self.noeuds = aplatir(fiche["arbre"])
        mesures = pathlib.Path(str(self.base) + ".mesures.json")
        donnees = json.loads(mesures.read_text()) if mesures.exists() else {}
        self.lignes = donnees.get("lignes", [])
        self.images = {i["chemin"]: i for i in donnees.get("images", [])}
        self.png = self.base.with_suffix(".png")
        barres = [n for n in self.noeuds if n["type"] == "barre-onglets" and aire(n["cadre"]) > 0]
        self.onglets = max(barres, key=lambda n: aire(n["cadre"]))["cadre"] if barres else None

        # Zone où le contenu défilant est réellement lisible : sous l'en-tête
        # fixe (titre, bouton retour), au-dessus de la barre d'onglets. Un
        # élément qui défile hors de cette zone est recouvert, pas affiché.
        H = self.fenetre[3]
        self.haut, self.bas = 0.0, H
        if any(n["type"] == "defilement" for n in self.noeuds):
            for n in self.noeuds:
                if n["type"] not in ("texte", "bouton") or "defilement" in n["ancetres"] or "barre-onglets" in n["ancetres"]:
                    continue
                c = n["cadre"]
                if aire(c) <= 0 or c[3] > 0.3 * H:
                    continue
                if c[1] + c[3] / 2 < 0.35 * H:
                    self.haut = max(self.haut, c[1] + c[3])
                # Barre d'action fixe en bas d'écran (« Continuer ») : le contenu passe dessous.
                elif c[1] + c[3] / 2 > 0.78 * H:
                    self.bas = min(self.bas, c[1])
        if self.onglets:
            self.bas = min(self.bas, self.onglets[1])

    def visible(self, cadre, entier=True):
        ecran = [0, 0, self.fenetre[2], self.fenetre[3]]
        if entier:
            return aire(cadre) > 0 and contient(ecran, cadre, 0.5)
        return intersection(ecran, cadre) is not None

    def lisible(self, noeud):
        """Entièrement visible ET non recouvert par une barre fixe."""
        c = noeud["cadre"]
        if not self.visible(c):
            return False
        if "defilement" in noeud["ancetres"]:
            # Sous un titre fixe plus haut que le tiers de l'écran (grands
            # textes), `haut` ne suffit pas : la zone de défilement elle-même
            # dit où le contenu est rogné.
            z = noeud.get("zone")
            if z and (c[1] < z[1] - 0.5 or c[1] + c[3] > z[1] + z[3] + 0.5):
                return False
            return c[1] >= self.haut - 0.5 and c[1] + c[3] <= self.bas + 0.5
        return True


def charger(travail):
    captures = {}
    for variante, _, _ in VARIANTES:
        dossier = travail / "captures" / variante
        pages = {}
        if dossier.exists():
            for fichier in sorted(dossier.glob("*__p[0-9][0-9].json")):
                page = Page(fichier)
                pages.setdefault(page.ecran, []).append(page)
        captures[variante] = pages
    return captures


class Signalements:
    def __init__(self, exceptions):
        self.liste = []
        self.exceptions = exceptions
        self.vus = set()

    def ajouter(self, ecran, variante, page, genre, message, cadre=None, niveau="alerte", cle=None):
        cle = (ecran, variante, genre, cle or message)
        if cle in self.vus:
            return
        self.vus.add(cle)
        raison = None
        for exception in self.exceptions:
            if exception.get("genre") not in (None, genre):
                continue
            if exception.get("ecran") not in (None, ecran) and not re.fullmatch(exception.get("ecran", ""), ecran):
                continue
            if exception.get("contient") and norme(exception["contient"]) not in norme(message):
                continue
            raison = exception.get("raison", "exception consignée")
            break
        self.liste.append({
            "ecran": ecran, "variante": variante, "page": page, "genre": genre, "message": message,
            "cadre": [round(v, 1) for v in cadre] if cadre else None,
            "niveau": "accepte" if raison else niveau, "raison": raison,
        })


# ---------------------------------------------------------------- détections

def textes_coupes(page, variante, s, dans=None, hors=()):
    """Un texte est coupé quand l'IMAGE montre des points de suspension que le
    libellé d'accessibilité, lui, n'a pas.

    `dans` limite la recherche aux lignes dont le centre est dans ce cadre ;
    `hors` écarte celles dont le centre tombe dans l'un de ces cadres."""
    def centre_dans(c, zone):
        x, y = c[0] + c[2] / 2, c[1] + c[3] / 2
        return zone[0] <= x <= zone[0] + zone[2] and zone[1] <= y <= zone[1] + zone[3]
    zones_barres = [n["cadre"] for n in page.noeuds if n["type"] in ("barre-onglets",) and aire(n["cadre"]) > 0]
    etiquetes = [n for n in page.noeuds if n["libelle"] and aire(n["cadre"]) > 0 and n["type"] != "application"]
    for ligne in page.lignes:
        texte = ligne["texte"].strip()
        if len(texte) < 5 or not re.search(r"(…|\.\.\.)\s*$", texte):
            continue
        cadre = ligne["cadre"]
        if dans is not None and not centre_dans(cadre, dans):
            continue
        if any(centre_dans(cadre, z) for z in hors):
            continue
        if any(intersection(cadre, z) for z in zones_barres):
            continue
        if cadre[1] + cadre[3] > page.bas:
            continue
        centre = (cadre[0] + cadre[2] / 2, cadre[1] + cadre[3] / 2)
        porteurs = [n for n in etiquetes
                    if n["cadre"][0] - 2 <= centre[0] <= n["cadre"][0] + n["cadre"][2] + 2
                    and n["cadre"][1] - 2 <= centre[1] <= n["cadre"][1] + n["cadre"][3] + 2]
        porteur = min(porteurs, key=lambda n: aire(n["cadre"])) if porteurs else None
        libelle = porteur["libelle"] if porteur else ""
        if "…" in libelle or "..." in libelle:
            continue  # points de suspension écrits dans le texte lui-même
        debut = alnum(texte)[:12]
        if cadre[1] < page.haut - 1:
            continue
        if libelle and debut and debut not in alnum(libelle):
            # La ligne lue n'appartient pas à ce libellé : on ne conclut pas.
            libelle = ""
        if libelle:
            s.ajouter(page.ecran, variante, page.rang, "texte-coupe",
                      f"Texte coupé : « {texte} ». Libellé entier : « {libelle[:160]} ».", cadre, cle=alnum(libelle)[:40])
        else:
            # Points de suspension lus, mais aucun libellé pour les confirmer :
            # la lecture a pu se tromper. Indice, pas alerte.
            s.ajouter(page.ecran, variante, page.rang, "texte-coupe",
                      f"Texte peut-être coupé : « {texte} » (aucun libellé d'accessibilité ne correspond à cette ligne).",
                      cadre, niveau="a-verifier", cle=alnum(texte)[:40])


def textes_coupes_dans_la_fiche(page, variante, s):
    fiche = cadre_de(page, "plan.sheet")
    if not fiche:
        return
    description = cadre_de(page, "plan.sheet.description")
    textes_coupes(page, variante, s, dans=fiche, hors=[description] if description else [])


def lignes_dans(page, cadre):
    """Le texte lu dans l'image à l'intérieur de `cadre`, et dans la zone où
    le contenu est lisible, en ordre de lecture (haut en bas, gauche à droite)."""
    retenues = []
    for ligne in page.lignes:
        c = ligne["cadre"]
        cx, cy = c[0] + c[2] / 2, c[1] + c[3] / 2
        if not (cadre[0] <= cx <= cadre[0] + cadre[2] and cadre[1] <= cy <= cadre[1] + cadre[3]):
            continue
        if cy < page.haut - 1 or cy > page.bas + 1:
            continue
        retenues.append(ligne)
    retenues.sort(key=lambda l: (round(l["cadre"][1] / 4), l["cadre"][0]))
    return alnum(" ".join(l["texte"] for l in retenues))


def cadre_de(page, identifiant):
    for n in page.noeuds:
        if n.get("identifiant") == identifiant and aire(n["cadre"]) > 0:
            return n["cadre"]
    return None


def noms_du_plan(captures, manifeste, s):
    """Chaque plante du jardin factice doit pouvoir se lire sur l'écran du
    plan, d'après le texte lu dans l'IMAGE (pas l'arbre d'accessibilité).

    - Aux tailles Accessibilité : dans la légende sous le plan (`plan.legend`),
      qui porte tous les noms (UI Kit §9, numéros + légende dès AX1). Un nom
      absent est une alerte.
    - Au texte par défaut : le plan masque une étiquette qui en gêne une autre
      (UI Kit v0.20, v0.21), c'est voulu. Un nom absent du plan doit alors
      s'afficher quand on touche la plante (captures `jardin-plan-toucher`).
      Sinon, alerte."""
    noms = [p["nom"] for p in manifeste.get("plantes", []) if p.get("nom")]
    if not noms:
        return
    for variante, _, taille in VARIANTES:
        pages = captures.get(variante, {}).get("jardin-plan", [])
        if not pages:
            continue
        grande = taille != "défaut"
        if grande:
            lu = ""
            legende_vue = False
            for page in pages:
                cadre = cadre_de(page, "plan.legend")
                if cadre:
                    legende_vue = True
                    lu += lignes_dans(page, cadre)
            for nom in noms:
                if alnum(nom) in lu:
                    continue
                message = (f"Nom de plante absent de la légende du plan : « {nom} »." if legende_vue
                           else f"Aucune légende sous le plan : « {nom} » ne s'y lit pas.")
                s.ajouter("jardin-plan", variante, 0, "nom-de-plante", message, cle=alnum(nom))
            continue
        sur_le_plan = ""
        for page in pages:
            cadre = cadre_de(page, "plan.map")
            if cadre:
                sur_le_plan += lignes_dans(page, cadre)
        touchees = {}
        for page in captures.get(variante, {}).get("jardin-plan-toucher", []):
            libelle = re.sub(r"^\d+\.\s*", "", page.plante or "")
            touchees[alnum(libelle)] = page
        for nom in noms:
            cle = alnum(nom)
            if cle in sur_le_plan:
                continue
            page = touchees.get(cle)
            if page is None:
                s.ajouter("jardin-plan", variante, 0, "nom-de-plante",
                          f"« {nom} » n'est pas sur le plan, et aucune capture ne la montre touchée.", cle=cle)
                continue
            plein_ecran = [0, 0, page.fenetre[2], page.fenetre[3]]
            if cle not in lignes_dans(page, plein_ecran):
                s.ajouter("jardin-plan-toucher", variante, page.rang, "nom-de-plante",
                          f"« {nom} » touchée : son nom ne s'affiche pas.", cle=cle)


def textes_superposes(page, variante, s):
    textes = [n for n in page.noeuds if n["type"] == "texte" and n["libelle"] and page.lisible(n)]
    for i, a in enumerate(textes):
        for b in textes[i + 1:]:
            if a["libelle"] == b["libelle"]:
                continue
            # Élément combiné (`.accessibilityElement(children: .combine)`) : l'arbre
            # garde ses textes en enfants, sous le même cadre. Contenant et
            # contenu ne se chevauchent pas.
            if b["chemin"].startswith(a["chemin"] + "/") or a["chemin"].startswith(b["chemin"] + "/"):
                continue
            # Un en-tête fixe et un contenu qui défile dessous ne se chevauchent pas : l'un cache l'autre.
            if ("defilement" in a["ancetres"]) != ("defilement" in b["ancetres"]):
                continue
            commun = intersection(a["cadre"], b["cadre"])
            if not commun or commun[2] < 4 or commun[3] < 4:
                continue
            if aire(commun) < 0.30 * min(aire(a["cadre"]), aire(b["cadre"])):
                continue
            paire = sorted([a["libelle"][:60], b["libelle"][:60]])
            s.ajouter(page.ecran, variante, page.rang, "textes-superposes",
                      f"Deux textes se chevauchent : « {paire[0]} » et « {paire[1]} ».", commun, cle="|".join(paire))


def sous_les_onglets(page, variante, derniere, s):
    """En bas de défilement, plus rien ne doit rester sous la barre d'onglets ;
    et un élément fixe (hors zone défilante) ne doit jamais y être."""
    if not page.onglets:
        return
    for n in page.noeuds:
        if n["type"] not in ("texte", "bouton", "image", "champ", "interrupteur", "lien"):
            continue
        if "barre-onglets" in n["ancetres"] or n["type"] == "barre-onglets":
            continue
        if not page.visible(n["cadre"], entier=False):
            continue
        commun = intersection(n["cadre"], page.onglets)
        if not commun or commun[2] < 8 or commun[3] < 8:
            continue
        # Un conteneur plein écran (bouton enveloppant une carte) n'est pas « sous » la barre.
        if n["cadre"][3] > 0.6 * page.fenetre[3]:
            continue
        fixe = "defilement" not in n["ancetres"]
        if not (fixe or derniere):
            continue
        nom = n["libelle"] or n["identifiant"] or n["type"]
        motif = "élément fixe" if fixe else "en fin de défilement"
        s.ajouter(page.ecran, variante, page.rang, "sous-onglets",
                  f"Sous la barre d'onglets ({motif}) : {n['type']} « {nom[:80]} », recouvert sur {commun[3]:.0f} pt.",
                  n["cadre"], cle=nom[:60])


def images_vides(page, variante, s):
    for n in page.noeuds:
        if n["type"] != "image":
            continue
        cadre = n["cadre"]
        nom = n["identifiant"] or n["libelle"] or "image sans nom"
        if (cadre[2] < 1 or cadre[3] < 1) and page.visible(n["parent"]["cadre"] if n["parent"] else cadre, entier=False):
            s.ajouter(page.ecran, variante, page.rang, "image-vide",
                      f"Image de taille nulle : « {nom[:80]} ».", None, niveau="a-verifier", cle=nom[:60])
            continue
        if not page.lisible(n) or cadre[2] < 12 or cadre[3] < 12 or "barre-onglets" in n["ancetres"]:
            continue
        mesure = page.images.get(n["chemin"], {}).get("mesure")
        if mesure and mesure.get("ecartType", 99) < 1.5:
            s.ajouter(page.ecran, variante, page.rang, "image-vide",
                      f"Image vide (aplat uni) : « {nom[:80]} », {cadre[2]:.0f} × {cadre[3]:.0f} pt.", cadre, cle=nom[:60])


def est_icone_da(n):
    return n["identifiant"].startswith("arbore-icon:")


def icones_debordantes(page, variante, s):
    """Icône de la DA rognée, bord à bord, ou qui sort de son cadre."""
    textes = [n for n in page.noeuds if n["type"] == "texte" and n["libelle"] and page.visible(n["cadre"], entier=False)]
    for n in page.noeuds:
        if n["type"] != "image" or not est_icone_da(n) or not page.lisible(n):
            continue
        nom = n["identifiant"].split(":", 1)[1]
        court = nom.split("__")[1] + " · " + nom.split("__")[2] if nom.count("__") >= 2 else nom
        cadre = n["cadre"]
        # À moins de 6 pt d'une barre fixe, l'anneau de mesure mord sur la barre.
        if cadre[1] < page.haut + 6 or cadre[1] + cadre[3] > page.bas - 6:
            continue
        # Même marge contre le bord de la zone de défilement, qui rogne net.
        zone = n.get("zone")
        if zone and (cadre[1] < zone[1] + 6 or cadre[1] + cadre[3] > zone[1] + zone[3] - 6):
            continue
        for t in textes:
            # Un titre fixe et une icône qui défile dessous : l'un cache l'autre.
            if ("defilement" in t["ancetres"]) != ("defilement" in n["ancetres"]):
                continue
            commun = intersection(cadre, t["cadre"])
            if commun and commun[2] > 2 and commun[3] > 2:
                s.ajouter(page.ecran, variante, page.rang, "icone-deborde",
                          f"L'icône {court} chevauche le texte « {t['libelle'][:60]} » sur {commun[2]:.0f} × {commun[3]:.0f} pt.",
                          cadre, cle=f"{nom}|texte|{t['libelle'][:40]}")
        parent = n["parent"]
        if parent and aire(parent["cadre"]) > 0 and not contient(parent["cadre"], cadre, 1.0):
            s.ajouter(page.ecran, variante, page.rang, "icone-deborde",
                      f"L'icône {court} dépasse du cadre de son conteneur ({cadre[2]:.0f} × {cadre[3]:.0f} pt dans "
                      f"{parent['cadre'][2]:.0f} × {parent['cadre'][3]:.0f} pt).", cadre, cle=f"{nom}|conteneur")
        mesure = page.images.get(n["chemin"], {}).get("mesure")
        if not mesure or "bords" not in mesure or mesure.get("fondHeterogene", 1) > 0.15:
            continue
        # Du dessin dehors ne compte que s'il prolonge du dessin au bord : sinon
        # c'est un voisin (filet de carte, texte), pas l'icône.
        dehors = [(COTES[i], v) for i, v in enumerate(mesure["dehors"]) if v > 0.10 and mesure["bords"][i] > 0.10]
        if dehors:
            detail = ", ".join(f"{c} {v * 100:.0f} %" for c, v in dehors)
            s.ajouter(page.ecran, variante, page.rang, "icone-deborde",
                      f"Le dessin de l'icône {court} sort de son cadre ({detail}).", cadre, cle=f"{nom}|dehors")
            continue
        bords = [(COTES[i], v) for i, v in enumerate(mesure["bords"]) if v > 0.30]
        if bords:
            detail = ", ".join(f"{c} {v * 100:.0f} %" for c, v in bords)
            s.ajouter(page.ecran, variante, page.rang, "icone-deborde",
                      f"L'icône {court} touche le bord de son cadre, donc rognée ou sans marge ({detail}).",
                      cadre, cle=f"{nom}|bords")


def variantes_sombres(captures, s):
    """Une icône de la DA doit changer de dessin en sombre. On compare, case par
    case, les couleurs du dessin (fond exclu) entre la capture claire et la
    capture sombre du même écran."""
    bilan = {"comparees": 0, "identiques": 0}
    clair, sombre = captures.get("clair-defaut", {}), captures.get("sombre-defaut", {})
    for ecran, pages in clair.items():
        vues = set()
        for page in pages:
            jumelle = next((p for p in sombre.get(ecran, []) if p.rang == page.rang), None)
            if not jumelle:
                continue
            for n in page.noeuds:
                if n["type"] != "image" or not est_icone_da(n) or not page.lisible(n):
                    continue
                autre = next((m for m in jumelle.noeuds if m["identifiant"] == n["identifiant"]
                              and abs(m["cadre"][0] - n["cadre"][0]) < 3 and abs(m["cadre"][1] - n["cadre"][1]) < 3), None)
                if not autre or n["identifiant"] in vues:
                    continue
                a = page.images.get(n["chemin"], {}).get("mesure", {}).get("grille")
                b = jumelle.images.get(autre["chemin"], {}).get("mesure", {}).get("grille")
                if not a or not b:
                    continue
                ecarts = [sum(abs(x - y) for x, y in zip(ca, cb)) / 3 for ca, cb in zip(a, b) if ca and cb]
                if len(ecarts) < 6:
                    continue
                vues.add(n["identifiant"])
                bilan["comparees"] += 1
                moyenne = sum(ecarts) / len(ecarts)
                if moyenne < 6:
                    bilan["identiques"] += 1
                    nom = n["identifiant"].split(":", 1)[1]
                    court = nom.split("__")[1] + " · " + nom.split("__")[2] if nom.count("__") >= 2 else nom
                    s.ajouter(ecran, "sombre-defaut", page.rang, "variante-sombre",
                              f"L'icône {court} est la même en sombre qu'en clair (écart moyen {moyenne:.1f} sur 255) : "
                              "la variante sombre ne s'affiche pas.", autre["cadre"], cle=nom)
    return bilan


def image_voisine(page, t, images):
    """Image qui tient lieu d'icône au libellé `t` : dans son cadre s'il s'agit
    d'un conteneur, sinon à sa gauche sur la même ligne, sinon juste au-dessus."""
    tc = t["cadre"]
    dedans = [im for im in images if contient(tc, im["cadre"], 1.0)]
    if dedans:
        da = [im for im in dedans if est_icone_da(im)]
        return min(da or dedans, key=lambda im: im["cadre"][0])
    candidats = []
    for im in images:
        ic = im["cadre"]
        recouvrement_v = min(ic[1] + ic[3], tc[1] + tc[3]) - max(ic[1], tc[1])
        a_gauche = tc[0] - (ic[0] + ic[2])
        if recouvrement_v >= 0.4 * min(ic[3], tc[3]) and 0 <= a_gauche <= 90:
            candidats.append((a_gauche, im))
    if candidats:
        return min(candidats, key=lambda c: c[0])[1]
    for im in images:
        ic = im["cadre"]
        au_dessus = tc[1] - (ic[1] + ic[3])
        aligne = abs(ic[0] - tc[0]) < 24 or (ic[0] < tc[0] + tc[2] and ic[0] + ic[2] > tc[0])
        if aligne and -2 <= au_dessus <= 40:
            candidats.append((au_dessus, im))
    return min(candidats, key=lambda c: c[0])[1] if candidats else None


def icones_du_csv(captures, chemin_csv, s):
    """Pour chaque ligne du CSV : retrouver le libellé à l'écran, puis l'image
    qui lui tient lieu d'icône. L'icône attendue → conforme ; un symbole SF →
    alerte ; une autre icône de la DA → à vérifier."""
    resultats = []
    if not chemin_csv or not chemin_csv.exists():
        return resultats
    par_ecran_csv = {}
    for nom, _, _, ecran_csv in ECRANS:
        if ecran_csv:
            par_ecran_csv.setdefault(norme(ecran_csv), []).append(nom)
    with chemin_csv.open(encoding="utf-8") as flux:
        lignes = list(csv.DictReader(flux))
    pages = captures.get("clair-defaut", {})
    for ligne in lignes:
        identifiant = ligne.get("identifiant", "")
        endroit = ligne.get("endroit", "")
        cherche = LIBELLES_DANS_L_APP.get(identifiant, endroit)
        attendu = (ligne.get("fichier") or "").removesuffix(".svg")
        ecrans = par_ecran_csv.get(norme(ligne.get("écran", "")), [])
        resultat = {"identifiant": identifiant, "ecranCsv": ligne.get("écran", ""), "endroit": endroit,
                    "attendu": attendu, "etat": "non vérifiable", "detail": "écran absent des captures", "ecran": ""}
        if not attendu or not attendu.count("__"):
            resultat["detail"] = "ligne du CSV sans fichier d'icône"
            resultats.append(resultat)
            continue
        trouvees = []   # (écran, page, image ou None)
        for ecran in ecrans:
            for page in pages.get(ecran, []):
                images = [n for n in page.noeuds if n["type"] == "image" and aire(n["cadre"]) > 0
                          and n["cadre"][2] <= 120 and n["cadre"][3] <= 120 and "barre-onglets" not in n["ancetres"]]
                for t in page.noeuds:
                    if not t["libelle"] or t["type"] not in ("texte", "bouton", "autre", "cellule"):
                        continue
                    libelle = norme(t["libelle"])
                    # Un bouton peut réunir titre et sous-titre : « Lumière, Durée, exposition… ».
                    if libelle != norme(cherche) and not (t["type"] != "texte" and libelle.startswith(norme(cherche) + ",")):
                        continue
                    if not page.visible(t["cadre"], entier=False):
                        continue
                    trouvees.append((ecran, page, image_voisine(page, t, images)))
        if trouvees:
            resultat["ecran"] = trouvees[0][0]
            da = [(e, p, im) for e, p, im in trouvees if im is not None and est_icone_da(im)]
            sf = [(e, p, im) for e, p, im in trouvees if im is not None and not est_icone_da(im) and SYMBOLE.match(im["identifiant"])]
            autres = [(e, p, im) for e, p, im in trouvees if im is not None and not est_icone_da(im) and not SYMBOLE.match(im["identifiant"])]
            conformes = [x for x in da if x[2]["identifiant"].split(":", 1)[1] == attendu]
            if conformes:
                resultat.update(etat="conforme", detail=attendu, ecran=conformes[0][0])
            elif da:
                ecran, page, image = da[0]
                nom = image["identifiant"].split(":", 1)[1]
                resultat.update(etat="icône différente", detail=f"affichée : {nom}", ecran=ecran)
                s.ajouter(ecran, "clair-defaut", page.rang, "icone-differente",
                          f"« {endroit} » ({identifiant}) : l'icône affichée n'est pas celle du CSV. "
                          f"Affichée : {nom}. Attendue : {attendu}.", image["cadre"], niveau="a-verifier", cle=identifiant)
            elif sf:
                # SwiftUI donne à `Image(systemName:)` le nom du symbole pour identifiant.
                ecran, page, image = sf[0]
                nom = image["identifiant"]
                resultat.update(etat="symbole SF restant", detail=f"symbole affiché : {nom}", ecran=ecran)
                s.ajouter(ecran, "clair-defaut", page.rang, "symbole-sf",
                          f"« {endroit} » ({identifiant}) : symbole SF « {nom} » à la place de l'icône {attendu}.",
                          image["cadre"], cle=identifiant)
            elif autres:
                ecran, page, image = autres[0]
                nom = image["libelle"] or "image sans nom"
                resultat.update(etat="autre image", detail=f"image affichée : {nom}", ecran=ecran)
                s.ajouter(ecran, "clair-defaut", page.rang, "icone-differente",
                          f"« {endroit} » ({identifiant}) : une image qui n'est ni une icône de la DA ni un symbole SF "
                          f"(« {nom} ») occupe l'emplacement de l'icône {attendu}.",
                          image["cadre"], niveau="a-verifier", cle=identifiant)
            else:
                resultat.update(etat="sans icône repérée", detail="libellé trouvé, aucune image voisine dans l'arbre d'accessibilité")
        elif ecrans and any(pages.get(e) for e in ecrans):
            resultat["detail"] = "libellé introuvable à l'écran (texte différent, ou fondu dans un élément combiné)"
        resultats.append(resultat)
    return resultats


# -------------------------------------------------------------------- rapport

def reduire(source, cible, hauteur=1300):
    cible.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", "72", "-Z", str(hauteur), str(source), "--out", str(cible)],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)


def e(texte):
    return html.escape(str(texte))


STYLE = """
:root{--fond:#f4f3ef;--carte:#fff;--texte:#1d2320;--doux:#5d655f;--filet:#dcd9d0;--alerte:#b4433e;--verif:#9a6a00;--ok:#3d7749;--vert:#23432f}
@media (prefers-color-scheme: dark){:root{--fond:#151917;--carte:#1f2522;--texte:#eef1ee;--doux:#a4ada6;--filet:#333b36;--alerte:#ef8a84;--verif:#e2b455;--ok:#8ccf9c;--vert:#a9d8b6}}
*{box-sizing:border-box}body{margin:0;background:var(--fond);color:var(--texte);font:15px/1.5 -apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif}
header,main{max-width:1500px;margin:0 auto;padding:24px 16px}h1{font-size:28px;margin:0 0 6px}h2{font-size:21px;margin:0 0 8px}h3{font-size:15px;margin:18px 0 8px;color:var(--doux);text-transform:uppercase;letter-spacing:.05em}
p{margin:6px 0}.doux{color:var(--doux)}code{font:13px ui-monospace,Menlo,monospace;background:rgba(127,127,127,.14);padding:1px 5px;border-radius:5px}
.cartes{display:grid;grid-template-columns:repeat(auto-fit,minmax(170px,1fr));gap:12px;margin:16px 0}.chiffre{background:var(--carte);border:1px solid var(--filet);border-radius:14px;padding:14px}
.chiffre b{display:block;font-size:26px}.alerte{color:var(--alerte)}.verif{color:var(--verif)}.ok{color:var(--ok)}
section.ecran{background:var(--carte);border:1px solid var(--filet);border-radius:18px;padding:18px;margin:18px 0}
ul.sig{margin:6px 0 0;padding-left:20px}ul.sig li{margin:3px 0}.puce{display:inline-block;font-size:11px;font-weight:700;border:1px solid currentColor;border-radius:99px;padding:0 7px;margin-right:6px;white-space:nowrap}
.rang{display:grid;grid-template-columns:minmax(150px,230px) 1fr 1fr;gap:14px;align-items:start;margin-top:8px}
.col{min-width:0}.col>span{display:block;font-size:12px;font-weight:700;color:var(--doux);margin-bottom:6px}
.bande{display:flex;gap:8px;overflow-x:auto;padding-bottom:6px}.vue{position:relative;flex:0 0 auto;width:210px;border:1px solid var(--filet);border-radius:14px;overflow:hidden;background:#000}
.vue img{display:block;width:100%;height:auto}.kit img{width:100%;height:auto;border-radius:14px;border:1px solid var(--filet);display:block}
.boite{position:absolute;border:2px solid #e0362c;background:rgba(224,54,44,.16);border-radius:3px;pointer-events:none}.boite.v{border-color:#d99a00;background:rgba(217,154,0,.16)}
.vide{font-size:13px;color:var(--doux);border:1px dashed var(--filet);border-radius:12px;padding:14px}
table{border-collapse:collapse;width:100%;font-size:13px}th,td{text-align:left;padding:6px 8px;border-bottom:1px solid var(--filet);vertical-align:top}th{color:var(--doux);font-size:12px}
.defile{overflow-x:auto}details{background:var(--carte);border:1px solid var(--filet);border-radius:14px;padding:12px 16px;margin:14px 0}summary{cursor:pointer;font-weight:700}
nav a{display:inline-block;margin:2px 8px 2px 0;color:var(--vert)}
@media (max-width:900px){.rang{grid-template-columns:1fr}.vue{width:170px}}
"""

GENRES = {
    "texte-coupe": "Texte coupé",
    "textes-superposes": "Textes superposés",
    "sous-onglets": "Sous la barre d'onglets",
    "image-vide": "Image vide",
    "symbole-sf": "Symbole SF restant",
    "icone-deborde": "Icône qui déborde",
    "variante-sombre": "Variante sombre absente",
    "icone-differente": "Icône différente du CSV",
    "nom-de-plante": "Nom de plante illisible",
}


def construire(travail, rapport, chemin_csv, exceptions):
    captures = charger(travail)
    s = Signalements(exceptions)
    kit = json.loads((travail / "kit/ecrans.json").read_text()) if (travail / "kit/ecrans.json").exists() else {"ecrans": [], "version": ""}
    manifeste = json.loads((travail / "manifeste.json").read_text()) if (travail / "manifeste.json").exists() else {}
    reseau = json.loads((travail / "reseau.json").read_text()) if (travail / "reseau.json").exists() else {}
    symboles = json.loads((travail / "symboles-sf.json").read_text()) if (travail / "symboles-sf.json").exists() else None

    for variante, _, _ in VARIANTES:
        for ecran, pages in captures[variante].items():
            if ecran == "jardin-plan-toucher":
                # Fiche courte ouverte sur le plan : l'arbre garde les éléments
                # qu'elle recouvre. Seule la troncature y est cherchée, et
                # seulement dans la fiche (`plan.sheet`) ; sa description,
                # coupée sur deux lignes, l'est exprès (`plan.sheet.description`).
                for page in pages:
                    textes_coupes_dans_la_fiche(page, variante, s)
                continue
            for page in pages:
                derniere = page is pages[-1]
                textes_coupes(page, variante, s)
                textes_superposes(page, variante, s)
                sous_les_onglets(page, variante, derniere, s)
                images_vides(page, variante, s)
                icones_debordantes(page, variante, s)
    noms_du_plan(captures, manifeste, s)
    sombre = variantes_sombres(captures, s)
    lignes_csv = icones_du_csv(captures, chemin_csv, s)

    # Rapprochement avec le kit, par les titres lus dans le kit.
    def ecran_du_kit(motifs):
        for entree in kit["ecrans"]:
            if any(re.search(m, norme(entree["titre"])) for m in motifs):
                return entree
        return None

    images = rapport / "images"
    if images.exists():
        shutil.rmtree(images)
    images.mkdir(parents=True)

    disponibles = set(manifeste.get("ecrans", []))
    captures_faites = {e for v in captures.values() for e in v}
    ordre = [x for x in ECRANS if x[0] in captures_faites or x[0] in disponibles or x[0] == "celebration"]
    connus = {x[0] for x in ECRANS}
    ordre += [(n, n, [], None) for n in sorted((captures_faites | disponibles) - connus)]

    icones_vues = set()
    for pages in captures.get("clair-defaut", {}).values():
        for page in pages:
            icones_vues |= {n["identifiant"] for n in page.noeuds if est_icone_da(n)}

    resume_ecrans = {}
    corps = []
    sommaire = []
    absents = []
    for nom, titre, motifs, _ in ordre:
        entree_kit = ecran_du_kit(motifs) if motifs else None
        sig = [x for x in s.liste if x["ecran"] == nom]
        alertes = [x for x in sig if x["niveau"] == "alerte"]
        verifs = [x for x in sig if x["niveau"] == "a-verifier"]
        acceptes = [x for x in sig if x["niveau"] == "accepte"]
        present = nom in captures_faites
        if not present:
            absents.append(nom)
        resume_ecrans[nom] = {
            "titre": titre, "present": present, "kit": entree_kit["id"] if entree_kit else None,
            "captures": {v: len(captures[v].get(nom, [])) for v, _, _ in VARIANTES},
            "alertes": alertes, "aVerifier": verifs, "acceptes": acceptes,
        }
        etat = ('<span class="alerte">%d alerte%s</span>' % (len(alertes), "s" if len(alertes) > 1 else "")) if alertes else \
            ('<span class="ok">aucune alerte</span>' if present else '<span class="doux">écran absent</span>')
        sommaire.append(f'<a href="#{e(nom)}">{e(titre)} · {etat}</a>')

        bloc = [f'<section class="ecran" id="{e(nom)}"><h2>{e(titre)}</h2>',
                f'<p class="doux"><code>-mockScreen {e(nom)}</code> · kit : {e(entree_kit["titre"]) + " (" + e(entree_kit["id"]) + ")" if entree_kit else "aucun écran correspondant"}</p>']
        if not present:
            raison = "pas encore intégré à cette version de l'app" if nom not in disponibles else "non capturé"
            bloc.append(f'<p class="vide">Écran absent : {raison}. Aucun contrôle, aucun échec.</p>')
        if sig:
            bloc.append('<ul class="sig">')
            for x in alertes + verifs + acceptes:
                classe, mot = {"alerte": ("alerte", "ALERTE"), "a-verifier": ("verif", "À VÉRIFIER"), "accepte": ("doux", "ACCEPTÉ")}[x["niveau"]]
                suite = f' <span class="doux">Accepté : {e(x["raison"])}</span>' if x["raison"] else ""
                bloc.append(f'<li class="{classe}"><span class="puce">{mot}</span><b>{e(GENRES.get(x["genre"], x["genre"]))}</b> '
                            f'<span class="doux">[{e(x["variante"])}, capture {x["page"] + 1}]</span> {e(x["message"])}{suite}</li>')
            bloc.append("</ul>")
        elif present:
            bloc.append('<p class="ok">Aucun signalement sur cet écran.</p>')

        for theme in ("clair", "sombre"):
            bloc.append(f"<h3>{theme}</h3><div class=\"rang\">")
            bloc.append('<div class="col kit"><span>Kit</span>')
            if entree_kit and theme in entree_kit.get("images", {}):
                source = travail / "kit" / entree_kit["images"][theme]
                cible = images / "kit" / theme / f"{entree_kit['id']}.png"
                cible.parent.mkdir(parents=True, exist_ok=True)
                if source.exists() and not cible.exists():
                    shutil.copyfile(source, cible)
                bloc.append(f'<img loading="lazy" src="images/kit/{theme}/{e(entree_kit["id"])}.png" alt="Kit, {e(titre)}, {theme}">')
            else:
                bloc.append('<div class="vide">Pas d\'écran équivalent dans le kit.</div>')
            bloc.append("</div>")
            for variante, th, taille in VARIANTES:
                if th != theme:
                    continue
                bloc.append(f'<div class="col"><span>App · texte {e(taille)}</span><div class="bande">')
                pages = captures[variante].get(nom, [])
                if not pages:
                    bloc.append('<div class="vide">Aucune capture.</div>')
                for page in pages:
                    relatif = f"images/{variante}/{nom}__p{page.rang:02d}.jpg"
                    reduire(page.png, rapport / relatif)
                    bloc.append(f'<div class="vue"><img loading="lazy" src="{e(relatif)}" alt="{e(titre)}, {e(variante)}, capture {page.rang + 1}">')
                    for x in sig:
                        if x["variante"] == variante and x["page"] == page.rang and x["cadre"] and x["niveau"] != "accepte":
                            c = x["cadre"]
                            L, H = page.fenetre[2], page.fenetre[3]
                            classe = "boite" + (" v" if x["niveau"] == "a-verifier" else "")
                            bloc.append(f'<div class="{classe}" title="{e(x["message"])}" style="left:{c[0] / L * 100:.2f}%;top:{c[1] / H * 100:.2f}%;'
                                        f'width:{c[2] / L * 100:.2f}%;height:{c[3] / H * 100:.2f}%"></div>')
                    bloc.append("</div>")
                bloc.append("</div></div>")
            bloc.append("</div>")
        bloc.append("</section>")
        corps.append("\n".join(bloc))

    non_rapproches = [x for x in kit["ecrans"] if x["id"] not in {r["kit"] for r in resume_ecrans.values() if r["kit"]}]
    toutes_alertes = [x for x in s.liste if x["niveau"] == "alerte"]
    tous_verifs = [x for x in s.liste if x["niveau"] == "a-verifier"]
    par_genre = {}
    for x in toutes_alertes:
        par_genre[x["genre"]] = par_genre.get(x["genre"], 0) + 1

    resume = {
        "date": datetime.now().isoformat(timespec="seconds"),
        "kit": {"version": kit.get("version", ""), "ecrans": len(kit["ecrans"]),
                "sansEquivalentCapture": [x["titre"] for x in non_rapproches]},
        "csv": str(chemin_csv) if chemin_csv else None,
        "totaux": {"alertes": len(toutes_alertes), "aVerifier": len(tous_verifs),
                   "acceptes": len([x for x in s.liste if x["niveau"] == "accepte"]),
                   "parGenre": par_genre,
                   "captures": sum(len(p) for v in captures.values() for p in v.values())},
        "ecransAbsents": absents,
        "iconesDA": {"reperees": len(icones_vues), "sombre": sombre},
        "csvIcones": {"lignes": len(lignes_csv),
                      "parEtat": {etat: sum(1 for l in lignes_csv if l["etat"] == etat) for etat in sorted({l["etat"] for l in lignes_csv})}},
        "reseau": reseau,
        "symbolesSF": {k: symboles[k] for k in ("emplacements", "symbolesDistincts", "affiches")} if symboles else None,
        "ecrans": resume_ecrans,
    }
    (rapport / "resume.json").write_text(json.dumps(resume, ensure_ascii=False, indent=1))

    # ------------------------------------------------------------ page HTML
    tete = [f"<!doctype html><html lang=\"fr\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">"
            f"<title>Vérification de l'affichage</title><style>{STYLE}</style></head><body><header>",
            "<h1>Vérification de l'affichage</h1>",
            f"<p class=\"doux\">Rapport du {e(datetime.now().strftime('%d/%m/%Y à %H:%M'))} · kit {e(kit.get('version') or 'non lu')} · "
            f"jardin factice <code>-mockGarden</code> · CSV des icônes : <code>{e(chemin_csv) if chemin_csv else 'aucun'}</code></p>",
            '<div class="cartes">',
            f'<div class="chiffre"><b class="{"alerte" if toutes_alertes else "ok"}">{len(toutes_alertes)}</b>alertes</div>',
            f'<div class="chiffre"><b class="verif">{len(tous_verifs)}</b>points à vérifier</div>',
            f'<div class="chiffre"><b>{len(captures_faites)}</b>écrans capturés</div>',
            f'<div class="chiffre"><b>{resume["totaux"]["captures"]}</b>captures</div>',
            f'<div class="chiffre"><b>{len(icones_vues)}</b>icônes de la DA repérées</div>',
            f'<div class="chiffre"><b>{reseau.get("sorties", "?")}</b>connexions sortantes observées</div>',
            "</div>"]
    if par_genre:
        tete.append("<p>" + " · ".join(f"<b>{e(GENRES.get(g, g))}</b> : {n}" for g, n in sorted(par_genre.items(), key=lambda kv: -kv[1])) + "</p>")
    if absents:
        tete.append(f"<p class=\"doux\">Écrans absents de cette version, donc non contrôlés : {e(', '.join(absents))}.</p>")
    tete.append("<nav>" + "".join(sommaire) + "</nav></header><main>")

    methode = """
<details><summary>Méthode et limites</summary>
<p>Chaque écran est ouvert par <code>-mockGarden -mockScreen</code>, photographié page par page en défilant, et son arbre d'accessibilité (type, libellé, cadre de chaque élément) est consigné par un test XCUITest. L'analyse croise cet arbre avec ce que l'image montre réellement.</p>
<table><tr><th>Signalement</th><th>Méthode</th><th>Faux positifs possibles</th><th>Ce qui peut échapper</th></tr>
<tr><td>Texte coupé</td><td>Le texte est LU dans la capture (reconnaissance de caractères de Vision). Une ligne finissant par « … » alors que le libellé d'accessibilité n'en contient pas est une troncature.</td><td>Troncature voulue (résumé suivi de « Lire plus ») : à consigner dans <code>exceptions.json</code>.</td><td>Un texte coupé SANS points de suspension (rogné net par son cadre) ; une ligne que la lecture ne reconnaît pas (très petit corps, faible contraste).</td></tr>
<tr><td>Textes superposés</td><td>Deux éléments « texte » visibles dont les cadres se recouvrent d'au moins 30 % du plus petit.</td><td>Un texte posé volontairement sur un autre (pastille sur un titre).</td><td>Un texte recouvert par une image ou un bouton ; les textes fondus dans un élément combiné, qui n'ont plus de cadre propre.</td></tr>
<tr><td>Sous la barre d'onglets</td><td>Sur la DERNIÈRE capture d'un écran (bas du défilement), tout texte, bouton ou image qui croise le cadre de la barre d'onglets ; et, sur toute capture, un élément hors zone défilante qui la croise.</td><td>Un fond décoratif exposé comme image ; un bas de défilement non atteint (plus de 14 captures).</td><td>Un élément sans présence dans l'arbre d'accessibilité.</td></tr>
<tr><td>Image vide</td><td>Écart-type de la luminance dans le cadre de l'image inférieur à 1,5 : un aplat uni.</td><td>Une image volontairement unie.</td><td>Une image de substitution non unie (dégradé, pictogramme générique).</td></tr>
<tr><td>Symbole SF restant</td><td>Pour chaque ligne du CSV : le libellé est cherché à l'écran, puis l'image la plus proche (à gauche sur la même ligne, ou au-dessus dans une tuile). Les icônes de la DA portent, sous <code>-mockGarden</code>, l'identifiant <code>arbore-icon:&lt;nom&gt;</code> ; toute autre image à cet endroit est un symbole SF.</td><td>Une image voisine sans rapport (chevron, photo) prise pour l'icône du libellé.</td><td>Un libellé reformulé dans l'app, ou fondu dans un élément combiné : la ligne sort « non vérifiable », jamais « conforme ».</td></tr>
<tr><td>Icône qui déborde</td><td>Trois contrôles sur chaque icône de la DA : son cadre dépasse celui de son conteneur ; son cadre croise un texte voisin ; son dessin touche le bord du cadre sur plus de 30 % d'un côté (rognée ou sans marge) ou se prolonge juste au-delà (plus de 10 %). Le fond est estimé sur un anneau autour du cadre.</td><td>Un dessin conçu bord à bord. Fond bigarré (photo) : la mesure est alors écartée.</td><td>Une pastille plus petite que le cadre de l'icône : l'arbre d'accessibilité ne décrit pas la pastille, seul le contrôle par pixels peut la voir, et seulement si le fond change au bord.</td></tr>
<tr><td>Variante sombre absente</td><td>Les couleurs du dessin (fond exclu), sur une grille 12 × 12, sont comparées entre la capture claire et la capture sombre du même écran. Écart moyen sous 6 sur 255 : même image.</td><td>Une icône dont la variante sombre ne diffère presque pas.</td><td>Une icône sur fond bigarré, ou trop petite pour remplir six cases de la grille.</td></tr>
</table>
<p>Seules les <b>alertes</b> font échouer le script. Les points « à vérifier » sont des indices trop fragiles pour bloquer ; les « acceptés » sont des alertes levées par <code>scripts/verify-display/exceptions.json</code>, avec leur raison.</p>
</details>"""
    blocs = [methode]

    if reseau:
        lignes_reseau = "".join(
            f"<tr><td>{e(r.get('verdict'))}</td><td>{e(r.get('methode'))}</td><td>{e(r.get('hote'))}{e(r.get('chemin'))}</td><td>{e(r.get('statut'))}</td><td>{e(r.get('nombre'))}</td></tr>"
            for r in reseau.get("requetes", []))
        blocs.append(f"""<details><summary>Réseau : {e(reseau.get('interceptees', 0))} requêtes interceptées, {e(reseau.get('sorties', '?'))} connexion sortante observée</summary>
<p>{e(reseau.get('methode', ''))}</p>
<div class="defile"><table><tr><th>Verdict</th><th>Méthode</th><th>Requête</th><th>Statut</th><th>Nombre</th></tr>{lignes_reseau}</table></div></details>""")

    if lignes_csv:
        rangs = "".join(
            f"<tr><td>{e(l['identifiant'])}</td><td>{e(l['ecranCsv'])}</td><td>{e(l['endroit'])}</td>"
            f"<td class=\"{'ok' if l['etat'] == 'conforme' else 'alerte' if l['etat'] == 'symbole SF restant' else 'doux'}\">{e(l['etat'])}</td><td>{e(l['detail'])}</td></tr>"
            for l in lignes_csv)
        comptes = " · ".join(f"{e(k)} : {v}" for k, v in resume["csvIcones"]["parEtat"].items())
        blocs.append(f"""<details><summary>Emplacements du CSV des icônes : {len(lignes_csv)} lignes ({comptes})</summary>
<div class="defile"><table><tr><th>Identifiant</th><th>Écran</th><th>Endroit</th><th>État</th><th>Détail</th></tr>{rangs}</table></div></details>""")

    if non_rapproches:
        blocs.append("<details><summary>Écrans du kit sans capture équivalente</summary><p>"
                     + e(", ".join(x["titre"] for x in non_rapproches))
                     + ".</p><p class=\"doux\">Les écrans de réalité augmentée ne sont pas atteignables sans caméra.</p></details>")

    if symboles:
        par_symbole = {}
        for l in symboles["lignes"]:
            par_symbole.setdefault(l["symbole"], []).append(l)
        rangs = "".join(
            f"<tr><td>{e(l['ecran'])}</td><td>{e(l['endroit'])}</td><td><code>{e(l['symbole'])}</code></td><td>{e(l['sens'])}</td><td>{e(l['etat'])}</td><td><code>{e(l['source'])}</code></td></tr>"
            for l in symboles["lignes"])
        blocs.append(f"""<details><summary>Symboles SF restants hors RA : {symboles['emplacements']} emplacements, {symboles['symbolesDistincts']} symboles distincts</summary>
<p class="doux">Relevé dans les sources, périmètre RA exclu. La même liste est dans <code>symboles-sf-restants.md</code>.</p>
<div class="defile"><table><tr><th>Écran</th><th>Endroit</th><th>Symbole</th><th>Sens</th><th>État</th><th>Source</th></tr>{rangs}</table></div></details>""")

    page_html = "\n".join(tete) + "\n".join(corps) + "\n".join(blocs) + "</main></body></html>"
    (rapport / "index.html").write_text(page_html)

    print(f"rapport : {rapport / 'index.html'}")
    print(f"alertes : {len(toutes_alertes)} · à vérifier : {len(tous_verifs)} · écrans capturés : {len(captures_faites)} · absents : {', '.join(absents) or 'aucun'}")
    for genre, nombre in sorted(par_genre.items(), key=lambda kv: -kv[1]):
        print(f"  {GENRES.get(genre, genre)} : {nombre}")
    return 1 if toutes_alertes else 0


def main():
    if len(sys.argv) < 4:
        print(__doc__)
        sys.exit(2)
    travail, rapport = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
    chemin_csv = pathlib.Path(sys.argv[3]) if sys.argv[3] else None
    exceptions = []
    if len(sys.argv) > 4 and pathlib.Path(sys.argv[4]).exists():
        exceptions = json.loads(pathlib.Path(sys.argv[4]).read_text()).get("exceptions", [])
    rapport.mkdir(parents=True, exist_ok=True)
    sys.exit(construire(travail, rapport, chemin_csv, exceptions))


if __name__ == "__main__":
    main()
