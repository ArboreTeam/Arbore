#!/usr/bin/env python3
"""Tests de scripts/tutoyer-catalogue.py.

Un seul sujet : **le script ne conjugue que ce qu'il sait conjuguer, et dit le
reste.** Passer de « vous » à « tu » n'est pas un remplacement de chaîne ; les
cas ci-dessous sont ceux où un remplacement naïf se trompe, tous relevés dans le
catalogue.

  python3 -m unittest discover -s scripts -p 'test_*.py'
"""
import importlib.util
import pathlib
import unittest

_chemin = pathlib.Path(__file__).resolve().parents[1] / "scripts" / "tutoyer-catalogue.py"
_spec = importlib.util.spec_from_file_location("tutoyer_catalogue", _chemin)
tc = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(tc)


class Conjugaison(unittest.TestCase):

    def _propre(self, avant, attendu):
        apres, alertes = tc.tutoyer(avant)
        self.assertEqual(apres, attendu)
        self.assertEqual(alertes, [], avant)

    def test_imperatif_des_verbes_en_er(self):
        self._propre("Arrosez puis laissez sécher.", "Arrose puis laisse sécher.")

    def test_radical_qui_change(self):
        self._propre("Protégez, jetez, essuyez et rappelez.", "Protège, jette, essuie et rappelle.")

    def test_autres_groupes(self):
        self._propre("Tenez, attendez, réduisez, choisissez et mettez.",
                     "Tiens, attends, réduis, choisis et mets.")

    def test_indicatif_apres_vous(self):
        """« vous arrosez » n'est pas « Arrosez » : le « s » revient."""
        self._propre("Le pot se rince quand vous arrosez.", "Le pot se rince quand tu arroses.")
        self._propre("Si vous n’avez que de l’eau du robinet.", "Si tu n’as que de l’eau du robinet.")
        self._propre("Si vous le déplacez.", "Si tu le déplaces.")
        self._propre("Vous pouvez tailler.", "Tu peux tailler.")

    def test_reflechis(self):
        self._propre("Assurez-vous que le pot s’égoutte.", "Assure-toi que le pot s’égoutte.")
        self._propre("Si vous vous absentez en été.", "Si tu t’absentes en été.")
        self._propre("Ne vous fiez pas au calendrier.", "Ne te fie pas au calendrier.")

    def test_pronom_apres_imperatif(self):
        self._propre("Placez-la au soleil.", "Place-la au soleil.")
        self._propre("Coupez-en deux.", "Coupes-en deux.")

    def test_elision_qui_disparait(self):
        self._propre("N’allez pas jusqu’au flétrissement.", "Ne va pas jusqu’au flétrissement.")


class Complements(unittest.TestCase):

    def test_te_ou_toi(self):
        self.assertEqual(tc.tutoyer("Elle vous dit si le pot vous coûte de l’eau.")[0],
                         "Elle te dit si le pot te coûte de l’eau.")
        self.assertEqual(tc.tutoyer("Elle s’épanouira chez vous.")[0], "Elle s’épanouira chez toi.")
        self.assertEqual(tc.tutoyer("Avant de vous engager.")[0], "Avant de t’engager.")
        self.assertEqual(tc.tutoyer("L’agapanthe vous offre des fleurs.")[0], "L’agapanthe t’offre des fleurs.")

    def test_possessifs(self):
        self.assertEqual(tc.tutoyer("Votre plante, votre jardin, vos mains.")[0],
                         "Ta plante, ton jardin, tes mains.")
        # Un féminin à voyelle prend « ton ».
        self.assertEqual(tc.tutoyer("Si votre eau est calcaire.")[0], "Si ton eau est calcaire.")

    def test_l_apostrophe_du_texte_est_respectee(self):
        self.assertEqual(tc.tutoyer("L'engrais vous aide.")[0], "L'engrais t'aide.")


