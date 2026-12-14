#!/usr/bin/env python3
"""Propose le tutoiement des textes français du catalogue, sans rien écrire en base.

Comme les autres scripts de catalogue, il n'ouvre aucune base : il lit un export
du catalogue (la réponse de `GET /plants`) et **émet un fichier de corrections**
« avant → après », que `appliquer-corrections-textes.py` applique après
relecture.

## Pourquoi un lexique fermé, et non une règle générale

Passer de « vous » à « tu » n'est pas un remplacement de chaîne. « Arrosez »
devient « Arrose », mais « vous arrosez » devient « tu arroses » ; « Protégez »
devient « Protège », « Tenez » devient « Tiens », « votre plante » devient « ta
plante » et « votre orchidée » devient « ton orchidée ». Une règle générale se
trompe sur chacun de ces cas, et elle se trompe en silence.

Le script ne conjugue donc que ce qu'il connaît : les verbes relevés dans le
catalogue (368 impératifs et 28 formes conjuguées au 2026-12-12), chacun avec sa forme au tutoiement. Un
mot en « -ez » absent du lexique n'est **pas** transformé : la chaîne est
marquée « à relire », avec le motif, et un humain tranche. C'est la différence
entre une proposition et une invention.

## Ce qui est marqué « à relire »

  - un mot en « -ez » inconnu du lexique, ou un « votre » dont le nom n'a pas
    de genre connu ;
  - un verbe à l'indicatif coordonné à un autre (« vous arrosez et laissez ») :
    le second ne suit pas « vous », rien ne dit s'il est impératif ;
  - une question (« Voulez-vous… ? »), une forme « êtes », un « le vôtre » ;
  - tout reste de vouvoiement après transformation.

Les reprises faites à la main vivent dans un fichier à part (`--reprises`),
indexé par plante et par champ : relancer le script ne les perd pas.

  python3 scripts/tutoyer-catalogue.py --catalogue export.json \\
      --reprises data/corrections/tutoiement-fr.reprises.json \\
      --out data/corrections/tutoiement-fr.tsv
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

# Verbes en -er réguliers relevés dans le catalogue : radical + « ez » donne
# radical + « e » à l'impératif, radical + « es » au présent.
_RADICAUX = """
abaiss abandonn abrit absent abus accept acclimat accord accroch adapt ajout ajust altern amend amélior
appliqu apport arrach arros arrêt associ assur attach attrap augment avanc born boutur bross brumis brûl
cass cess chang cherch clôtur combl commenc compar compens compost compt confirm conserv consomm content
continu contrôl corrig coup creus cultiv demand desserr diagnostiqu dimensionn diminu dispos distingu divis
donn douch débarrass décid décompact décor décroch dégag délog démarr démêl dépass déplac dépot désherb
désinfect détach détermin déterr détremp empêch enchaîn enfonc enracin ensach entam enterr envelopp envisag
espac examin exploit expos façonn fertilis fi filtr fix fond forc form froiss frott gagn gard gliss gratt
griff group guett guid habitu hauban hivern hésit identifi imbib immerg inclin incorpor inspect install isol
jug laiss lanc lav lessiv lest li limit lustr mang manipul mastiqu mesur mont mouill multipli méfi not observ
ombrag ombr opt organis paill paliss palp pass patient peign pench pens perc perturb pinc plac plant plong
pollinis port pos pouss pratiqu press profit prolong prépar présent pulvéris raccroch rallong ramass rapproch
rebouch recharg recherch recommenc reconstitu recontrôl recoup recul redress regard regroup remplac rempot
renforc renonc rentr repens replac replant report repouss respect resserr rest retaill retass retir retourn
rinc rogn réalis récolt réenracin réexamin réhabitu réhumidifi réinspect réinstall rénov réorient réserv
résist réutilis réévalu saut secou serr signal sond souffl souhait soupçonn stérilis supprim surfac surveill
sépar taill tamponn tap tass tent test tir touch tourn trait tranch transplant transpos travaill tremp tress
trouv tuteur tutor tât utilis vaporis veill ventil vers vid vis vérifi écart échang éclair égoutt élimin
éloign épong étal étêt évacu évit ôt inquiét pulvéris vaporis
""".split()

# Tout ce qui n'est pas un -er régulier : autres groupes, et -er dont le radical
# change (« protégez » → « protège », « jetez » → « jette », « essuyez » → « essuie »).
_IRREGULIERS = dict(x.split(":") for x in """
tenez:tiens maintenez:maintiens retenez:retiens soutenez:soutiens obtenez:obtiens entretenez:entretiens
abstenez:abstiens venez:viens intervenez:interviens attendez:attends rabattez:rabats réduisez:réduis
sortez:sors ressortez:ressors repartez:repars partez:pars suspendez:suspends éclaircissez:éclaircis
raccourcissez:raccourcis choisissez:choisis mettez:mets remettez:remets admettez:admets prenez:prends
reprenez:reprends détruisez:détruis suivez:suis offrez:offre lisez:lis couvrez:couvre recouvrez:recouvre
découvrez:découvre ouvrez:ouvre cueillez:cueille confondez:confonds tondez:tonds descendez:descends
répondez:réponds rajeunissez:rajeunis nourrissez:nourris enrichissez:enrichis agissez:agis
élargissez:élargis remplissez:remplis rafraîchissez:rafraîchis fournissez:fournis rétablissez:rétablis
établissez:établis introduisez:introduis conduisez:conduis servez:sers parcourez:parcours
voyez:vois revoyez:revois prévoyez:prévois sachez:sache soyez:sois ayez:aie allez:va
essuyez:essuie nettoyez:nettoie employez:emploie essayez:essaie
répétez:répète complétez:complète protégez:protège préférez:préfère considérez:considère
relevez:relève prélevez:prélève soulevez:soulève enlevez:enlève surélevez:surélève achetez:achète
rachetez:rachète semez:sème jetez:jette rappelez:rappelle renouvelez:renouvelle
dépoussiérez:dépoussière repérez:repère possédez:possède cédez:cède aérez:aère réglez:règle
séchez:sèche péchez:pèche amenez:amène ramenez:ramène soupesez:soupèse congelez:congèle
époussetez:époussette transférez:transfère faites:fais dites:dis
""".split())

# Formes conjuguées après « vous » qui ne se déduisent pas de l'impératif.
_INDICATIF = dict(x.split(":") for x in """
voulez:veux pouvez:peux avez:as savez:sais devez:dois recevez:reçois allez:vas êtes:es faites:fais dites:dis
soyez:sois ayez:aies sachez:saches
pourrez:pourras verrez:verras aurez:auras saurez:sauras apprécierez:apprécieras trouverez:trouveras
retrouverez:retrouveras rencontrerez:rencontreras changerez:changeras vivrez:vivras placeriez:placerais
feriez:ferais pourriez:pourrais puissiez:puisses fassiez:fasses
""".split())

IMPERATIF: dict[str, str] = {r + "ez": r + "e" for r in _RADICAUX}
IMPERATIF.update(_IRREGULIERS)

# « faites » et « dites » sont aussi des participes (« des coupes faites en été »).
PARTICIPES_POSSIBLES = {"faites", "dites"}
APRES_UN_PARTICIPE = set("pour de d en à par avec sur dans et ou".split())

# Mots en -ez qui ne sont pas des verbes conjugués.
PAS_DES_VERBES = {"assez", "chez", "nez", "rez"}

MASCULINS = set("""intérieur jardin espace balcon arbuste environnement potager pot dipladénia salon
hortensia objectif entourage arbre décor extérieur sol terreau substrat climat feuillage
emplacement logement bureau massif""".split())
FEMININS = set("""plante décoration terrasse maison créativité coriandre convenance spirée place taille
pièce chambre cuisine véranda fenêtre haie jardinière serre eau""".split())

PREPOSITIONS = set("""chez pour à de avec sans selon devant derrière sur sous vers par entre contre après
avant comme ni""".split())
CLITIQUES = {"en", "y", "le", "la", "les", "lui", "leur"}

_MOT = r"[A-Za-zÀ-ÿœŒ]+"
_VOYELLE = re.compile(r"^[aeiouyàâäéèêëîïôöûüœh]", re.I)
RX_VOUVOIEMENT = re.compile(r"\b(vous|votre|vos|vôtres?)\b|\b[A-Za-zÀ-ÿ]{2,}ez\b|\b(faites|dites|êtes)\b",
                            re.I)


def indicatif(mot: str) -> str | None:
    """Forme après « tu » de la forme après « vous », ou None si inconnue."""
    m = mot.lower()
    if m in _INDICATIF:
        return _INDICATIF[m]
    imp = IMPERATIF.get(m)
    if imp is None:
        return None
    # « arrose » → « tu arroses », « offre » → « tu offres » ; « tiens » ne bouge pas.
    return imp + "s" if imp.endswith("e") else imp


def _casse(modele: str, mot: str) -> str:
    return mot[0].upper() + mot[1:] if modele[:1].isupper() else mot


def _te(suivant: str, apo: str) -> str:
    """« te » devant consonne, « t’ » devant voyelle ou h, collé au mot suivant."""
    return "t" + apo if _VOYELLE.match(suivant) else "te "


def tutoyer(texte: str) -> tuple[str, list[str]]:
    """Rend le texte tutoyé et la liste des motifs qui demandent une relecture.

    Une liste vide ne dit pas « c'est juste », elle dit « aucun des cas connus
    pour être incertains n'est présent ».
    """
    alertes: list[str] = []
    apo = "’" if ("’" in texte or "'" not in texte) else "'"
    s = texte

    # Avant de toucher au texte : les phrases où un indicatif en entraîne un autre.
    for phrase in re.split(r"[.;:!?]", texte):
        if re.search(r"\bvous\b", phrase, re.I):
            verbes = [w for w in re.findall(r"\b" + _MOT + r"\b", phrase)
                      if w.lower() in IMPERATIF and w.lower().endswith("ez")]
            if len(verbes) > 1:
                alertes.append("verbes coordonnés après « vous »")
                break
    if "?" in texte and re.search(r"ez-vous\b", texte, re.I):
        alertes.append("question en « -ez-vous »")
    if re.search(r"\bêtes\b", texte, re.I):
        alertes.append("« êtes » : accord à vérifier")

    # 1. Sujet : « vous [ne] [pronoms] verbe » → « tu … verbe ».
    def sujet(m: re.Match) -> str:
        forme = indicatif(m.group(4))
        if forme is None:
            return m.group(0)
        pronoms = m.group(3)
        # « vous vous absentez » → « tu t’absentes » ; « vous vous en servez » → « tu t’en sers ».
        def reflechi(r: re.Match) -> str:
            suite = pronoms[r.end():].strip() or forme
            return _te(suite, apo)
        pronoms = re.sub(r"\bvous\s+", reflechi, pronoms)
        return _casse(m.group(1), "tu") + m.group(2) + pronoms + forme

    # « ne vous fiez pas » est un ordre, pas un sujet : il est laissé à l'étape 2.
    s = re.sub(r"(?<!\b[Nn]e )\b([Vv])ous(\s+)((?:(?:ne|en|y|le|la|les|lui|leur|vous)\s+|(?:n|l)['’])*)(" + _MOT + r")\b",
               sujet, s)

    # 2. Impératif négatif réfléchi : « ne vous fiez pas » → « ne te fie pas ».
    def negatif(m: re.Match) -> str:
        forme = IMPERATIF.get(m.group(4).lower())
        if forme is None:
            return m.group(0)
        clitique = m.group(3) or ""
        return m.group(1) + m.group(2) + _te(clitique.strip() or forme, apo) + clitique + forme

    s = re.sub(r"\b([Nn]e)(\s+)vous\s+((?:en|y)\s+)?(" + _MOT + r")\b", negatif, s)

    # 3. Impératif réfléchi : « assurez-vous » → « assure-toi ».
    def reflechi_imp(m: re.Match) -> str:
        forme = IMPERATIF.get(m.group(1).lower())
        if forme is None:
            return m.group(0)
        return _casse(m.group(1), forme) + "-toi"

    s = re.sub(r"\b(" + _MOT + r")-vous\b", reflechi_imp, s)

    # 4. Les impératifs restants. « Coupez-en » → « Coupes-en », « Allez-y » → « Vas-y ».
    def imperatif(m: re.Match) -> str:
        mot = m.group(1)
        forme = IMPERATIF.get(mot.lower())
        if forme is None:
            return m.group(0)
        suite = m.group(2) or ""
        if mot.lower() in PARTICIPES_POSSIBLES and not suite:
            # « des feuilles faites pour l’air sec » n'est pas un ordre. Sans
            # verbe ni complément derrière, le mot est un participe : on le laisse.
            apres = re.match(r"-|\s+(" + _MOT + r")", avant_imperatif[m.end():])
            if apres is None or (apres.group(1) or "-").lower() in APRES_UN_PARTICIPE:
                participes.append(m.start())
                return m.group(0)
        if suite and forme[-1] in "ea":
            forme += "s"
        return _casse(mot, forme) + suite

    participes: list[int] = []
    avant_imperatif = s
    s = re.sub(r"\b(" + _MOT + r")\b(-(?:en|y)\b)?", imperatif, s)
    # « n’allez pas » → « ne va pas » : la forme ne commence plus par une voyelle.
    s = re.sub(r"\b([Nn])['’](vas?)\b", r"\1e \2", s)

    # Un texte coupé au milieu d'une phrase ne se corrige pas, il se réécrit.
    if re.search(r"\bvous\s*$", s, re.I):
        alertes.append("texte tronqué sur « vous »")

    # 5. Ce qui reste de « vous » est complément : « te », « t’ » ou « toi ».
    s = re.sub(r"\b([Vv])ous-mêmes?\b", lambda m: _casse(m.group(1), "toi") + "-même", s)

    def complement(m: re.Match) -> str:
        avant, v, suivant = (m.group(1) or ""), m.group(2), (m.group(4) or "")
        prec = re.sub(r"['’]$", "", avant.strip().lower())
        infinitif = bool(re.search(r"(er|ir|re|oir)$", suivant.lower()))
        if not suivant or (prec in PREPOSITIONS and not infinitif and suivant.lower() not in CLITIQUES):
            return avant + _casse(v, "toi") + (m.group(3) or "") + suivant
        if suivant.lower().startswith("h"):
            alertes.append("élision devant h à vérifier")
        return avant + _casse(v, _te(suivant, apo)) + suivant

    s = re.sub(r"(" + _MOT + r"['’]?\s*)?\b([Vv])ous\b(?:(\s+)(" + _MOT + r"))?", complement, s)

    # 6. Possessifs. Le genre vient du nom ; un féminin à voyelle prend « ton ».
    def possessif(m: re.Match) -> str:
        nom = m.group(3).lower()
        if nom in MASCULINS or (nom in FEMININS and _VOYELLE.match(nom) and not nom.startswith("h")):
            return _casse(m.group(1), "ton") + m.group(2) + m.group(3)
        if nom in FEMININS:
            return _casse(m.group(1), "ta") + m.group(2) + m.group(3)
        alertes.append(f"genre inconnu : « votre {m.group(3)} »")
        return m.group(0)

    s = re.sub(r"\b([Vv])otre(\s+)(" + _MOT + r")", possessif, s)
    s = re.sub(r"\b([Vv])os\b", lambda m: _casse(m.group(1), "tes"), s)
    s = re.sub(r"\ble vôtre\b", "le tien", s)
    s = re.sub(r"\bla vôtre\b", "la tienne", s)

    # 7. Ce qui a résisté se dit, il ne se devine pas.
    for m in RX_VOUVOIEMENT.finditer(s):
        mot = m.group(0).lower()
        if mot in PAS_DES_VERBES or (mot in PARTICIPES_POSSIBLES and participes):
            continue
        alertes.append(f"reste « {m.group(0)} »")
    return s, sorted(set(alertes))


def chaines_francaises(plante: dict):
    """Rend (chemin Mongo, valeur) pour chaque texte français de la fiche.

    `description` à la racine en fait partie : c'est le texte servi quand une
    traduction manque, et il est français sur tout le catalogue.
    """
    def parcourir(o, chemin):
        if isinstance(o, str):
            yield chemin, o
        elif isinstance(o, list):
            for i, x in enumerate(o):
                yield from parcourir(x, f"{chemin}.{i}")
        elif isinstance(o, dict):
            for k, v in o.items():
                yield from parcourir(v, f"{chemin}.{k}")

    if isinstance(plante.get("description"), str):
        yield "description", plante["description"]
    fr = (plante.get("translations") or {}).get("fr")
    if isinstance(fr, dict):
        yield from parcourir(fr, "translations.fr")


def empreinte(texte: str) -> str:
    return hashlib.sha256(texte.encode("utf-8")).hexdigest()[:16]


def preparer(catalogue: list[dict], reprises: dict[str, dict], exclure: re.Pattern | None):
    """Rend (lignes de correction, compte rendu chiffré)."""
    lignes, stats = [], {"examinees": 0, "vouvoyees": 0, "auto": 0, "relu": 0, "a_relire": 0,
                         "exclues": 0, "plantes": set(), "reprises_perimees": []}
    vues = set()
    for p in catalogue:
        for chemin, avant in chaines_francaises(p):
            stats["examinees"] += 1
            if not RX_VOUVOIEMENT.search(avant):
                continue
            apres, alertes = tutoyer(avant)
            if apres == avant and not alertes:
                continue  # « assez », « chez » : rien à faire
            stats["vouvoyees"] += 1
            if exclure is not None and exclure.search(avant):
                stats["exclues"] += 1
                continue
            cle = f"{p['id']}|{chemin}"
            vues.add(cle)
            statut, motif = ("à relire", " ; ".join(alertes)) if alertes else ("auto", "")
            reprise = reprises.get(cle)
            if reprise is not None:
                if reprise.get("avant") != empreinte(avant):
                    stats["reprises_perimees"].append(cle)
                else:
                    apres, statut, motif = reprise["apres"], "relu", reprise.get("note", "")
            stats[{"auto": "auto", "relu": "relu", "à relire": "a_relire"}[statut]] += 1
            stats["plantes"].add(p["id"])
            lignes.append({"type": "tutoiement", "id": p["id"], "plante": p.get("name", ""),
                           "champ": chemin, "statut": statut, "motif": motif,
                           "avant": avant, "apres": apres})
    stats["plantes"] = len(stats["plantes"])
    stats["reprises_sans_objet"] = sorted(set(reprises) - vues)
    return lignes, stats


COLONNES = ("type", "id", "plante", "champ", "statut", "motif", "avant", "apres")


def echapper(v: str) -> str:
    return v.replace("\\", "\\\\").replace("\t", "\\t").replace("\n", "\\n").replace("\r", "\\r")


def ecrire_tsv(lignes: list[dict], chemin: Path, masquer: re.Pattern | None = None) -> None:
    with open(chemin, "w", encoding="utf-8", newline="") as f:
        f.write("\t".join(COLONNES) + "\n")
        for ligne in lignes:
            d = dict(ligne)
            if masquer is not None:
                d["plante"] = re.sub(r"\s{2,}", " ", masquer.sub("", d["plante"])).strip()
            f.write("\t".join(echapper(str(d[c])) for c in COLONNES) + "\n")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--catalogue", required=True, help="export JSON du catalogue (réponse de GET /plants)")
    ap.add_argument("--reprises", type=Path, help="reprises manuelles, indexées « id|champ »")
    ap.add_argument("--exclure", help="expression : les chaînes qui la contiennent sont écartées et comptées")
    ap.add_argument("--masquer-nom", help="expression retirée du nom des plantes dans le fichier produit")
    ap.add_argument("--out", type=Path, required=True)
    args = ap.parse_args()

    with open(args.catalogue, encoding="utf-8") as flux:
        catalogue = json.load(flux)
    reprises = {}
    if args.reprises and args.reprises.exists():
        with open(args.reprises, encoding="utf-8") as flux:
            reprises = json.load(flux)
    exclure = re.compile(args.exclure) if args.exclure else None
    lignes, stats = preparer(catalogue, reprises, exclure)
    ecrire_tsv(lignes, args.out, re.compile(args.masquer_nom) if args.masquer_nom else None)

    print(f"  chaînes françaises examinées : {stats['examinees']}", file=sys.stderr)
    print(f"  dont vouvoyées               : {stats['vouvoyees']}", file=sys.stderr)
    print(f"  écartées par --exclure       : {stats['exclues']}", file=sys.stderr)
    print(f"  proposées automatiquement    : {stats['auto']}", file=sys.stderr)
    print(f"  reprises à la main           : {stats['relu']}", file=sys.stderr)
    print(f"  à relire                     : {stats['a_relire']}", file=sys.stderr)
    print(f"  plantes concernées           : {stats['plantes']}", file=sys.stderr)
    if stats["reprises_perimees"]:
        print(f"  ⚠️  reprises dont le texte d'origine a changé : "
              f"{len(stats['reprises_perimees'])} {stats['reprises_perimees'][:3]}", file=sys.stderr)
    if stats["reprises_sans_objet"]:
        print(f"  ⚠️  reprises qui ne visent plus rien : {len(stats['reprises_sans_objet'])}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
