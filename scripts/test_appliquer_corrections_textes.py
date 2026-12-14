#!/usr/bin/env python3
"""Tests de scripts/appliquer-corrections-textes.py.

Un seul sujet : **ce script n'écrit que ce qui a été relu, là où ça a été
relu.** Une correction de texte vaut pour une valeur précise ; ces tests
éprouvent ce qui se passe quand la base ne porte plus cette valeur, et ce que
le script refuse de lire.

La collection est remplacée par un double en mémoire, qui répond à `find_one`
et à `update_one` avec la même sémantique de filtre que Mongo pour les chemins
pointés : aucun test n'ouvre de base.

  python3 -m unittest discover -s scripts -p 'test_*.py'
"""
import importlib.util
import pathlib
import tempfile
import unittest

_racine = pathlib.Path(__file__).resolve().parents[1]
_spec = importlib.util.spec_from_file_location(
    "appliquer_corrections_textes", _racine / "scripts" / "appliquer-corrections-textes.py")
act = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(act)

ID = "6924d6f7ca5a94b498fe9951"
AUTRE = "6af49d72ec9e82ac96bc4219"


class Resultat:
    def __init__(self, n):
        self.matched_count = n


class FausseCollection:
    """Des fiches en mémoire, filtrées par `_id` et par chemins pointés."""

    def __init__(self, docs):
        self.docs = {d["_id"]: d for d in docs}
        self.ecritures = 0

    def _trouve(self, filtre):
        doc = self.docs.get(filtre["_id"])
        if doc is None:
            return None
        for chemin, attendu in filtre.items():
            if chemin != "_id" and act.valeur(doc, chemin) != attendu:
                return None
        return doc

    def find_one(self, filtre, projection=None):
        return self._trouve(filtre)

    def update_one(self, filtre, maj):
        doc = self._trouve(filtre)
        if doc is None:
            return Resultat(0)
        for chemin, nouvelle in maj["$set"].items():
            *parents, dernier = chemin.split(".")
            cible = doc
            for segment in parents:
                cible = cible[int(segment)] if isinstance(cible, list) else cible[segment]
            if isinstance(cible, list):
                cible[int(dernier)] = nouvelle
            else:
                cible[dernier] = nouvelle
        self.ecritures += 1
        return Resultat(1)


def fiche(_id=ID):
    return {
        "_id": _id,
        "description": "Arrosez peu.",
        "translations": {"fr": {"description": "Arrosez peu.",
                                "sun": {"tips": ["Tournez le pot.", "Évitez le soleil."]}}},
        "botanicalProfile": {"petToxicity": {"value": "irritant", "detail": "Mechanically irritant."}},
    }


def ligne(champ="translations.fr.sun.tips.1", avant="Évitez le soleil.", apres="Évite le soleil.",
          statut="auto", _id=ID):
    return {"type": "tutoiement", "id": _id, "plante": "Cactus", "champ": champ, "statut": statut,
            "motif": "", "avant": avant, "apres": apres, "origine": "test:2"}


def identite(x):
    return x


class LeGardeFouAvant(unittest.TestCase):
    """Le cœur du script : la valeur en base doit être celle qui a été relue."""

    def test_la_valeur_relue_s_ecrit(self):
        c = FausseCollection([fiche()])
        plan = act.planifier(c, [ligne()], identite)
        self.assertEqual(len(plan[act.A_ECRIRE]), 1)
        ecrites, manquees = act.ecrire(c, plan[act.A_ECRIRE], identite)
        self.assertEqual((len(ecrites), manquees), (1, []))
        self.assertEqual(c.docs[ID]["translations"]["fr"]["sun"]["tips"],
                         ["Tournez le pot.", "Évite le soleil."])

    def test_une_valeur_qui_a_bouge_n_est_pas_ecrasee(self):
        """Quelqu'un a retouché le texte depuis le relevé : la correction ne vaut plus."""
        doc = fiche()
        doc["translations"]["fr"]["sun"]["tips"][1] = "Évitez le soleil direct de midi."
        c = FausseCollection([doc])
        plan = act.planifier(c, [ligne()], identite)
        self.assertEqual(len(plan[act.DIVERGENTE]), 1)
        self.assertEqual(plan[act.A_ECRIRE], [])

    def test_le_script_est_rejouable(self):
        c = FausseCollection([fiche()])
        act.ecrire(c, act.planifier(c, [ligne()], identite)[act.A_ECRIRE], identite)
        plan = act.planifier(c, [ligne()], identite)
        self.assertEqual(len(plan[act.DEJA]), 1)
        self.assertEqual(plan[act.A_ECRIRE], [])
        self.assertEqual(c.ecritures, 1)

    def test_une_fiche_modifiee_entre_lecture_et_ecriture_est_manquee(self):
        """Le filtre de l'écriture porte l'« avant » : la simulation ne suffit pas à garantir."""
        c = FausseCollection([fiche()])
        plan = act.planifier(c, [ligne()], identite)
        c.docs[ID]["translations"]["fr"]["sun"]["tips"][1] = "Autre chose."
        ecrites, manquees = act.ecrire(c, plan[act.A_ECRIRE], identite)
        self.assertEqual((ecrites, len(manquees)), ([], 1))
        self.assertEqual(c.docs[ID]["translations"]["fr"]["sun"]["tips"][1], "Autre chose.")

    def test_fiche_ou_champ_absent_sont_introuvables(self):
        c = FausseCollection([fiche()])
        plan = act.planifier(c, [ligne(_id=AUTRE), ligne(champ="translations.fr.sun.tips.7")], identite)
        self.assertEqual(len(plan[act.INTROUVABLE]), 2)

    def test_une_ligne_a_relire_ne_s_ecrit_jamais(self):
        c = FausseCollection([fiche()])
        plan = act.planifier(c, [ligne(statut="à relire")], identite)
        self.assertEqual(len(plan[act.EN_ATTENTE]), 1)
        self.assertEqual(plan[act.A_ECRIRE], [])

    def test_un_seul_rang_de_liste_est_touche(self):
        c = FausseCollection([fiche()])
        act.ecrire(c, [ligne()], identite)
        self.assertEqual(c.docs[ID]["translations"]["fr"]["sun"]["tips"][0], "Tournez le pot.")


