#!/usr/bin/env python3
"""Refuse toute couleur écrite en dur dans le code de la RA.

Les valeurs visuelles de la RA ont une seule source :
`ArboreDesign.ARGuideStyle` (ArboreUi/ArboreUi/DesignSystem/ARGuideStyle.swift).
C'est ce qui garantit qu'un tracé a le même rendu à la création d'un jardin et
à son retracé. Ce contrôle échoue dès qu'un fichier de la RA construit une
couleur à partir de composantes ou d'un code hexadécimal, au lieu de la prendre
dans ARGuideStyle ou dans les jetons d'ArboreDesign.

    python3 scripts/check-ar-hardcoded-colors.py            # vérifie le dépôt
    python3 scripts/check-ar-hardcoded-colors.py --self-test

Code de sortie : 0 si tout va bien, 1 sinon. Aucune dépendance.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
APP = ROOT / "ArboreUi" / "ArboreUi"

# Les dossiers qui dessinent dans la RA : le placement, et le tracé de création.
SCANNED = [APP / "ARGarden", APP / "measure app"]

# Des fichiers dont les couleurs sont des DONNÉES, pas de l'habillage. Chaque
# exception dit pourquoi : la liste ne doit pas servir d'échappatoire.
ALLOWED = {
    # Le nuancier du filtre « couleur de la plante » : chaque valeur EST la
    # couleur qu'elle nomme (blanc, jaune, rose...).
    "ARGarden/PlantCatalogPreferenceViews.swift",
    # Couleurs de débogage des classes de segmentation, lues sur une table.
    "ARGarden/SceneUnderstanding/COCOPanopticClass.swift",
    # Couleurs de débogage des types de surface, hors des builds livrés.
    "ARGarden/Surfaces/SurfaceType.swift",
}

PATTERNS = [
    # UIColor(red:…), UIColor(white:…), UIColor(hue:…), UIColor(displayP3Red:…), UIColor(hex:…)
    re.compile(r"\bUIColor\(\s*(red|white|hue|displayP3Red|hex)\s*:"),
    # Color(red:…), Color(white:…), Color(hue:…), Color(hex:…), Color(.sRGB, …)
    re.compile(r"(?<![A-Za-z_.])Color\(\s*(red|white|hue|hex)\s*:"),
    re.compile(r"(?<![A-Za-z_.])Color\(\s*\.(sRGB|sRGBLinear|displayP3)\b"),
    re.compile(r"#colorLiteral\("),
    # Un code hexadécimal de couleur dans une chaîne.
    re.compile(r"\"#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?\""),
]


def strip_comment(line: str) -> str:
    """Retire un commentaire de fin de ligne, sans toucher aux chaînes."""
    in_string = False
    index = 0
    while index < len(line) - 1:
        char = line[index]
        if char == "\\" and in_string:
            index += 2
            continue
        if char == '"':
            in_string = not in_string
        elif not in_string and line[index:index + 2] == "//":
            return line[:index]
        index += 1
    return line


def find(text: str):
    """Rend (numéro de ligne, ligne) pour chaque couleur en dur trouvée."""
    hits = []
    for number, raw in enumerate(text.splitlines(), 1):
        line = strip_comment(raw)
        if any(pattern.search(line) for pattern in PATTERNS):
            hits.append((number, raw.strip()))
    return hits


def scan():
    failures = []
    for folder in SCANNED:
        for path in sorted(folder.rglob("*.swift")):
            relative = path.relative_to(APP).as_posix()
            if relative in ALLOWED:
                continue
            for number, line in find(path.read_text(encoding="utf-8")):
                failures.append(f"{relative}:{number}: {line[:120]}")
    return failures


def self_test():
    refused = [
        'let c = UIColor(red: 0.1, green: 0.2, blue: 0.3, alpha: 1)',
        'node.color = UIColor(hex: "#2BEE79")',
        '.fill(Color(hex: "#FFB020"))',
        'Color(red: 0.9, green: 0.4, blue: 0.1)',
        'let tint = Color(.sRGB, red: 1, green: 0, blue: 0)',
        'let raw = "#3D7749"',
        'UIColor(white: 0.5, alpha: 1)',
    ]
    accepted = [
        'let c = ArboreDesign.ARGuideStyle.guide',
        '.foregroundStyle(ArboreDesign.Colors.textPrimary)',
        '.fill(Color(ArboreDesign.ARGuideStyle.guide))',
        'let c = UIColor(ArboreDesign.Colors.primaryGreen)',
        '// ancien vert vif : UIColor(hex: "#2BEE79")',
        '.foregroundColor(.white)',
        'let issue = "#111 et #903"',
        'SomeColor(red: 1)',
    ]
    errors = []
    for line in refused:
        if not find(line):
            errors.append(f"non détecté : {line}")
    for line in accepted:
        if find(line):
            errors.append(f"refusé à tort : {line}")
    for error in errors:
        print(error, file=sys.stderr)
    print("auto-test : " + ("échec" if errors else f"{len(refused) + len(accepted)} cas corrects"))
    return 1 if errors else 0


def main():
    if "--self-test" in sys.argv:
        return self_test()
    failures = scan()
    if failures:
        print("Couleur écrite en dur dans le code de la RA :", file=sys.stderr)
        for failure in failures:
            print("  " + failure, file=sys.stderr)
        print(
            "\nPrends-la dans ArboreDesign.ARGuideStyle (DesignSystem/ARGuideStyle.swift) "
            "ou dans les jetons d'ArboreDesign.",
            file=sys.stderr,
        )
        return 1
    print("RA : aucune couleur écrite en dur hors d'ARGuideStyle.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
