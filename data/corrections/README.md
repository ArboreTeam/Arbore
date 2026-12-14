# Corrections de textes du catalogue

Ce répertoire porte des corrections **préparées et relues, pas encore
appliquées**. Rien ici n'a été écrit dans une base : les fichiers décrivent ce
qu'il faut changer, `scripts/appliquer-corrections-textes.py` le fait.

Relevé du 2026-12-12 sur les 274 fiches. Les bases `arbore_dev` et `arbore`
portaient ce jour-là les mêmes textes, à la chaîne près, sur les 274 fiches :
l'« avant » relevé en dev vaut donc pour la production.

## Ce qu'il y a ici

| Fichier | Rôle |
|---|---|
| `securite-foyer.tsv` | les 2 textes de « Sécurité du foyer » de la fiche « Cactus », traduits en français |
| `securite-foyer-autres.tsv` | les 235 autres fiches dont ce texte est en anglais. **Liste seule, aucune correction** |
| `tutoiement-fr.tsv` | 4 393 textes français passés au tutoiement, avant → après |
| `tutoiement-fr.reprises.json` | les 128 lignes relues à la main, pour que relancer la préparation ne les perde pas |

Les fichiers `.tsv` de corrections ont tous les mêmes colonnes : `type`, `id`
(celui de la fiche), `plante`, `champ` (le chemin dans le document), `statut`,
`motif`, `avant`, `apres`. Ils s'ouvrent dans un tableur. La langue se lit dans
le champ : `translations.fr.water.amount` est le français de la quantité d'eau.

## En chiffres

| Correction | Lignes | Fiches | Écrites par le script |
|---|---|---|---|
| Sécurité du foyer, « Cactus » | 2 | 1 | 2 |
| Tutoiement, proposé par règle | 4 261 | | 4 261 |
| Tutoiement, relu à la main | 128 | | 128 |
| Tutoiement, laissé « à relire » | 4 | 4 | 0 |
| **Total** | **4 395** | **176**, dont 173 modifiées | **4 391** |

Répartition du tutoiement par page : entretien 1 930, santé 734, soleil 516,
eau 420, terre et pot 327, cycle de vie 294, description 172.

### Comment le tutoiement a été validé

`scripts/tutoyer-catalogue.py` ne conjugue que les verbes qu'il connaît (368
impératifs et 28 formes conjuguées, relevés dans le catalogue) et marque « à relire » tout ce qui sort de
ses règles. Trois relectures ont porté sur son résultat :

1. **par règle** : les 417 couples de verbes produits (« arrosez → arrose »,
   « protégez → protège », « tenez → tiens ») et les 171 tournures distinctes
   autour de « vous », « votre » et « vos » ont été lus un par un ;
2. **par lot** : 300 lignes tirées au hasard parmi les propositions
   automatiques ont été relues en entier par un second relecteur, sans
   erreur relevée ;
3. **à la main** : les 128 lignes que le script avait signalées. 6 ont été
   corrigées (un second verbe coordonné après « tu », « sers-t’en », « ton
   propre basilic »), 122 confirmées telles quelles.

### Ce qui reste « à relire », et pourquoi

4 descriptions sont **coupées au milieu d'une phrase** en base (elles
finissent sur « … Euphorbia ou Opuntia : vous »). Une phrase tronquée ne se
tutoie pas, elle se réécrit : le script ne les écrit pas.

### Ce qui a été écarté

59 textes vouvoyés ne sont pas dans le fichier : ce sont des descriptions
reprises telles quelles d'un texte commercial d'enseigne, marque comprise. Les
tutoyer laisserait le problème entier. Elles sont à réécrire, c'est un autre
travail.

## Ce que ces corrections ne touchent pas

- **Le verdict de toxicité.** `value` reste la valeur close qu'il était
  (`irritant` pour les deux publics de « Cactus »), `flags` n'est pas lu, la
  source et la date de consultation restent dans leur langue d'origine. Le
  script refuse tout fichier qui viserait autre chose qu'un texte (#778, #781).
- **L'anglais, l'espagnol et l'allemand.** Voir « Constats » plus bas.

## Appliquer : dev, puis prod

Prérequis : `pip install pymongo`, et l'URI dans l'environnement. Elle ne passe
jamais par la ligne de commande.

```sh
export MONGODB_URI="…"   # la même pour les deux bases : seul --base change
C="--corrections data/corrections/securite-foyer.tsv --corrections data/corrections/tutoiement-fr.tsv"

# 1. Simulation sur dev. Rien n'est écrit sans --appliquer.
python3 scripts/appliquer-corrections-textes.py $C --base arbore_dev

# 2. Écriture sur dev, avec le journal de ce qui a été écrit.
python3 scripts/appliquer-corrections-textes.py $C --base arbore_dev --appliquer --journal ecrit-dev.tsv

# 3. Vérifier dans l'app, schéma « ArboreUi Dev » : la fiche « Cactus »,
#    « Sécurité du foyer », et les pages du guide de deux ou trois plantes.

# 4. Même séquence sur la production.
python3 scripts/appliquer-corrections-textes.py $C --base arbore
python3 scripts/appliquer-corrections-textes.py $C --base arbore --appliquer --journal ecrit-prod.tsv
```

La simulation doit annoncer **4 391 lignes « à écrire »**, 4 « en attente », et
zéro « divergente » ou « introuvable ». Tout autre compte veut dire que la base
a bougé depuis le relevé : lire les lignes nommées avant d'aller plus loin.

Le script est rejouable : une ligne déjà écrite est comptée « déjà appliquée »
et laissée en paix. Pour revenir en arrière, la même commande avec
`--inverser` remet l'« avant » partout où la base porte l'« après ».

Aucun redéploiement n'est nécessaire, le backend lit la base à chaque appel.
L'application garde le catalogue en cache : relancer l'app pour voir le
changement.

## Refaire la préparation

Si le catalogue a changé, repartir d'un export frais (la réponse de
`GET /plants`) :

```sh
python3 scripts/tutoyer-catalogue.py --catalogue export.json \
    --reprises data/corrections/tutoiement-fr.reprises.json \
    --exclure '<motif des textes à écarter>' \
    --out data/corrections/tutoiement-fr.tsv
```

Une reprise dont le texte d'origine a changé est signalée et n'est plus
appliquée : elle est à relire.

## Constats, sans correction ici

- **« Sécurité du foyer » est en anglais sur 236 fiches, pas sur une.** 448 des
  542 textes sont en anglais, et 84 des 94 textes français sont sans accents.
  La raison est structurelle : `botanicalProfile.petToxicity.detail` est **une
  seule chaîne, sans langue**, alors que tout le reste de la fiche vit sous
  `translations.<langue>`. Traduire « Cactus » en français le rend français
  pour tout le monde, y compris pour qui lit l'app en anglais. Le correctif
  durable est de donner une langue à ce champ, côté backend et côté app.
- **L'allemand vouvoie aussi.** 3 630 textes allemands sur 18 268 emploient
  « Sie / Ihre », sur 219 fiches, alors que l'interface allemande de l'app
  tutoie (« Gieße », « Gib ihr »). Aucune forme en « du » dans le catalogue.
- **L'espagnol tutoie ou reste impersonnel**, à 25 textes près (« usted »,
  « su planta », sur 21 fiches).
- **Le français n'était pas homogène** : 4 452 textes au « vous », 262 déjà au
  « tu », le reste à l'infinitif.
- 38 textes français portent encore un tiret cadratin, 3 fiches répètent un
  même parasite dans deux listes de la page santé, et la description servie à
  la racine diffère de `translations.fr.description` sur 107 fiches.
