#!/bin/bash
# Vérification automatique de l'affichage de l'app iOS.
#
# Compile l'app en Debug, l'ouvre au simulateur sur le jardin factice
# (`-mockGarden` : aucune requête ne sort, voir ArboreUi/ArboreUi/MockGarden/),
# photographie chaque écran atteignable sans caméra en clair et en sombre, au
# texte par défaut et en Accessibilité 3, compare au UI Kit et signale :
# texte coupé ou superposé, élément sous la barre d'onglets, image vide,
# symbole SF resté à un emplacement du CSV des icônes, icône qui déborde,
# variante sombre absente, nom de plante illisible sur le plan (légende aux
# tailles Accessibilité, nom au toucher au texte par défaut). Écrit un
# rapport HTML autonome et un résumé JSON.
#
# Code de retour : 0 sans alerte, 1 avec des alertes, 2 sur une erreur du script.
#
# Usage : scripts/verify-display.sh [options]
#   --udid <UDID>           simulateur à employer (défaut : « verif-affichage »,
#                           iPhone 17 sur le runtime iOS le plus récent,
#                           créé s'il manque)
#   --derived-data <dossier> DerivedData (défaut : build/verify-display dans ArboreUi/)
#   --out <dossier>         rapport (défaut : ~/Desktop/Arbore-refonte/verification)
#   --work <dossier>        captures intermédiaires (défaut : /tmp/arbore-verify-display)
#   --kit-zip <zip>         archive du UI Kit (défaut : voir KIT ci-dessous)
#   --csv <fichier>         CSV des icônes (défaut : docs/design-system/presets/DA-icones-v2/liste-icones.csv)
#   --ecrans a,b,c          limiter aux écrans cités (noms `-mockScreen`)
#   --variantes a,b         parmi clair-defaut, clair-ax3, sombre-defaut, sombre-ax3
#   --skip-build            réemployer le build présent dans le DerivedData
#   --garder-captures       ne pas effacer les captures intermédiaires à la fin
#
# Variables : ARBORE_KIT_ZIP (comme --kit-zip), ARBORE_VERIFY_NODE_PATH (dossier
# node_modules contenant Playwright), ARBORE_VERIFY_OUTILS (cache des outils).

set -u
set -o pipefail

RACINE="$(cd "$(dirname "$0")/.." && pwd)"
OUTILS_SCRIPT="$RACINE/scripts/verify-display"
IOS="$RACINE/ArboreUi"
SCHEMA="ArboreUi"
PAQUET="com.arboreteam.arbore"
NOM_SIMULATEUR="verif-affichage"
TYPE_APPAREIL="com.apple.CoreSimulator.SimDeviceType.iPhone-17"
# Le runtime n'est pas fixé : une version de Xcode retire les anciens. On prend
# le plus récent installé au moment de créer le simulateur.
SYSTEME=""
# Simulateurs qui portent un compte réel : jamais employés, même sur demande.
INTERDITS="A8F8501A-21E3-4505-9B6B-88DD614AC4A6 9EF11D01-D91E-4C38-827D-CFF452F823E8"
FILE_DE_BUILD="/tmp/arbore-lot-final/outils.sh"

UDID=""
DERIVED="$IOS/build/verify-display"
SORTIE="$HOME/Desktop/Arbore-refonte/verification"
TRAVAIL="/tmp/arbore-verify-display"
KIT_ZIP="${ARBORE_KIT_ZIP:-}"
CSV="$RACINE/docs/design-system/presets/DA-icones-v2/liste-icones.csv"
ECRANS=""
VARIANTES="clair-defaut,clair-ax3,sombre-defaut,sombre-ax3"
SAUTER_BUILD=0
GARDER=0

