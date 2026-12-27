"""Tests de `noms_du_plan` (scripts/verify-display/rapport.py).

Chaque plante du jardin factice doit se lire, par OCR, sur l'écran du plan :
dans la légende aux tailles Accessibilité ; sur le plan, ou à défaut quand on
la touche, au texte par défaut (UI Kit v0.20 et v0.21 masquent une étiquette
qui en gêne une autre).
"""
import importlib.util
import pathlib
import unittest

_CHEMIN = pathlib.Path(__file__).resolve().parent / "verify-display" / "rapport.py"
_SPEC = importlib.util.spec_from_file_location("rapport_verify_display", _CHEMIN)
rapport = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(rapport)

PLAN = [0, 100, 390, 470]
LEGENDE = [0, 600, 390, 300]
NOMS = ["Lavande vraie", "Romarin", "Géranium-lierre", "Basilic grand vert"]
MANIFESTE = {"plantes": [{"id": str(i), "nom": n} for i, n in enumerate(NOMS)]}


def page(ecran, lignes, noeuds=(), rang=0, plante=None):
    p = object.__new__(rapport.Page)
    p.ecran, p.rang, p.plante = ecran, rang, plante
    p.fenetre = [0, 0, 390, 844]
    p.haut, p.bas = 0.0, 844.0
    p.noeuds = [{"identifiant": i, "cadre": c} for i, c in noeuds]
    p.lignes = [{"texte": t, "cadre": c} for t, c in lignes]
    return p


def ligne(texte, y, x=20):
    return (texte, [x, y, 200, 20])


def lancer(captures):
    s = rapport.Signalements([])
    rapport.noms_du_plan(captures, MANIFESTE, s)
    return [x for x in s.liste if x["niveau"] == "alerte"]


class NomsALegende(unittest.TestCase):
    def test_tous_les_noms_dans_la_legende_meme_coupes_sur_deux_lignes(self):
        p = page("jardin-plan", [
            ligne("1 Géranium-", 610), ligne("lierre", 640), ligne("2 Lavande vraie", 670),
            ligne("3 Basilic", 700), ligne("grand vert", 730), ligne("4 Romarin", 760),
        ], noeuds=[("plan.map", PLAN), ("plan.legend", LEGENDE)])
        self.assertEqual(lancer({"clair-ax3": {"jardin-plan": [p]}}), [])

    def test_un_nom_absent_de_la_legende_est_une_alerte(self):
        p = page("jardin-plan", [ligne("1 Géranium-lierre", 610), ligne("2 Lavande vraie", 640), ligne("4 Romarin", 670)],
                 noeuds=[("plan.legend", LEGENDE)])
        alertes = lancer({"clair-ax3": {"jardin-plan": [p]}})
        self.assertEqual(len(alertes), 1)
        self.assertIn("Basilic grand vert", alertes[0]["message"])

    def test_un_nom_lu_sur_le_plan_ne_compte_pas_aux_tailles_accessibilite(self):
        # Ancienne version : pas de légende, un seul nom visible sur le plan.
        p = page("jardin-plan", [ligne("Géranium-lierre", 300)], noeuds=[("plan.map", PLAN)])
        alertes = lancer({"sombre-ax3": {"jardin-plan": [p]}})
        self.assertEqual(len(alertes), 4)
        self.assertTrue(all("Aucune légende" in a["message"] for a in alertes))

    def test_la_legende_se_lit_sur_plusieurs_captures(self):
        p0 = page("jardin-plan", [ligne("1 Géranium-lierre", 800), ligne("2 Lavande vraie", 830)],
                  noeuds=[("plan.legend", [0, 790, 390, 400])], rang=0)
        p1 = page("jardin-plan", [ligne("3 Basilic grand vert", 300), ligne("4 Romarin", 330)],
                  noeuds=[("plan.legend", [0, 200, 390, 400])], rang=1)
        self.assertEqual(lancer({"clair-ax3": {"jardin-plan": [p0, p1]}}), [])


class NomsAuTexteParDefaut(unittest.TestCase):
    def plan(self, lus):
        return page("jardin-plan", [ligne(n, 200 + 30 * i) for i, n in enumerate(lus)], noeuds=[("plan.map", PLAN)])

    def test_un_nom_masque_sur_le_plan_mais_lu_au_toucher_est_normal(self):
        plan = self.plan(["Lavande vraie", "Romarin", "Géranium-lierre"])
        touchee = page("jardin-plan-toucher", [ligne("Basilic grand vert", 700)], plante="Basilic grand vert")
        self.assertEqual(lancer({"clair-defaut": {"jardin-plan": [plan], "jardin-plan-toucher": [touchee]}}), [])

    def test_un_nom_masque_qui_ne_s_affiche_pas_au_toucher_est_une_alerte(self):
        plan = self.plan(["Lavande vraie", "Romarin", "Géranium-lierre"])
        touchee = page("jardin-plan-toucher", [ligne("Voir la fiche", 700)], plante="Basilic grand vert")
        alertes = lancer({"clair-defaut": {"jardin-plan": [plan], "jardin-plan-toucher": [touchee]}})
        self.assertEqual(len(alertes), 1)
        self.assertIn("ne s'affiche pas", alertes[0]["message"])

    def test_un_nom_masque_jamais_touche_est_une_alerte(self):
        plan = self.plan(["Lavande vraie", "Romarin", "Géranium-lierre"])
        alertes = lancer({"clair-defaut": {"jardin-plan": [plan]}})
        self.assertEqual(len(alertes), 1)
        self.assertIn("aucune capture", alertes[0]["message"])

    def test_le_numero_du_libelle_vocal_est_ignore(self):
        plan = self.plan(["Lavande vraie", "Romarin", "Géranium-lierre"])
        touchee = page("jardin-plan-toucher", [ligne("Basilic grand vert", 700)], plante="3. Basilic grand vert")
        self.assertEqual(lancer({"clair-defaut": {"jardin-plan": [plan], "jardin-plan-toucher": [touchee]}}), [])

    def test_un_texte_hors_du_plan_ne_compte_pas_comme_lu_sur_le_plan(self):
        # « Romarin » dans l'alerte sous le plan : ce n'est pas l'étiquette.
        plan = page("jardin-plan", [ligne("Lavande vraie", 200), ligne("Géranium-lierre", 260), ligne("Basilic grand vert", 290),
                                    ligne("Adultes, Romarin et Géranium-lierre", 700)], noeuds=[("plan.map", PLAN)])
        alertes = lancer({"clair-defaut": {"jardin-plan": [plan]}})
        self.assertEqual([a["message"].split("»")[0] for a in alertes], ["« Romarin "])