class CeQuiNEstPasTouche(unittest.TestCase):

    def test_assez_et_chez_ne_sont_pas_des_verbes(self):
        self.assertEqual(tc.tutoyer("Assez de lumière chez le fleuriste."),
                         ("Assez de lumière chez le fleuriste.", []))

    def test_un_participe_n_est_pas_un_ordre(self):
        apres, alertes = tc.tutoyer("Les feuilles sont coriaces et faites pour l’air sec.")
        self.assertEqual(apres, "Les feuilles sont coriaces et faites pour l’air sec.")
        self.assertEqual(alertes, [])
        self.assertEqual(tc.tutoyer("Faites pivoter le pot.")[0], "Fais pivoter le pot.")

    def test_un_texte_deja_tutoye_ne_bouge_pas(self):
        for texte in ("Arrose quand la terre est sèche.", "Tu peux la sortir en été."):
            self.assertEqual(tc.tutoyer(texte), (texte, []))

    def test_la_transformation_est_stable(self):
        une_fois = tc.tutoyer("Arrosez votre plante quand vous pouvez, et assurez-vous du drainage.")[0]
        self.assertEqual(tc.tutoyer(une_fois)[0], une_fois)


class CeQuiEstSignale(unittest.TestCase):
    """Une proposition incertaine se dit : elle ne s'invente pas."""

    def test_un_verbe_inconnu_n_est_pas_conjugue(self):
        apres, alertes = tc.tutoyer("Zinzolinez les feuilles.")
        self.assertEqual(apres, "Zinzolinez les feuilles.")
        self.assertTrue(any("Zinzolinez" in a for a in alertes))

    def test_un_genre_inconnu_laisse_votre(self):
        apres, alertes = tc.tutoyer("Votre xylophone.")
        self.assertIn("Votre", apres)
        self.assertTrue(any("genre inconnu" in a for a in alertes))

    def test_un_second_verbe_apres_vous_est_a_relire(self):
        """« tu sors la plante et coupe » : rien ne dit si le second est un ordre."""
        _, alertes = tc.tutoyer("Soit vous sortez la plante et coupez la motte.")
        self.assertIn("verbes coordonnés après « vous »", alertes)

    def test_un_texte_tronque_est_a_relire(self):
        _, alertes = tc.tutoyer("Aloe, Crassula ou Opuntia : vous")
        self.assertIn("texte tronqué sur « vous »", alertes)


class Preparation(unittest.TestCase):

    def _catalogue(self):
        return [{"id": "6924d6f7ca5a94b498fe9951", "name": "Cactus",
                 "description": "Arrosez peu.",
                 "translations": {
                     "fr": {"description": "Arrosez peu.", "sun": {"tips": ["Lumière vive.", "Tournez le pot."]}},
                     "de": {"description": "Gießen Sie wenig."}}}]

    def test_seul_le_francais_est_propose_avec_son_chemin_mongo(self):
        lignes, stats = tc.preparer(self._catalogue(), {}, None)
        self.assertEqual([l["champ"] for l in lignes],
                         ["description", "translations.fr.description", "translations.fr.sun.tips.1"])
        self.assertEqual(stats["auto"], 3)

    def test_une_reprise_remplace_la_proposition(self):
        cle = "6924d6f7ca5a94b498fe9951|description"
        reprises = {cle: {"avant": tc.empreinte("Arrosez peu."), "apres": "Arrose avec retenue."}}
        lignes, stats = tc.preparer(self._catalogue(), reprises, None)
        self.assertEqual((lignes[0]["apres"], lignes[0]["statut"]), ("Arrose avec retenue.", "relu"))

    def test_une_reprise_perimee_n_est_pas_appliquee(self):
        """Le texte d'origine a changé : la reprise a été écrite pour un autre texte."""
        cle = "6924d6f7ca5a94b498fe9951|description"
        reprises = {cle: {"avant": tc.empreinte("Un autre texte."), "apres": "Arrose avec retenue."}}
        lignes, stats = tc.preparer(self._catalogue(), reprises, None)
        self.assertEqual(lignes[0]["apres"], "Arrose peu.")
        self.assertEqual(stats["reprises_perimees"], [cle])


if __name__ == "__main__":
    unittest.main()