while [ $# -gt 0 ]; do
  case "$1" in
    --udid) UDID="$2"; shift 2;;
    --derived-data) DERIVED="$2"; shift 2;;
    --out) SORTIE="$2"; shift 2;;
    --work) TRAVAIL="$2"; shift 2;;
    --kit-zip) KIT_ZIP="$2"; shift 2;;
    --csv) CSV="$2"; shift 2;;
    --ecrans) ECRANS="$2"; shift 2;;
    --variantes) VARIANTES="$2"; shift 2;;
    --skip-build) SAUTER_BUILD=1; shift;;
    --garder-captures) GARDER=1; shift;;
    -h|--help) sed -n '2,31p' "$0" | sed 's/^# \{0,1\}//'; exit 0;;
    *) echo "option inconnue : $1" >&2; exit 2;;
  esac
done

etape() { printf '\n== %s ==\n' "$1"; }
echec() { echo "ERREUR : $1" >&2; exit 2; }
debut=$(date +%s)

# Tout xcodebuild passe par la file de builds partagée quand elle existe.
construire() {
  if [ -x "$FILE_DE_BUILD" ]; then
    "$FILE_DE_BUILD" build "${ARBORE_VERIFY_AGENT:-verif}" -- "$@"
  else
    "$@"
  fi
}

# ---------------------------------------------------------------- 1. garde Release
etape "Le jardin factice n'existe qu'en DEBUG"
python3 "$OUTILS_SCRIPT/garde_release.py" "$IOS/ArboreUi" || echec "du code du jardin factice serait compilé en Release"

# ---------------------------------------------------------------- 2. simulateur
etape "Simulateur"
if [ -z "$UDID" ]; then
  UDID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
