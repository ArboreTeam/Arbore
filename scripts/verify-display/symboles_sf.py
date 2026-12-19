#!/usr/bin/env python3
"""Inventaire des symboles SF encore employés par l'app, hors réalité augmentée.

Parcourt les sources Swift de `ArboreUi/ArboreUi`, relève chaque nom de symbole
SF et rend, pour chacun : l'écran, l'endroit, le nom du symbole et son sens.
La liste sert à commander les icônes suivantes de la direction artistique.

Méthode :
  1. toute chaîne littérale de la forme d'un nom de symbole (`leaf.fill`,
     `arrow.right`) est un candidat ; un nom sans point (`leaf`, `plus`) ne l'est
     que si sa ligne ou ses voisines parlent d'image (`systemName`, `icon`...) ;
  2. les candidats sont confrontés au catalogue SF du système (outil `mesures
     --symboles`) : ce qui n'est pas un vrai symbole est écarté ;
  3. l'écran vient du fichier, l'endroit de la déclaration englobante et du
     texte voisin (clé de traduction résolue en français).

Limites : un nom construit à l'exécution (`"\\(base).fill"`) est vu sous sa
forme littérale seulement ; un symbole déclaré mais jamais affiché est listé
quand même ; « repli » signale un symbole gardé en secours derrière une icône
de la DA, qui n'apparaît donc pas à l'écran.

Usage : symboles_sf.py <racine du dépôt> <outil mesures> <sortie.json> [sortie.md]
"""
import json
import pathlib
import re
import subprocess
import sys

# Périmètre RA, exclu de l'inventaire : la vue RA n'est pas dans ce lot.
EXCLUS = (
    "ARGarden/", "ARCamera/", "measure app/", "Preview Content/", "MockGarden/",
    "LuxAnalyzer/", "DatabaseFireBaseStore/",
)
FICHIERS_EXCLUS = (
    "ARMeasurementViewContainer.swift", "ARMeasurementViewModel.swift", "MeasurePotView.swift",
    "MeasurementResultsView.swift", "LiDARScanWizardView.swift", "GardenExposureCaptureOverlay.swift",
    "RoomScanWrapper.swift", "TutorialOverlay.swift",
)

ECRANS = {
    "HomeView.swift": "Accueil",
    "MainView.swift": "Barre d'onglets",
    "CatalogueView.swift": "Catalogue",
    "FilterView.swift": "Catalogue · filtres",
    "PlantCard.swift": "Catalogue · carte de plante",
    "PlantDetailView.swift": "Fiche plante",
    "PlantPhotoGallery.swift": "Fiche plante · galerie",
    "SanteDetailView.swift": "Page santé",
    "PlantHealthScannerView.swift": "Page santé · scan",
    "PlantHealthScanner.swift": "Page santé · scan",
    "SoleilDetailView.swift": "Guide · Lumière",
    "EauDetailView.swift": "Guide · Eau",
    "CreateWateringRoutineView.swift": "Guide · Eau · créer une routine",
    "TerreDetailView.swift": "Guide · Sol et pot",
    "ToxiciteDetailView.swift": "Guide · Sécurité du foyer",
    "CycleDeVieView.swift": "Guide · Cycle de vie",
    "EntretienView.swift": "Guide · Entretien",
    "ProfileView.swift": "Profil",
    "ProfileComponents.swift": "Profil · composants",
    "ManageGardenView.swift": "Mon jardin",
    "MyGardenView.swift": "Mon jardin (ancienne vue)",
    "AllGardensView.swift": "Mes jardins",
    "GardenSpaceProfileView.swift": "Mon jardin · profil de l'espace",
    "QuestionnaireView.swift": "Questionnaire",
    "AISuggestionStepView.swift": "Questionnaire · jardin suggéré",
    "EssentialQuestionsStepView.swift": "Questionnaire · questions essentielles",
    "GardenLocationCaptureView.swift": "Questionnaire · localisation",
    "ScanMethodSelectionView.swift": "Questionnaire · méthode de mesure",
    "IntermediateGardenView.swift": "Questionnaire · transition",
    "ChatBotView.swift": "Assistant",
    "AIDisclosureSheet.swift": "Assistant · information IA",
    "ArboreComponents.swift": "Composants partagés",
    "ArboreDesignSystem.swift": "Composants partagés",
    "WateringRoutine.swift": "Soins · routines",
    "WaterReminderRow.swift": "Soins · rappel",
    "GardenModels.swift": "Mon jardin",
    "GardenProject.swift": "Mon jardin",
    "GuestAccess.swift": "Connexion · invité",
}
DOSSIERS = {
    "LoginAuth/": "Connexion",
    "Views/Profile/": "Profil · réglages",
    "Views/GardenSteps/": "Questionnaire",
    "Views/DetailPageInfo/": "Fiche plante · guide",
    "Notifications/": "Notifications",
    "Models/": "Données",
    "Services/": "Services",
}