class CeQueLeScriptRefuseDeLire(unittest.TestCase):

    def test_le_verdict_de_toxicite_n_est_pas_un_texte(self):
        """`value` est une valeur close, `flags` un drapeau : aucune correction
        rédactionnelle n'a à y toucher (#778, #781)."""
        for champ in ("botanicalProfile.petToxicity.value", "botanicalProfile.childToxicity.value",
                      "flags.toxicToPets", "botanicalProfile.petToxicity.evidence.sourceName",
                      "botanicalProfile.petToxicity.evidence.reviewedAt", "name", "modelURL",
                      "botanicalProfile.petToxicity"):
            with self.subTest(champ=champ):
                self.assertTrue(act.ecarts([ligne(champ=champ)]), champ)

    def test_les_textes_sont_acceptes(self):
        for champ in ("description", "translations.fr.description", "translations.fr.water.amount",
                      "translations.de.care.weekly.3", "botanicalProfile.petToxicity.detail",
                      "botanicalProfile.childToxicity.detail"):
            with self.subTest(champ=champ):
                self.assertEqual(act.ecarts([ligne(champ=champ)]), [])

    def test_apres_vide_identique_ou_en_double(self):
        self.assertTrue(act.ecarts([ligne(apres="  ")]))
        self.assertTrue(act.ecarts([ligne(apres="Évitez le soleil.")]))
        self.assertTrue(act.ecarts([ligne(), ligne()]))
        self.assertTrue(act.ecarts([ligne(statut="validé")]))
        self.assertTrue(act.ecarts([ligne(_id="cactus")]))

    def test_un_entete_inattendu_fait_refuser_le_fichier(self):
        with tempfile.TemporaryDirectory() as d:
            p = pathlib.Path(d) / "x.tsv"
            p.write_text("id\tchamp\tapres\n", encoding="utf-8")
            with self.assertRaises(ValueError):
                act.lire_corrections(p)


class Inverser(unittest.TestCase):

    def test_inverser_defait_ce_qui_a_ete_ecrit(self):
        c = FausseCollection([fiche()])
        lot = [ligne(), ligne(champ="description", avant="Arrosez peu.", apres="Arrose peu.")]
        act.ecrire(c, act.planifier(c, lot, identite)[act.A_ECRIRE], identite)
        retour = act.inverser(lot)
        act.ecrire(c, act.planifier(c, retour, identite)[act.A_ECRIRE], identite)
        self.assertEqual(c.docs[ID], fiche())

    def test_inverser_ignore_les_lignes_jamais_ecrites(self):
        self.assertEqual(act.inverser([ligne(statut="à relire")]), [])


class LesFichiersLivres(unittest.TestCase):
    """Les corrections versionnées dans `data/corrections/` doivent rester recevables."""

    def _lot(self, nom):
        return act.lire_corrections(_racine / "data" / "corrections" / nom)

    def test_les_deux_fichiers_passent_les_controles(self):
        lot = self._lot("securite-foyer.tsv") + self._lot("tutoiement-fr.tsv")
        self.assertEqual(act.ecarts(lot), [])

    def test_la_securite_du_foyer_ne_vise_que_le_texte_de_cactus(self):
        lot = self._lot("securite-foyer.tsv")
        self.assertEqual(sorted(l["champ"] for l in lot),
                         ["botanicalProfile.childToxicity.detail", "botanicalProfile.petToxicity.detail"])
        self.assertEqual({l["id"] for l in lot}, {ID})

    def test_le_tutoiement_ne_vise_que_le_francais(self):
        for l in self._lot("tutoiement-fr.tsv"):
            self.assertTrue(l["champ"] == "description" or l["champ"].startswith("translations.fr."),
                            l["champ"])

    def test_aucun_tiret_cadratin_n_est_introduit(self):
        for l in self._lot("securite-foyer.tsv") + self._lot("tutoiement-fr.tsv"):
            self.assertLessEqual(l["apres"].count("—"), l["avant"].count("—"), l["origine"])


if __name__ == "__main__":
    unittest.main()