for appareils in json.load(sys.stdin)['devices'].values():
    for a in appareils:
        if a['name'] == '$NOM_SIMULATEUR':
            print(a['udid']); sys.exit(0)")
  if [ -z "$UDID" ]; then
    SYSTEME=$(xcrun simctl list runtimes available -j | python3 -c "
import json,re,sys
ids=[r['identifier'] for r in json.load(sys.stdin)['runtimes'] if r.get('platform')=='iOS']
cle=lambda i: tuple(int(p) for p in re.search(r'iOS-([0-9-]+)$',i).group(1).split('-'))
print(max(ids,key=cle) if ids else '')")
    [ -n "$SYSTEME" ] || echec "aucun runtime iOS installé"
    UDID=$(xcrun simctl create "$NOM_SIMULATEUR" "$TYPE_APPAREIL" "$SYSTEME") || echec "création du simulateur impossible (iPhone 17 sur $SYSTEME)"
    echo "simulateur créé : $UDID"
  fi
fi
for interdit in $INTERDITS; do
  [ "$UDID" = "$interdit" ] && echec "le simulateur $UDID porte un compte réel : il n'est jamais employé"
done
echo "simulateur : $UDID"
xcrun simctl boot "$UDID" >/dev/null 2>&1
xcrun simctl bootstatus "$UDID" -b >/dev/null 2>&1 || echec "le simulateur ne démarre pas"

rm -rf "$TRAVAIL"
mkdir -p "$TRAVAIL/captures" "$TRAVAIL/journaux" "$SORTIE"

# ---------------------------------------------------------------- 3. build
DESTINATION="platform=iOS Simulator,id=$UDID"
if [ "$SAUTER_BUILD" -eq 0 ]; then
  etape "Build Debug (app et tests d'interface)"
  ( cd "$IOS" && construire xcodebuild build-for-testing \
      -workspace ArboreUi.xcworkspace -scheme "$SCHEMA" -configuration Debug \
      -destination "$DESTINATION" -derivedDataPath "$DERIVED" ) > "$TRAVAIL/journaux/build.log" 2>&1 \
    || { tail -30 "$TRAVAIL/journaux/build.log"; echec "le build a échoué (journal : $TRAVAIL/journaux/build.log)"; }
  echo "build réussi"
fi
APP="$DERIVED/Build/Products/Debug-iphonesimulator/ArboreUi.app"
[ -d "$APP" ] || echec "app introuvable : $APP"

# ---------------------------------------------------------------- 4. outils d'analyse
etape "Outils d'analyse"
CACHE_OUTILS="${ARBORE_VERIFY_OUTILS:-$HOME/Library/Caches/arbore-verify-display}"
mkdir -p "$CACHE_OUTILS"
MESURES="$CACHE_OUTILS/mesures"
if [ ! -x "$MESURES" ] || [ "$OUTILS_SCRIPT/mesures.swift" -nt "$MESURES" ]; then
  swiftc -O "$OUTILS_SCRIPT/mesures.swift" -o "$MESURES" || echec "compilation de mesures.swift impossible"
fi
echo "mesures : $MESURES"

# ---------------------------------------------------------------- 5. premier lancement : manifeste
etape "Jardin factice : écrans disponibles"
xcrun simctl terminate "$UDID" "$PAQUET" >/dev/null 2>&1
xcrun simctl install "$UDID" "$APP" || echec "installation de l'app impossible"
CONTENEUR=$(xcrun simctl get_app_container "$UDID" "$PAQUET" data) || echec "conteneur de l'app introuvable"
rm -rf "$CONTENEUR/tmp/mockgarden"
xcrun simctl launch "$UDID" "$PAQUET" -mockGarden -mockGardenNouveauJournal -mockScreen accueil -AppleLanguages "(fr)" -AppleLocale fr_FR >/dev/null \
  || echec "l'app ne se lance pas avec -mockGarden"
for _ in $(seq 1 40); do [ -s "$CONTENEUR/tmp/mockgarden/ecrans.json" ] && break; sleep 0.5; done
[ -s "$CONTENEUR/tmp/mockgarden/ecrans.json" ] || echec "le jardin factice n'a pas écrit son manifeste : l'app est-elle bien compilée en Debug ?"
sleep 3
xcrun simctl terminate "$UDID" "$PAQUET" >/dev/null 2>&1
cp "$CONTENEUR/tmp/mockgarden/ecrans.json" "$TRAVAIL/manifeste.json"
DISPONIBLES=$(python3 -c "import json;print(','.join(json.load(open('$TRAVAIL/manifeste.json'))['ecrans']))")
if [ -n "$ECRANS" ]; then
  A_CAPTURER=$(python3 -c "
dispo='$DISPONIBLES'.split(','); voulus='$ECRANS'.split(',')
print(','.join(e for e in voulus if e in dispo))")
else
  A_CAPTURER="$DISPONIBLES"
fi
echo "écrans : $A_CAPTURER"
[ -n "$A_CAPTURER" ] || echec "aucun écran à capturer"

# ---------------------------------------------------------------- 6. observation du réseau
# Deuxième preuve, indépendante du journal de l'app : les sockets du processus,
# relevées plusieurs fois par seconde pendant toute la capture.
: > "$TRAVAIL/sockets.txt"
# Témoin : `lsof` doit voir la socket d'un processus qu'on sait en avoir une,
# sans quoi « aucune socket relevée » ne prouverait rien.
PORT_TEMOIN=$(( 20000 + RANDOM % 20000 ))
nc -l 127.0.0.1 "$PORT_TEMOIN" >/dev/null 2>&1 &
TEMOIN=$!
sleep 0.5
if lsof -nP -i -a -p "$TEMOIN" 2>/dev/null | grep -q ":$PORT_TEMOIN"; then
  echo "TEMOIN ok" >> "$TRAVAIL/sockets.txt"
else
  echo "TEMOIN echec" >> "$TRAVAIL/sockets.txt"
fi
kill "$TEMOIN" >/dev/null 2>&1
wait "$TEMOIN" 2>/dev/null
(
  while [ ! -e "$TRAVAIL/fin-observation" ]; do
    # `-c ArboreUi` couvre l'app et le lanceur de tests (ArboreUiUITests-Runner).
    echo "RELEVE $(pgrep -x ArboreUi | wc -l | tr -d ' ')" >> "$TRAVAIL/sockets.txt"
    lsof -nP -i -a -c ArboreUi 2>/dev/null | awk 'NR>1 {print "SOCKET " $0}' >> "$TRAVAIL/sockets.txt"
    sleep 0.25
  done
) &
OBSERVATEUR=$!

restaurer() {
  touch "$TRAVAIL/fin-observation" 2>/dev/null
  kill "$OBSERVATEUR" >/dev/null 2>&1
  xcrun simctl ui "$UDID" appearance light >/dev/null 2>&1
  xcrun simctl ui "$UDID" content_size large >/dev/null 2>&1
  xcrun simctl status_bar "$UDID" clear >/dev/null 2>&1
}
trap restaurer EXIT

# ---------------------------------------------------------------- 7. captures
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 >/dev/null 2>&1
for variante in $(echo "$VARIANTES" | tr ',' ' '); do
  case "$variante" in
    clair-defaut) apparence=light; taille=large;;
    clair-ax3) apparence=light; taille=accessibility-extra-large;;
    sombre-defaut) apparence=dark; taille=large;;
    sombre-ax3) apparence=dark; taille=accessibility-extra-large;;
    *) echec "variante inconnue : $variante";;
  esac
  etape "Captures : $variante"
  xcrun simctl ui "$UDID" appearance "$apparence" || echec "simctl ui appearance a échoué"
  xcrun simctl ui "$UDID" content_size "$taille" || echec "simctl ui content_size a échoué"
  ( cd "$IOS" && \
    TEST_RUNNER_ARBORE_VERIFY_DISPLAY=1 \
    TEST_RUNNER_ARBORE_VERIFY_OUT="$TRAVAIL/captures" \
    TEST_RUNNER_ARBORE_VERIFY_ECRANS="$A_CAPTURER" \
    TEST_RUNNER_ARBORE_VERIFY_VARIANTE="$variante" \
    construire xcodebuild test-without-building \
      -workspace ArboreUi.xcworkspace -scheme "$SCHEMA" -configuration Debug \
      -destination "$DESTINATION" -derivedDataPath "$DERIVED" \
      -parallel-testing-enabled NO \
      -only-testing:ArboreUiUITests/VerificationAffichageUITests ) > "$TRAVAIL/journaux/captures-$variante.log" 2>&1
  code=$?
  # Les lots de résultats ne servent à rien ici et pèsent lourd.
  rm -rf "$DERIVED"/Logs/Test/*.xcresult
  if [ ! -s "$TRAVAIL/captures/$variante/bilan.json" ]; then
    tail -25 "$TRAVAIL/journaux/captures-$variante.log"
    echec "aucune capture pour $variante (xcodebuild a rendu $code)"
  fi
  echo "$(ls "$TRAVAIL/captures/$variante"/*.png 2>/dev/null | wc -l | tr -d ' ') captures"
  "$MESURES" "$TRAVAIL/captures/$variante" || echec "mesures d'image en échec pour $variante"
done
touch "$TRAVAIL/fin-observation"
wait "$OBSERVATEUR" 2>/dev/null

# ---------------------------------------------------------------- 8. bilan réseau
etape "Réseau"
# Le lanceur de tests réinstalle l'app : le conteneur a pu changer.
CONTENEUR=$(xcrun simctl get_app_container "$UDID" "$PAQUET" data) || echec "conteneur de l'app introuvable"
python3 "$OUTILS_SCRIPT/reseau.py" "$CONTENEUR/tmp/mockgarden/reseau.jsonl" "$TRAVAIL/sockets.txt" "$TRAVAIL/reseau.json" \
  || echec "bilan réseau impossible"

# ---------------------------------------------------------------- 9. kit
etape "UI Kit"
if [ -z "$KIT_ZIP" ]; then
  PRINCIPAL="$(cd "$(git -C "$RACINE" rev-parse --git-common-dir 2>/dev/null)/.." 2>/dev/null && pwd)"
  for candidat in "$RACINE/assets-pipeline/Arbore_ui-kit_v0.16.zip" "$PRINCIPAL/assets-pipeline/Arbore_ui-kit_v0.16.zip" "$HOME/Downloads/Arbore_ui-kit_v0.16.zip"; do
    [ -f "$candidat" ] && { KIT_ZIP="$candidat"; break; }
  done
fi
[ -f "$KIT_ZIP" ] || echec "archive du kit introuvable (--kit-zip ou ARBORE_KIT_ZIP)"
VERSION_KIT=$(basename "$KIT_ZIP" .zip | sed -n 's/.*_\(v[0-9][0-9.]*\)$/\1/p')
[ -n "$VERSION_KIT" ] || VERSION_KIT="kit-$(md5 -q "$KIT_ZIP" | cut -c1-8)"
DOSSIER_KIT="/tmp/arbore-kit/$VERSION_KIT"
if [ -z "$(find "$DOSSIER_KIT" -maxdepth 2 -name index.html 2>/dev/null | head -1)" ]; then
  mkdir -p "$DOSSIER_KIT" && unzip -q -o "$KIT_ZIP" -d "$DOSSIER_KIT" || echec "décompression du kit impossible"
fi
INDEX_KIT=$(find "$DOSSIER_KIT" -maxdepth 2 -name index.html | head -1)
[ -n "$INDEX_KIT" ] || echec "index.html introuvable dans le kit décompressé"
echo "kit : $KIT_ZIP → $(dirname "$INDEX_KIT")"

MODULES="${ARBORE_VERIFY_NODE_PATH:-}"
if [ -z "$MODULES" ]; then
  if [ -d "$CACHE_OUTILS/node_modules/playwright" ]; then
    MODULES="$CACHE_OUTILS/node_modules"
  else
    # Un Playwright déjà présent dans le cache de npx fait l'affaire.
    MODULES=$(ls -dt "$HOME"/.npm/_npx/*/node_modules/playwright 2>/dev/null | head -1 | xargs -I{} dirname {} 2>/dev/null)
  fi
