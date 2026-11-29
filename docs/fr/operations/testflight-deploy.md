# TestFlight Deploy — Fastlane

Procédure pour déposer une nouvelle build de l'app iOS sur TestFlight et la
distribuer automatiquement au groupe interne « Internal Testers ». Lane
principale : `bundle exec fastlane beta`.

Le pipeline en une commande :

1. Bump `CFBundleVersion` à `latest_testflight + 1`
2. `xcodebuild archive` (export `app-store`)
3. Upload sur App Store Connect via l'API Key
4. Attend la fin du processing Apple (5-30 min)
5. Distribue au groupe « Internal Testers » (pas de Beta App Review)

---

## Setup initial (one-shot)

### 1. Créer l'App Store Connect API Key

Rôle requis : **Admin** sur ArboreTeam dans App Store Connect.

1. Aller sur [App Store Connect → Users and Access → Integrations → App Store Connect API](https://appstoreconnect.apple.com/access/integrations/api).
2. Cliquer sur **« + »** pour générer une nouvelle clé.
3. Nom : `arbore-fastlane-beta`. Access : **App Manager** (suffisant pour upload TestFlight, pas besoin d'Admin).
4. Télécharger le fichier `.p8` (téléchargeable **une seule fois** — perdu = recommencer).
5. Noter le **Key ID** (visible sur la ligne de la clé après création) et l'**Issuer ID** (en haut de la page).

> **Pourquoi cette clé** : elle remplace l'authentification interactive Apple ID + 2FA. Sans elle, fastlane échoue dans 80 % des cas à cause des codes 2FA reçus sur un device tiers.

### 2. Poser `fastlane/AuthKey.json`

Reformater le contenu du `.p8` en JSON :

```bash
cat > fastlane/AuthKey.json << EOF
{
  "key_id": "<Key ID>",
  "issuer_id": "<Issuer ID>",
  "key": "$(cat ~/Downloads/AuthKey_<KeyID>.p8 | awk '{printf "%s\\n", $0}')",
  "in_house": false
}
EOF
chmod 600 fastlane/AuthKey.json
```

Vérifier que le fichier est bien gitignored :

```bash
git check-ignore -v fastlane/AuthKey.json
# → .gitignore:207:fastlane/AuthKey.json   fastlane/AuthKey.json
```

> ⚠️ Si `git check-ignore` ne retourne rien, ne PAS continuer — le fichier serait commit au prochain `git add .`. Le pre-commit hook gitleaks devrait aussi rattraper, mais ne pas s'en remettre.

### 3. Créer le groupe « Internal Testers » sur App Store Connect

1. App Store Connect → ArboreUi → **TestFlight → Internal Testing → « + »**.
2. Group Name : `Internal Testers`.
3. Cocher **« Enable automatic distribution »** — chaque nouvelle build leur sera poussée sans configuration côté Fastfile.
4. Ajouter uniquement les membres actifs autorisés à tester la build et, si
   nécessaire, l'adresse de review interne. La liste doit être maintenue dans
   App Store Connect, pas figée dans ce document.

> Le nom **doit** matcher la constante `INTERNAL_GROUP` dans `fastlane/Fastfile`. S'il change, modifier le Fastfile en conséquence.

### 4. Installer fastlane sur la machine qui déploie

Sur macOS avec Ruby installé via Homebrew, le dossier système des gems
n'est pas writable par défaut. Toujours installer les gems en local au
projet :

```bash
bundle config set --local path 'vendor/bundle'   # one-shot — écrit .bundle/config
bundle install
```

Cela installe la version pinnée dans `Gemfile` dans `vendor/bundle/`
(gitignored). Vérifier ensuite :

```bash
bundle exec fastlane --version
```

> Si `bundle install` échoue avec `Bundler::PermissionError` sur
> `/opt/homebrew/lib/ruby/...`, c'est que le `bundle config set` n'a pas
> été fait. La config est par-projet (dans `.bundle/config`), pas
> globale — chaque clone du repo doit la repasser.

> Alternative sans bundler : `brew install fastlane`. Plus simple mais
> sans pin de version — risque de dériver entre machines.

### 5. Vérifier le code signing Xcode

Ouvrir `ArboreUi.xcworkspace` dans Xcode :

- Target `ArboreUi` → onglet **Signing & Capabilities**
- **Automatically manage signing** activé
- Team : `ArboreTeam (582QH9652J)` (enforced par `.githooks/pre-commit`)

La lane passe `-allowProvisioningUpdates` à `build_app` : avec la signature
automatique activée, Xcode **crée ou renouvelle lui-même le profil pendant
l'archive**. Sans ce drapeau, un profil périmé faisait échouer la lane sur une
erreur de signature après une dizaine de minutes de build — au moment le plus
coûteux, la compilation étant déjà terminée.

Si « Automatically manage signing » est désactivé, en revanche, Xcode n'a rien à
renouveler et `build_app` échouera faute de profil valide.

### 6. Renseigner les infos App Review (pour `upload_metadata` / `sync_beta_info`)

Le dossier **`fastlane/metadata/review_information/` est entièrement gitignoré** (même raison que `fastlane/AuthKey.json` : creds hors du repo). Chaque machine qui pousse les métadonnées doit donc **recréer ces fichiers en local**, sinon `upload_metadata` échoue à l'étape « Uploading app review information » avec :

```
You must provide a value for the attribute 'contactFirstName'/'contactLastName'/'contactEmail'/'contactPhone'
The phone number must be in a valid format. Preface with '+' followed by the country code
```

Fichiers attendus (un par ligne, sans guillemets) :

```bash
cd fastlane/metadata/review_information
printf 'Arbore\n'                 > first_name.txt
printf 'Team\n'                   > last_name.txt
printf 'contact@arbore.app\n'     > email_address.txt
printf '+33XXXXXXXXX\n'           > phone_number.txt   # format international obligatoire (+indicatif)
printf '<email du compte démo>\n' > demo_user.txt
printf '<mot de passe démo>\n'    > demo_password.txt
printf 'Steps pour le reviewer…\n'> notes.txt
```

> Le téléphone (`phone_number.txt`) est aussi explicitement gitignoré (`.gitignore`) — ne jamais le committer.

**Lane `sync_beta_info` (Beta App Review TestFlight)** : elle, ne lit **pas** ces fichiers mais des **variables d'environnement** (jamais en git). Pour pousser le compte démo + contact côté TestFlight :

```bash
ARBORE_DEMO_USER='…' ARBORE_DEMO_PASSWORD='…' ARBORE_REVIEW_PHONE='+33XXXXXXXXX' \
  bundle exec fastlane sync_beta_info
```

(optionnel : `ARBORE_REVIEW_FIRST_NAME` / `ARBORE_REVIEW_LAST_NAME`, défaut « Arbore » / « Team »). Sans ces variables, la lane saute proprement la partie compte démo.

---

## Usage courant

### Déposer une nouvelle build interne

```bash
bundle exec fastlane beta
```

La commande :

- Échoue immédiatement si `fastlane/AuthKey.json` est absent.
- Récupère le dernier `build_number` sur TestFlight.
- Incrémente de 1 et l'écrit dans `ArboreUi.xcodeproj`.
- Archive l'app (~ 3-5 min sur M2/M3).
- Upload sur App Store Connect (~ 30-60 s).
- Attend la fin du processing Apple (5-30 min, peut être plus long si Apple charge la queue).
- Distribue automatiquement au groupe « Internal Testers ».

Total : 10-40 min selon le processing Apple.

### Livrer à la bêta publique

```bash
bundle exec fastlane public_beta \
  fr:fastlane/changelogs/fr.txt \
  en:fastlane/changelogs/en.txt \
  es:fastlane/changelogs/es.txt \
  de:fastlane/changelogs/de.txt
```

Les quatre langues sont **obligatoires**. La lane refuse de démarrer s'il en
manque une, et refuse aussi un chemin qui ne désigne aucun fichier.

Même déroulé que `beta`, avec trois différences qui comptent.

| | `beta` | `public_beta` |
|---|---|---|
| groupe | Internal Testers (3 testeurs) | External Testers (10 testeurs, lien public) |
| revue Apple | aucune | Beta App Review |
| délai avant réception | après le processing | après approbation, de quelques heures à un jour |

La build **n'atteint personne** tant qu'Apple n'a pas approuvé. Ne pas confondre
« livrée » et « reçue » : `current_build` affichera le numéro bien avant que
quiconque puisse l'installer.

### Reprendre une livraison dont la finalisation a échoué

Le transfert du binaire n'est pas la dernière étape d'un envoi : ASC enchaîne
ensuite des étapes de métadonnées — « CHANGE UPLOAD STATE TO COMPLETE », la
description des assets, l'analyse SPI. Quand elles rendent des HTTP 500, la
lane échoue **après** la compilation, l'archive et le transfert. Tout le
travail coûteux est déjà fait, et le réflexe de relancer `public_beta` le
refait pour rien.

D'abord, savoir si Apple a reçu le binaire :

```bash
bundle exec fastlane current_build
```

Ce numéro vient des **envois**, pas des builds : il monte dès qu'un transfert
est enregistré, même resté en `PROCESSING` sans jamais devenir une build. Un
numéro en avance sur ce que montre TestFlight signale exactement ce cas.

Deux suites possibles, et le repère pour choisir : une livraison saine devient
une build visible **une à deux minutes** après son envoi. Au-delà, l'envoi est
en plan.

Quand la build finit par apparaître, la distribuer sans rien reconstruire :

```bash
bundle exec fastlane distribuer build:4 \
  fr:fastlane/changelogs/fr.txt \
  en:fastlane/changelogs/en.txt \
  es:fastlane/changelogs/es.txt \
  de:fastlane/changelogs/de.txt
```

Les quatre langues sont obligatoires, comme pour `public_beta`. La lane exige
une build **déjà traitée** par Apple : sur une build encore en traitement,
pilot échoue sur « Could not find build ».

Quand elle n'apparaît pas, il faut bien relancer `public_beta` — mais en
sachant que le bump repart du dernier envoi connu, l'envoi resté en plan
compris : le numéro de build sautera donc celui qui est perdu.

> Le dépôt a porté deux jeux de fichiers de notes — `fr.txt` et `fr-FR.txt` —
> pendant deux mois. Les livraisons réelles utilisaient les **courts** ; les
> longs gardaient un texte de la 1.0.0, et c'est eux que cette page donnait en
> exemple. Qui copiait la commande livrait des notes périmées. Les longs ont
> été supprimés : il n'y a plus qu'un jeu.

### Les notes de version

Elles vivent dans `fastlane/changelogs/<langue>.txt`, une par langue
desservie : `fr`, `en`, `es`, `de`. Versionnées, donc relues en revue comme le
reste.

> **Le nom du fichier n'est pas la locale App Store.** Le `Fastfile` traduit la
> clé courte en locale ASC (`fr` → `fr-FR`, `en` → `en-US`…) dans sa table
> `LOCALES`. C'est de cette double écriture qu'étaient nés les deux jeux de
> fichiers, et le nommage court — celui qu'on tape — est le seul conservé.

Ni variable d'environnement, ni génération depuis le journal git : un testeur
n'a rien à faire de sujets de commit, et un texte qu'on relit est un texte qu'on
écrit mieux.

#### Les quatre chemins se nomment à la main

`fastlane/changelogs/` est une convention, **pas un défaut**. Aucune lane ne lit
ce dossier toute seule.

C'est le point important. Une lane qui irait y chercher les fichiers publierait
les notes de la version précédente le jour où l'on oublie de les mettre à jour,
sans rien signaler, et le texte resterait lisible par les testeurs jusqu'à la
build suivante. Devoir nommer les quatre fichiers force à les regarder.

Pour la même raison, un chemin qui ne désigne aucun fichier est une **faute**,
jamais un texte littéral : accepter les deux ferait publier
`notes/33-de.txt` à la moindre faute de frappe.

```bash
bundle exec fastlane verifier_notes \
  fr:fastlane/changelogs/fr.txt \
  en:fastlane/changelogs/en.txt \
  es:fastlane/changelogs/es.txt \
  de:fastlane/changelogs/de.txt

bundle exec fastlane notes build:33 \
  fr:fastlane/changelogs/fr.txt \
  en:fastlane/changelogs/en.txt \
  es:fastlane/changelogs/es.txt \
  de:fastlane/changelogs/de.txt
```

Les chemins relatifs se résolvent depuis la **racine du dépôt**, pas depuis
`fastlane/` où fastlane se place au démarrage. Les chemins absolus marchent
aussi.

`public_beta` lance ce contrôle **avant l'archive**. Échouer sur une tournure
après deux minutes et demie de compilation serait une punition gratuite.

#### Ce que le contrôle refuse

- un fichier absent ou vide, dans l'une des quatre langues ;
- plus de 4 000 caractères (la limite d'App Store Connect) ;
- un **tiret long** (`—` ou `–`) : il ne se tape pas au clavier par accident, sa
  présence signe un texte produit ailleurs ;
- une liste de tournures qui reviennent toujours, par langue : « nous sommes
  ravis », « we're excited », « sumérgete », « wir freuen uns », « n'hésitez
  pas », « seamless », « unlock »…

La lane **refuse de livrer** plutôt que de laisser passer. C'est délibéré : une
note mal écrite reste lisible par dix personnes jusqu'à la build suivante, alors
qu'un échec de lane coûte trente secondes.

> La liste de tournures n'est pas une garantie de style. Elle attrape ce qui se
> répète, elle ne remplace pas une relecture. La lane affiche donc la première
> ligne de chaque langue avant d'envoyer.

#### Comment écrire ces notes

Une ligne par changement, au présent, en disant ce qui change pour l'utilisateur
et non ce qui a changé dans le code. « Le catalogue ne se fige plus quand on le
fait défiler vite » plutôt que « optimisation du décodage des vignettes ».

Terminer par ce qu'on veut voir testé en priorité : c'est la seule partie que les
testeurs suivent vraiment.

### Remplir la fiche App Store (textes et captures)

Deux lanes distinctes, qui poussent dans le **brouillon** de la version courante
et ne soumettent jamais rien. Elles lisent la version depuis le projet Xcode :
une version éditable doit donc exister dans ASC (App Store → **+ VERSION**).

```bash
bundle exec fastlane upload_metadata      # description, sous-titre, mots-clés, URLs, notes de version
bundle exec fastlane upload_screenshots   # captures, 4 langues
bundle exec fastlane soumettre            # « Add for Review » sur la version préparée
```

`soumettre` est la dernière marche, et elle ne compile rien : elle contrôle le
brouillon dans ASC puis appelle « Add for Review ». Tout ce qui concerne la
publication publique — App Privacy, captures héritées de la version
précédente, pièges de soumission — vit dans
[`publication-app-store.md`](publication-app-store.md), pas ici.

`upload_metadata` pousse aussi `release_notes.txt`, qui **est** le champ
« What's New in This Version ». Deux pièges :

- ce champ n'existe **pas** pour une première version — ASC ne l'affiche qu'à
  partir de la deuxième ;
- ne pas le confondre avec `fastlane/changelogs/`, qui sont les notes
  **TestFlight**, un circuit séparé.

`upload_screenshots` lit `fastlane/screenshots/<locale>/*.png`. Ce dossier est
**gitignoré** : les captures ne sont pas dans le dépôt, elles se régénèrent
depuis l'outil de design. La lane échoue donc explicitement si une des quatre
locales est vide — sans cette garde, `deliver` passerait sans rien dire et ASC
réutiliserait le français sur les fiches anglaise, espagnole et allemande.

Deux contraintes d'App Store Connect valent d'être connues avant l'upload :

- les fichiers en `1290 × 2796` atterrissent dans le slot **6,9"**, le seul
  requis depuis 2024 ; l'interface ouvre parfois sur le slot 6,5", qui attend
  d'autres dimensions ;
- une capture ne doit porter **aucun canal alpha**, même entièrement opaque :
  c'est la présence du canal qui est contrôlée, pas la transparence.

### Vérifier le dernier build sur TestFlight

```bash
bundle exec fastlane current_build
```

Utile pour confirmer que l'upload précédent a bien été enregistré côté ASC avant d'en lancer un autre.

### Annuler un build en cours

`Ctrl-C` pendant `build_app` : l'archive locale est jetée, rien n'est uploadé. Pendant `upload_to_testflight` : l'upload est interrompu, ASC peut ou non avoir enregistré la build (vérifier dans l'UI ASC). Si une build orpheline traîne dans TestFlight, la supprimer via l'UI ASC.

---

## Dépannage

| Symptôme | Cause probable | Fix |
|---|---|---|
| `Fastlane API key missing` au lancement | `fastlane/AuthKey.json` absent ou mal lu | Repasser sur l'étape 2 du setup |
| `Couldn't find bundle identifier` | `fastlane/Appfile` désynchronisé du projet Xcode | Vérifier `PRODUCT_BUNDLE_IDENTIFIER` dans `ArboreUi.xcodeproj/project.pbxproj` |
| `No provisioning profile found` | Automatic signing désactivé ou Team différent | Réactiver Automatic signing avec `ArboreTeam (582QH9652J)` |
| `Build number 42 already exists` | Race condition avec un autre upload en cours | Attendre la fin du processing, vérifier `current_build`, relancer |
| `App Store Connect timeout` | Processing Apple anormalement long | Vérifier le statut sur [Apple System Status](https://www.apple.com/support/systemstatus/), relancer plus tard |
| `Code signing entitlements` divergent | Capabilities Xcode modifiées sans MAJ ASC | Activer/désactiver la capability dans Xcode, builder à nouveau |
| `Could not set changelog: SSL_connect ... unexpected eof` | Coupure réseau vers Apple **après** l'upload du binaire | N'échoue plus la lane depuis #511 : le binaire est livré et les dSYM sont déjà partis. Le changelog se pose à la main depuis App Store Connect |
| `CHANGE UPLOAD STATE TO COMPLETE` en HTTP 500 (×3) | Panne serveur ASC **après** le transfert du binaire | Le binaire est peut-être monté : `current_build` compte les envois, pas les builds. Si la build apparaît dans TestFlight, reprendre avec `fastlane distribuer build:N` au lieu de tout recompiler |

### L'ordre de la lane, et pourquoi il a changé

`beta` enchaîne : bump → archive → **dSYM vers Sentry** → `upload_to_testflight`.

Les symboles partent **avant** le binaire. Un build ne doit jamais atteindre un
testeur sans de quoi lire ses plantages.

Ce n'était pas le cas avant le 2026-09-10. L'ordre était archive → upload →
changelog → dSYM, et sur le build 31 une coupure SSL vers Apple pendant la pose
du changelog a arrêté la lane **36 minutes après un upload réussi** — donc avant
l'envoi des symboles. Le build était chez les testeurs, ses plantages promis à
des piles illisibles.

Deux garde-fous en découlent :

- **les dSYM d'abord.** Si la livraison échoue ensuite, on aura téléversé les
  symboles d'un build qui n'existe pas : quelques mégaoctets orphelins, sans
  conséquence ;
- **un changelog qui échoue n'échoue plus la lane.** Il est cosmétique. Le
  rattrapage est signalé et la lane continue — mais seulement pour cette
  erreur-là : un échec d'upload du binaire reste fatal, sans quoi la lane
  annoncerait une livraison qui n'a pas eu lieu.

Si l'upload des dSYM échoue malgré tout, la lane le dit fort et continue :
livrer sans symboles vaut mieux que ne pas livrer. Rattrapage :

```bash
export SENTRY_AUTH_TOKEN=$(grep -m1 -E '^\s*token\s*=' .sentryclirc | sed 's/^[^=]*=[[:space:]]*//')
sentry-cli debug-files upload -o epi-apps -p arbore-frontend ./fastlane/builds/
```

Après un échec de lane, **toujours vérifier deux choses séparément** : le build
est-il sur TestFlight (`bundle exec fastlane current_build`), et ses symboles
sont-ils dans Sentry (`Settings → Debug Files`).

### Logs détaillés

```bash
bundle exec fastlane beta --verbose
```

Les rapports Junit sont écrits dans `fastlane/report.xml` (gitignored).

---

## Hors scope (issues séparées si besoin)

- **CI macOS GitHub Actions** qui lance `fastlane beta` sur push de tag : faisable mais demande des minutes Actions macOS (10× plus chères qu'Ubuntu) + un secret pour l'API key. Pas urgent tant que le deploy interne reste manuel.
- **match (fastlane)** pour le code signing multi-machines : nécessite un repo privé séparé pour les certificats chiffrés. À considérer si plusieurs personnes uploadent.
- **CI de la livraison externe** : la lane `public_beta` existe et fait le travail — build, soumission à la Beta App Review, distribution au groupe externe — mais elle se lance à la main. L'automatiser sur un tag demanderait les mêmes minutes macOS que le point précédent. Cette section a annoncé jusqu'au 2026-11-13 qu'« une lane dédiée pourrait l'automatiser ultérieurement », alors que `public_beta` et `distribuer` étaient déjà écrites.

---

## Références

- Issue de mise en place : [#156](https://github.com/ArboreTeam/Arbore/issues/156)
- [Apple — App Store Connect API](https://developer.apple.com/documentation/appstoreconnectapi)
- [Fastlane — `upload_to_testflight`](https://docs.fastlane.tools/actions/upload_to_testflight/)
- [Fastlane — `app_store_connect_api_key`](https://docs.fastlane.tools/actions/app_store_connect_api_key/)
