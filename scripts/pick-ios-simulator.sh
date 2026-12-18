#!/usr/bin/env bash
# Affiche l'UDID d'un simulateur iPhone qui existe vraiment sur cette machine,
# sur le runtime iOS le plus récent. Les simulateurs livrés changent d'une image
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
iphones.sort()
v, name, udid = iphones[-1]
print("Simulateur retenu : %s (iOS %s) %s" % (name, ".".join(map(str, v)), udid), file=sys.stderr)
print(udid)
'