fi
if [ -z "$MODULES" ] || [ ! -d "$MODULES/playwright" ]; then
  echo "installation de Playwright dans $CACHE_OUTILS (hors du dépôt)"
  ( cd "$CACHE_OUTILS" && npm install --no-audit --no-fund --silent playwright && npx playwright install chromium-headless-shell ) \
    || echec "installation de Playwright impossible"
  MODULES="$CACHE_OUTILS/node_modules"
fi
NODE_PATH="$MODULES" node "$OUTILS_SCRIPT/kit.cjs" "$(dirname "$INDEX_KIT")" "$TRAVAIL/kit" || echec "capture du kit impossible"

# ---------------------------------------------------------------- 10. symboles SF, rapport
if [ -f "$OUTILS_SCRIPT/symboles_sf.py" ]; then
  etape "Symboles SF restants hors RA"
  python3 "$OUTILS_SCRIPT/symboles_sf.py" "$RACINE" "$MESURES" "$TRAVAIL/symboles-sf.json" "$SORTIE/symboles-sf-restants.md" \
    || echec "inventaire des symboles SF impossible"
fi

etape "Rapport"
python3 "$OUTILS_SCRIPT/rapport.py" "$TRAVAIL" "$SORTIE" "$CSV" "$OUTILS_SCRIPT/exceptions.json"
resultat=$?
[ "$resultat" -le 1 ] || echec "le rapport n'a pas pu être écrit"

[ "$GARDER" -eq 1 ] || rm -rf "$TRAVAIL/captures"
echo
echo "durée : $(( ($(date +%s) - debut) / 60 )) min · rapport : $SORTIE/index.html · résumé : $SORTIE/resume.json"
exit "$resultat"
