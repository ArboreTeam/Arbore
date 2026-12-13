#!/usr/bin/env python3
"""Refuse tout retour haptique créé ailleurs que dans ArboreFeedback.

Les retours haptiques de l'app ont une seule source :
`ArboreUi/ArboreUi/Feedback/ArboreFeedback.swift` (UI Kit v0.18, section 8).
Un écran demande un jeton (`ArboreFeedback.shared.play(.plantePosee)`), jamais
une vibration précise. Ce contrôle échoue dès qu'un fichier Swift de l'app
crée un générateur haptique, pose un `.sensoryFeedback`, ouvre un moteur Core
Haptics ou joue un son système.

Exception unique : une ligne marquée `// arbore-feedback: code inactif`. Elle
désigne un des sites du code inactif (pose automatique coupée, `ARPage` sans
appelant), laissés tels quels pour être supprimés avec leur code. Le nombre de
ces exceptions est plafonné : il ne peut que baisser.

    python3 scripts/check-feedback-central.py            # vérifie le dépôt
    python3 scripts/check-feedback-central.py --self-test

Code de sortie : 0 si tout va bien, 1 sinon. Aucune dépendance.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
APP = ROOT / "ArboreUi" / "ArboreUi"
CENTRAL = APP / "Feedback" / "ArboreFeedback.swift"

INTERDIT = re.compile(
    r"\b(UIImpactFeedbackGenerator|UINotificationFeedbackGenerator|UISelectionFeedbackGenerator"
    r"|CHHapticEngine|AudioServicesPlaySystemSound)\b|\.sensoryFeedback\s*\(")
MARQUE_INACTIF = "// arbore-feedback: code inactif"
# Les 5 sites du code inactif relevés le 13/12/2026. Ce plafond ne monte jamais.
PLAFOND_INACTIF = 5


def fautes(fichiers):
    """Rend (fautes, nombre d'exceptions marquées) pour une liste (nom, texte)."""
    trouvees, inactifs = [], 0
    for nom, texte in fichiers:
        for no, ligne in enumerate(texte.splitlines(), start=1):
            code = ligne.split("//", 1)[0] if MARQUE_INACTIF not in ligne else ligne.split(MARQUE_INACTIF, 1)[0]
            if not INTERDIT.search(code):
                continue
            if MARQUE_INACTIF in ligne:
                inactifs += 1
                continue
            trouvees.append(f"{nom}:{no}: {ligne.strip()}")
    if inactifs > PLAFOND_INACTIF:
        trouvees.append(f"{inactifs} lignes marquées « code inactif », plafond {PLAFOND_INACTIF} : "
                        "la marque ne sert qu'aux sites relevés le 13/12, pas à du code nouveau")
    return trouvees, inactifs


def fichiers_du_depot():
    for chemin in sorted(APP.rglob("*.swift")):
        if chemin == CENTRAL:
            continue
        yield str(chemin.relative_to(ROOT)), chemin.read_text(encoding="utf-8")


def self_test():
    ok = True

    def attendre(titre, condition):
        nonlocal ok
        if not condition:
            ok = False
            print(f"ÉCHEC du test interne : {titre}", file=sys.stderr)

    f, _ = fautes([("a.swift", "UIImpactFeedbackGenerator(style: .light).impactOccurred()")])
    attendre("un générateur dans un écran est refusé", len(f) == 1)
    f, _ = fautes([("a.swift", ".sensoryFeedback(.success, trigger: x)")])
    attendre("un sensoryFeedback est refusé", len(f) == 1)
    f, _ = fautes([("a.swift", "let e = try CHHapticEngine()")])
    attendre("Core Haptics hors du point central est refusé", len(f) == 1)
    f, _ = fautes([("a.swift", "ArboreFeedback.shared.play(.plantePosee)")])
    attendre("un jeton est accepté", f == [])
    f, _ = fautes([("a.swift", "// UIImpactFeedbackGenerator était utilisé ici")])
    attendre("un commentaire n'est pas du code", f == [])
    f, n = fautes([("a.swift", "UIImpactFeedbackGenerator(style: .light).impactOccurred()  " + MARQUE_INACTIF + ", à supprimer")])
    attendre("une ligne marquée code inactif est tolérée", f == [] and n == 1)
    trop = [("a.swift", "\n".join("UISelectionFeedbackGenerator()  " + MARQUE_INACTIF for _ in range(PLAFOND_INACTIF + 1)))]
    f, _ = fautes(trop)
    attendre("le plafond des exceptions tient", len(f) == 1)
    return ok


def main():
    if "--self-test" in sys.argv:
        if not self_test():
            return 1
        print("check-feedback-central : tests internes OK")
        return 0
    trouvees, inactifs = fautes(fichiers_du_depot())
    if trouvees:
        print("Retour haptique créé hors d'ArboreFeedback :", file=sys.stderr)
        for faute in trouvees:
            print(f"  {faute}", file=sys.stderr)
        print("Demander un jeton : ArboreFeedback.shared.play(.<jeton>)", file=sys.stderr)
        return 1
    print(f"Retours haptiques : tous passent par ArboreFeedback ({inactifs} site(s) du code inactif, à supprimer).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