class TextesSuperposesDansUnElementCombine(unittest.TestCase):
    def texte(self, libelle, cadre, chemin):
        return {"type": "texte", "libelle": libelle, "identifiant": "", "cadre": cadre, "chemin": chemin, "ancetres": [], "zone": None}

    def lancer(self, noeuds):
        p = page("jardin-plan", [])
        p.noeuds = noeuds
        p.lisible = lambda n: True
        s = rapport.Signalements([])
        rapport.textes_superposes(p, "clair-ax3", s)
        return s.liste

    def test_une_ligne_de_legende_ne_chevauche_pas_ses_propres_textes(self):
        self.assertEqual(self.lancer([
            self.texte("4, Romarin", [34, 505, 156, 38], "/0/3"),
            self.texte("4", [34, 505, 22, 38], "/0/3/0"),
            self.texte("Romarin", [68, 505, 121, 38], "/0/3/1"),
        ]), [])

    def test_deux_textes_voisins_qui_se_chevauchent_restent_signales(self):
        self.assertEqual(len(self.lancer([
            self.texte("Romarin", [68, 505, 121, 38], "/0/3"),
            self.texte("Géranium-lierre", [70, 510, 121, 38], "/0/4"),
        ])), 1)



class TroncatureDansLaFicheCourte(unittest.TestCase):
    """A36 : sur `jardin-plan-toucher`, seule la troncature est cherchée, et
    seulement dans la fiche ouverte ; sa description, sur deux lignes, est
    coupée exprès."""

    FICHE = [16, 480, 358, 180]
    DESCRIPTION = [120, 520, 230, 32]
    ADULTE = "Taille adulte estimée : Ø 30 cm · 50 cm de haut"
    TEXTE_DESCRIPTION = "Le basilic grand vert donne de larges feuilles tendres et très parfumées tout l'été."

    def noeud(self, type_, libelle, identifiant, cadre):
        return {"type": type_, "libelle": libelle, "identifiant": identifiant, "cadre": cadre,
                "chemin": "/" + identifiant, "ancetres": [], "zone": None}

    def lancer(self, lignes, adulte_cadre=(120, 560, 230, 18)):
        p = page("jardin-plan-toucher", lignes)
        p.noeuds = [
            self.noeud("autre", "", "plan.sheet", self.FICHE),
            self.noeud("texte", self.TEXTE_DESCRIPTION, "plan.sheet.description", self.DESCRIPTION),
            self.noeud("texte", self.ADULTE, "plan.sheet.adult", list(adulte_cadre)),
            self.noeud("texte", "Adultes, Romarin et Géranium-lierre se toucheront.", "", [20, 700, 340, 40]),
        ]
        s = rapport.Signalements([])
        rapport.textes_coupes_dans_la_fiche(p, "clair-defaut", s)
        return [x for x in s.liste if x["niveau"] == "alerte"]

    def test_la_taille_adulte_tronquee_est_une_alerte(self):
        alertes = self.lancer([("Taille adulte estimée : Ø 30 cm...", [120, 560, 230, 16])])
        self.assertEqual(len(alertes), 1)
        self.assertIn("50 cm de haut", alertes[0]["message"])

    def test_la_description_coupee_sur_deux_lignes_est_voulue(self):
        self.assertEqual(self.lancer([("Le basilic grand vert donne de", [120, 522, 220, 14]),
                                      ("larges feuilles tendres et très p...", [120, 537, 220, 14])]), [])

    def test_un_texte_coupe_hors_de_la_fiche_est_ignore(self):
        self.assertEqual(self.lancer([("Adultes, Romarin et Géranium-lierre se tou...", [20, 700, 340, 18])]), [])

    def test_la_taille_adulte_entiere_ne_signale_rien(self):
        self.assertEqual(self.lancer([("Taille adulte estimée : Ø 30 cm ·", [120, 560, 230, 16]),
                                      ("50 cm de haut", [120, 576, 100, 16])], adulte_cadre=(120, 560, 230, 34)), [])

    def test_sans_fiche_ouverte_rien_n_est_cherche(self):
        p = page("jardin-plan-toucher", [("Taille adulte estimée : Ø 30 cm...", [120, 560, 230, 16])])
        p.noeuds = []
        s = rapport.Signalements([])
        rapport.textes_coupes_dans_la_fiche(p, "clair-defaut", s)
        self.assertEqual(s.liste, [])


if __name__ == "__main__":
    unittest.main()