SENS = {
    "arrow.right": "aller plus loin, continuer",
    "arrow.left": "retour",
    "arrow.up": "envoyer, monter",
    "arrow.up.right": "ouvrir ailleurs",
    "arrow.clockwise": "recharger, réessayer",
    "arrow.counterclockwise": "annuler, revenir",
    "arrow.triangle.2.circlepath": "synchroniser, recommencer",
    "arrow.up.left.and.arrow.down.right": "agrandir, recadrer la vue",
    "arrow.down.circle": "télécharger",
    "arrow.down.to.line": "télécharger",
    "arrow.up.arrow.down": "trier",
    "chevron.right": "ouvrir la ligne",
    "chevron.left": "retour",
    "chevron.down": "déplier",
    "chevron.up": "replier",
    "xmark": "fermer",
    "xmark.circle.fill": "effacer, fermer",
    "xmark.circle": "refus, échec",
    "checkmark": "validé, sélectionné",
    "checkmark.circle.fill": "fait, sélectionné",
    "checkmark.circle": "fait",
    "checkmark.seal.fill": "vérifié",
    "checkmark.shield": "aucune contrainte de sécurité",
    "checkmark.shield.fill": "sûr",
    "plus": "ajouter",
    "plus.circle.fill": "ajouter",
    "plus.circle": "ajouter",
    "plus.magnifyingglass": "zoom avant",
    "minus.magnifyingglass": "zoom arrière",
    "minus": "retirer",
    "minus.circle": "retirer",
    "magnifyingglass": "rechercher",
    "slider.horizontal.3": "filtres",
    "line.3.horizontal": "liste des jardins, menu",
    "line.3.horizontal.decrease": "filtrer",
    "ellipsis": "autres actions",
    "ellipsis.circle": "autres actions",
    "pencil": "renommer, modifier",
    "trash": "supprimer",
    "trash.fill": "supprimer",
    "square.and.arrow.up": "partager, exporter",
    "square.and.arrow.down": "enregistrer, importer",
    "square.grid.2x2": "catalogue ; style moderne",
    "square.grid.2x2.fill": "catalogue (onglet actif)",
    "house": "accueil",
    "house.fill": "accueil (onglet actif)",
    "leaf": "jardin, plante, vide",
    "leaf.fill": "jardin (onglet actif), plante",
    "leaf.circle": "plante",
    "leaf.circle.fill": "plante",
    "person.crop.circle": "profil",
    "person.crop.circle.fill": "profil (onglet actif)",
    "person": "compte",
    "person.fill": "compte",
    "person.2": "enfants, foyer",
    "person.2.fill": "foyer",
    "person.badge.plus": "créer un compte",
    "pawprint": "animaux",
    "pawprint.fill": "animaux",
    "camera": "photo",
    "camera.fill": "changer la photo, prendre une photo",
    "camera.viewfinder": "partager en 3D, viser",
    "camera.macro": "style fleuri ; gros plan",
    "photo": "image",
    "photo.on.rectangle": "choisir dans la photothèque",
    "photo.on.rectangle.angled": "galerie",
    "sun.max": "soleil, style méditerranéen, sol sec",
    "sun.max.fill": "lumière",
    "sun.min": "peu de lumière",
    "sun.and.horizon": "lever, exposition",
    "sunrise": "matin",
    "sunset": "soir",
    "moon": "sombre, nuit",
    "moon.fill": "thème sombre",
    "cloud": "ombre",
    "cloud.sun": "mi-ombre",
    "cloud.rain": "pluie",
    "wind": "vent ; style zen",
    "drop": "eau, sol qui retient l'eau",
    "drop.fill": "arrosage",
    "drop.circle": "arrosage",
    "drop.triangle": "alerte d'arrosage",
    "humidity": "humidité",
    "thermometer": "température",
    "thermometer.medium": "température",
    "thermometer.snowflake": "gel",
    "snowflake": "froid, gel",
    "flame": "chaleur",
    "sparkles": "sans préférence ; suggestion",
    "sparkle": "suggestion",
    "wand.and.stars": "suggestion automatique",
    "mountain.2": "sol rocailleux",
    "questionmark.circle": "je ne sais pas, aide",
    "questionmark": "inconnu",
    "info.circle": "information",
    "info.circle.fill": "information",
    "exclamationmark.triangle": "erreur, attention",
    "exclamationmark.triangle.fill": "attention",
    "exclamationmark.circle": "attention",
    "exclamationmark.circle.fill": "attention",
    "exclamationmark.shield.fill": "sécurité du foyer",
    "exclamationmark.shield": "sécurité du foyer",
    "calendar": "calendrier, cycle de vie",
    "calendar.badge.plus": "planifier un soin",
    "calendar.badge.clock": "rappel planifié",
    "calendar.badge.checkmark": "soin fait",
    "clock": "heure, durée",
    "clock.fill": "heure",
    "clock.arrow.circlepath": "historique",
    "bell": "notifications",
    "bell.fill": "notifications",
    "bell.badge": "rappel",
    "bell.slash": "notifications coupées",
    "lock": "verrouillé, mot de passe",
    "lock.fill": "verrouillé",
    "lock.shield": "confidentialité",
    "key": "mot de passe",
    "eye": "afficher le mot de passe",
    "eye.slash": "masquer le mot de passe",
    "envelope": "e-mail",
    "envelope.fill": "e-mail",
    "paperplane.fill": "envoyer le message",
    "paperplane": "envoyer",
    "bubble.left": "message",
    "bubble.left.and.bubble.right": "assistant",
    "brain.head.profile": "entretien, conseil",
    "cross.case.fill": "santé",
    "cross.case": "santé",
    "stethoscope": "diagnostic",
    "bandage": "soin",
    "ladybug": "parasites",
    "ant": "parasites",
    "scissors": "taille",
    "ruler": "mesurer",
    "ruler.fill": "mesurer",
    "scope": "viser",
    "viewfinder": "cadrer",
    "location": "localisation",
    "location.fill": "ma position",
    "mappin": "lieu",
    "mappin.and.ellipse": "lieu",
    "map": "plan",
    "globe": "langue, site",
    "safari": "boussole, orientation",
    "cart": "panier",
    "cart.fill": "panier",
    "bag": "achats",
    "shippingbox": "produit",
    "shippingbox.fill": "terreau, produit",
    "creditcard": "paiement",
    "tag": "prix",
    "star": "favori",
    "star.fill": "favori, note",
    "heart": "favori",
    "heart.fill": "favori",
    "bookmark": "enregistrer",
    "doc.text": "document, conditions",
    "doc.text.fill": "document",
    "doc.text.below.ecg.fill": "guide d'entretien",
    "doc.on.doc": "copier",
    "list.bullet": "liste",
    "list.bullet.clipboard": "liste de soins",
    "checklist": "liste de tâches",
    "gear": "réglages",
    "gearshape": "réglages",
    "gearshape.fill": "réglages",
    "paintbrush": "apparence",
    "paintpalette": "apparence",
    "textformat.size": "taille du texte",
    "accessibility": "accessibilité",
    "hand.raised": "confidentialité",
    "hand.raised.fill": "confidentialité",
    "hand.tap": "toucher",
    "rectangle.portrait.and.arrow.right": "se déconnecter",
    "power": "quitter",
    "cube": "modèle 3D",
    "cube.transparent": "placer en réalité augmentée",
    "arkit": "réalité augmentée",
    "square.dashed": "tracer le périmètre",
    "rotate.3d": "tourner le modèle",
    "lightbulb": "astuce",
    "lightbulb.fill": "astuce",
    "bolt": "rapide",
    "bolt.fill": "rapide",
    "wifi.slash": "hors ligne",
    "icloud.slash": "hors ligne",
    "play.fill": "lancer",
    "pause.fill": "pause",
    "stop.fill": "arrêter",
    "mic": "dicter",
    "mic.fill": "dicter",
    "tree": "arbre, jardin",
    "tree.fill": "arbre",
    "carrot": "potager",
    "circle": "non sélectionné",
    "circle.fill": "pastille, sélectionné",
    "largecircle.fill.circle": "sélectionné",
    "square": "case vide",
    "checkmark.square.fill": "case cochée",
    "apple.logo": "se connecter avec Apple",
    "wrench.and.screwdriver": "outils",
    "hammer": "outils",
    "flask": "engrais, analyse",
    "testtube.2": "analyse du sol",
    "figure.walk": "accessibilité",
    "figure.and.child.holdinghands": "enfants",
    "crown": "offre",
    "crown.fill": "offre",
    "gift": "offre",
    "arrow.down": "descendre, télécharger",
    "arrow.left.and.right": "largeur, distance",
    "arrow.up.forward.app": "ouvrir dans une autre app",
    "bag.fill": "achats",
    "bolt.circle": "rapide, énergie",
    "bubble.left.and.text.bubble.right": "assistant, conversation",
    "bubble.left.fill": "message",
    "calendar.circle": "date, calendrier",
    "camera.metering.unknown": "photo illisible",
    "cart.badge.plus": "ajouter au panier",
    "chevron.up.chevron.down": "choisir dans une liste",
    "circle.lefthalf.filled": "thème automatique, mi-ombre",
    "cube.fill": "modèle 3D",
    "drop.halffull": "arrosage modéré",
    "drop.triangle.fill": "alerte d'arrosage",
    "envelope.badge": "e-mail à vérifier",
    "exclamationmark.icloud.fill": "erreur de serveur",
    "eye.fill": "afficher",
    "eye.slash.fill": "masquer",
    "eyedropper": "dosage, couleur",
    "flame.fill": "chaleur",
    "heater.vertical": "chauffage à proximité",
    "ladybug.fill": "parasites",
    "leaf.arrow.circlepath": "cycle de la plante, rempotage",
    "location.north.line": "orientation, nord",
    "minus.circle.fill": "retirer",
    "moon.zzz.fill": "période de repos",
    "mountain.2.fill": "sol rocailleux, altitude",
    "nosign": "interdit, à éviter",
    "questionmark.circle.fill": "je ne sais pas, aide",
    "rectangle.and.text.magnifyingglass": "examiner, diagnostic",
    "rectangle.fill": "surface",
    "shippingbox.and.arrow.backward.fill": "retour de commande",
    "square.stack.3d.up": "couches, composition",
    "storefront.fill": "boutique partenaire",
    "sun.max.trianglebadge.exclamationmark.fill": "excès de soleil",
    "sun.min.fill": "peu de lumière",
    "tornado": "vent fort",
    "tray.fill": "bac, vide",
    "tray.full.fill": "bac plein, contenu",
    "water.waves": "eau, humidité",
    "wave.3.up": "signal, intensité",
    "waveform.circle": "analyse en cours",
    "wifi.exclamationmark": "connexion instable",
}

