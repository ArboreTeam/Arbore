#!/usr/bin/env bash
# Affiche l'UDID d'un simulateur iPhone qui existe vraiment sur cette machine,
# sur le runtime iOS le plus récent, de préférence le plus récent des iPhone
# Pro (sans Max). Les simulateurs livrés changent d'une image
# macOS (ou d'une version de Xcode) à l'autre : ne jamais en demander un par son
# nom (« iPhone 16 Pro » a disparu de macos-15 le 15/12/2026).
#
# Usage : -destination "platform=iOS Simulator,id=$(scripts/pick-ios-simulator.sh)"
#
# ARBORE_SIMULATOR_UDID         impose un simulateur précis (vérifié disponible).
# ARBORE_SIMULATEURS_INTERDITS  UDID séparés par des espaces, jamais retenus.
#                               Par défaut : les simulateurs qui portent un
#                               compte réel (même liste que verify-display.sh).
# Code de sortie 1, sans rien sur stdout, si aucun iPhone n'est disponible.
set -euo pipefail

export ARBORE_SIMULATEURS_INTERDITS="${ARBORE_SIMULATEURS_INTERDITS-A8F8501A-21E3-4505-9B6B-88DD614AC4A6 9EF11D01-D91E-4C38-827D-CFF452F823E8}"

xcrun simctl list devices available -j | python3 -c '
import json, os, re, sys

devices = json.load(sys.stdin)["devices"]
forced = os.environ.get("ARBORE_SIMULATOR_UDID", "").strip()
banned = set(os.environ.get("ARBORE_SIMULATEURS_INTERDITS", "").split())

def version(runtime):
    # com.apple.CoreSimulator.SimRuntime.iOS-26-2 -> (26, 2) ; tri numérique,
    # pour que iOS-26-10 passe après iOS-26-2.
    m = re.search(r"\.iOS-([0-9-]+)$", runtime)
    return tuple(int(p) for p in m.group(1).split("-")) if m else None

iphones = []
for runtime, devs in devices.items():
    v = version(runtime)
    if v is None:
        continue
    for d in devs:
        if d.get("isAvailable", True) and d["name"].startswith("iPhone") and d["udid"] not in banned:
            iphones.append((v, d["name"], d["udid"]))

if forced:
    if forced in banned or forced not in {u for _, _, u in iphones}:
        sys.exit("simulateur %s indisponible ou interdit" % forced)
    print(forced)
    sys.exit(0)

if not iphones:
    sys.exit("aucun simulateur iPhone disponible")

# Sur le runtime le plus récent, on préfère le plus récent des iPhone « Pro »
# (sans Max), un écran proche de celui des tests d interface. Un tri par nom
# prenait le dernier par ordre alphabétique, soit l iPhone SE, dont le petit
# écran faisait échouer RappelArrosageUITests. Le numéro de modèle se compare
# comme un nombre : 17 passe avant 16, et 9 ne passe pas devant 16.
# (Pas d apostrophe dans ce bloc : il est entre apostrophes pour le shell.)
def rang(entree):
    _, nom, _ = entree
    pro = re.fullmatch(r"iPhone (\d+) Pro", nom)
    if pro:
        return (2, int(pro.group(1)))
    numero = re.match(r"iPhone (\d+)", nom)
    if numero:
        return (1, int(numero.group(1)))
    if nom.startswith("iPhone SE"):
        return (-1, 0)  # le plus petit écran : en tout dernier recours
    return (0, 0)  # iPhone Air… seulement à défaut de modèle numéroté

plus_recent = max(v for v, _, _ in iphones)
candidats = [e for e in iphones if e[0] == plus_recent]
v, name, udid = max(candidats, key=lambda e: (rang(e), e[1], e[2]))
print("Simulateur retenu : %s (iOS %s) %s" % (name, ".".join(map(str, v)), udid), file=sys.stderr)
print(udid)
'