LITTERAL = re.compile(r'"([a-z0-9]+(?:\.[a-z0-9]+)*)"')
CONTEXTE_IMAGE = re.compile(r"systemName|systemImage|[Ii]con|[Ss]ymbol|Image\(|Label\(|thumbnail")
DECLARATION = re.compile(r"^\s*(?:(?:private|fileprivate|internal|public|static|final|override|@ViewBuilder|@MainActor|nonisolated)\s+)*(struct|class|enum|extension|func|var)\s+([A-Za-z_][A-Za-z0-9_]*)")
CLE = re.compile(r'(?:L10n\.[tf]\(|NSLocalizedString\(|LocalizedStringKey\(|Text\()\s*"([A-Z0-9_]{3,})"')
CAS = re.compile(r"case\s+\.([A-Za-z0-9_]+)")


def traductions(racine):
    chemin = racine / "ArboreUi/ArboreUi/fr.lproj/Localizable.strings"
    table = {}
    if chemin.exists():
        for brut in chemin.read_text(encoding="utf-8", errors="replace").splitlines():
            trouve = re.match(r'\s*"([^"]+)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;', brut)
            if trouve:
                table[trouve.group(1)] = trouve.group(2).replace('\\"', '"').replace("\\n", " ")
    return table


def ecran_de(relatif):
    nom = relatif.rsplit("/", 1)[-1]
    if nom in ECRANS:
        return ECRANS[nom]
    for dossier, ecran in DOSSIERS.items():
        if relatif.startswith(dossier):
            return f"{ecran} · {nom.removesuffix('.swift')}"
    return nom.removesuffix(".swift")


def main():
    if len(sys.argv) < 4:
        print(__doc__)
        sys.exit(2)
    racine = pathlib.Path(sys.argv[1])
    outil = sys.argv[2]
    sources = racine / "ArboreUi/ArboreUi"
    textes = traductions(racine)

    releves = []
    candidats = set()
    for fichier in sorted(sources.rglob("*.swift")):
        relatif = fichier.relative_to(sources).as_posix()
        if relatif.startswith(EXCLUS) or fichier.name in FICHIERS_EXCLUS:
            continue
        if fichier.name.startswith("GardenARPlacementView"):
            continue
        lignes = fichier.read_text(encoding="utf-8", errors="replace").splitlines()
        pile = []
        for rang, ligne in enumerate(lignes):
            declaration = DECLARATION.match(ligne)
            if declaration:
                retrait = len(ligne) - len(ligne.lstrip())
                pile = [d for d in pile if d[0] < retrait] + [(retrait, declaration.group(2))]
            if ligne.lstrip().startswith("//"):
                continue
            for trouve in LITTERAL.finditer(ligne):
                nom = trouve.group(1)
                voisinage = "\n".join(lignes[max(0, rang - 2): rang + 1])
                if "." not in nom and not CONTEXTE_IMAGE.search(voisinage):
                    continue
                if nom.isdigit() or re.fullmatch(r"[0-9.]+", nom):
                    continue
                candidats.add(nom)
                fenetre = "\n".join(lignes[max(0, rang - 3): rang + 8])
                cles = CLE.findall("\n".join(lignes[max(0, rang - 1): rang + 3]))
                cas = CAS.search(ligne)
                releves.append({
                    "fichier": relatif,
                    "ligne": rang + 1,
                    "symbole": nom,
                    "declaration": " › ".join(d[1] for d in pile[-2:]),
                    "cas": cas.group(1) if cas else "",
                    "texte": next((textes[c] for c in cles if c in textes), ""),
                    "repli": bool(re.search(r"daIcon|ArboreIcons\.|ArboreIcon\(", fenetre)) and "daIcon" in fenetre,
                    "direct": bool(re.search(r"systemName|systemImage", ligne)),
                })

    valides = set(
        subprocess.run([outil, "--symboles"], input="\n".join(sorted(candidats)), capture_output=True, text=True, check=True)
        .stdout.split()
    )

    lignes_finales = []
    for r in releves:
        if r["symbole"] not in valides:
            continue
        endroit = r["declaration"] or "(niveau fichier)"
        if r["cas"]:
            endroit += f" · cas « {r['cas']} »"
        if r["texte"]:
            endroit += f" · « {r['texte']} »"
        sens = SENS.get(r["symbole"], "")
        if not sens and r["texte"]:
            sens = r["texte"]
        lignes_finales.append({
            "ecran": ecran_de(r["fichier"]),
            "endroit": endroit,
            "symbole": r["symbole"],
            "sens": sens or "à préciser",
            "etat": "repli derrière une icône DA" if r["repli"] else "affiché",
            "source": f"{r['fichier']}:{r['ligne']}",
        })
    lignes_finales.sort(key=lambda x: (x["ecran"], x["source"].split(":")[0], int(x["source"].split(":")[1])))

    distincts = sorted({l["symbole"] for l in lignes_finales})
    resultat = {
        "emplacements": len(lignes_finales),
        "symbolesDistincts": len(distincts),
        "affiches": sum(1 for l in lignes_finales if l["etat"] == "affiché"),
        "sansSens": sorted({l["symbole"] for l in lignes_finales if l["sens"] == "à préciser"}),
        "perimetreExclu": list(EXCLUS) + list(FICHIERS_EXCLUS) + ["GardenARPlacementView*.swift"],
        "lignes": lignes_finales,
    }
    pathlib.Path(sys.argv[3]).write_text(json.dumps(resultat, ensure_ascii=False, indent=1))

    if len(sys.argv) > 4:
        md = [
            "# Symboles SF restants dans l'app, hors RA",
            "",
            f"{resultat['emplacements']} emplacements, {resultat['symbolesDistincts']} symboles distincts, "
            f"dont {resultat['affiches']} emplacements affichés et "
            f"{resultat['emplacements'] - resultat['affiches']} en repli derrière une icône de la DA.",
            "",
            "Liste produite par `scripts/verify-display/symboles_sf.py` à partir des sources. "
            "Le périmètre RA est exclu : " + ", ".join(f"`{e}`" for e in resultat["perimetreExclu"]) + ".",
            "",
            "## Par symbole",
            "",
            "| Symbole | Sens | Emplacements | Écrans |",
            "|---|---|---|---|",
        ]
        for nom in distincts:
            concernes = [l for l in lignes_finales if l["symbole"] == nom]
            ecrans = sorted({l["ecran"] for l in concernes})
            md.append(f"| `{nom}` | {concernes[0]['sens']} | {len(concernes)} | {', '.join(ecrans)} |")
        md += ["", "## Par écran", "", "| Écran | Endroit | Symbole | Sens | État | Source |", "|---|---|---|---|---|---|"]
        for l in lignes_finales:
            endroit = l["endroit"].replace("|", "/")
            md.append(f"| {l['ecran']} | {endroit} | `{l['symbole']}` | {l['sens']} | {l['etat']} | `{l['source']}` |")
        pathlib.Path(sys.argv[4]).write_text("\n".join(md) + "\n")

    print(f"symboles SF hors RA : {resultat['emplacements']} emplacements, {resultat['symbolesDistincts']} symboles distincts"
          + (f", {len(resultat['sansSens'])} sans sens renseigné" if resultat["sansSens"] else ""))


if __name__ == "__main__":
    main()
