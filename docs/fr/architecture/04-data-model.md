# Modèle de données — MongoDB

Cette vue décrit le schéma des collections MongoDB utilisées par Arbore. Le backend Go est le **seul** consommateur direct de cette base ; l'application iOS et le front web passent obligatoirement par l'API REST.

Le schéma est volontairement **dénormalisé** sur certains aspects (traductions de plantes embarquées, plantes placées embarquées dans le jardin) afin de réduire le nombre d'aller-retours Mongo lors des appels API. Aucune contrainte d'intégrité référentielle n'est appliquée par Mongo : la cohérence est assurée applicativement par le backend.

Il existe **quatre collections** : `users`, `plants`, `gardens`, `consents`. Deux bases physiques sont sélectionnées par requête (`arbore` en prod, `arbore_test` en test) selon le sélecteur posé par la clé API.

## Diagramme ER

```mermaid
erDiagram
    USERS ||--o{ GARDENS  : "possède"
    USERS ||--o{ CONSENTS : "fournit"
    PLANTS ||--o{ PLACED_PLANTS : "instancié dans"
    GARDENS ||--|{ PLACED_PLANTS : "contient (embedded)"
    PLANTS ||--o| PLANT_FLAGS : "qualifié par (embedded)"
    GARDENS ||--o| MEASUREMENTS : "mesuré par (embedded)"
    GARDENS ||--o| GARDEN_LOCATION : "localisé approximativement par (embedded)"
    GARDENS ||--o| LIGHT_EXPOSURE : "orienté vers la lumière par (embedded)"

    USERS {
        string uid PK "Firebase UID"
        string email
        string name
        string createdAt "ISO 8601"
        string photoData "base64 optionnel"
        string photoContentType
        bool   banned
        string role "guest | member | admin"
        string tier "free | premium"
        string tierSource "none | appstore | grant"
        date   tierExpiresAt "fin de période payée"
        object householdSafety "préférences foyer optionnelles"
        bytes  appleRefreshTokenEncrypted "AES-GCM, jamais sérialisé"
    }

    PLANTS {
        ObjectID _id PK
        string name
        string type
        array  imageURLs
        string description
        string modelURL "fichier USDZ"
        map    translations "fr/en/es/de"
        bool   generated "modèle 3D généré (IA)"
        string upAxis "Y ou Z"
        bool   hasHeavy "variante USDZ haute définition"
        float  heightMeters "hauteur reelle depuis la terre"
        bool   potless "maillage sans son pot"
        object potBase "socle où poser le pot"
        object flags "PlantFlags embedded"
        string source "libellé de provenance optionnel"
        string sourceUrl "URL d'origine optionnelle"
    }

    PLANT_FLAGS {
        bool toxicToPets
        bool toxicToChildren
        bool easyCare
        bool shadeTolerant
        bool fullSunTolerant
        bool droughtTolerant
        bool humidityLoving
        bool flowering
        bool climbing
        bool trailing
        bool compact
        bool airPurifying
    }

    GARDENS {
        ObjectID _id PK
        string uid FK "uid de USERS"
        string name
        object wizard "GardenWizardData embedded"
        array  plants "PLACED_PLANTS embedded"
        object measurements "GardenMeasurements embedded"
        string thumbnailKey
        date   createdAt
        date   updatedAt
    }

    PLACED_PLANTS {
        ObjectID plantId FK "vers PLANTS"
        float x
        float y
        float z
        string note
    }

    MEASUREMENTS {
        array boundaryPoints "polygone [[x,z], ...]"
        float area
        float perimeter
    }

    GARDEN_LOCATION {
        string city "optionnel pour deviceApproximate"
        float latitude "arrondie à 2 décimales"
        float longitude "arrondie à 2 décimales"
        string source "deviceApproximate ou manualCity"
    }

    LIGHT_EXPOSURE {
        float directionX "direction horizontale normalisée AR"
        float directionY "toujours 0"
        float directionZ "direction horizontale normalisée AR"
        float magneticYawRadians "optionnel"
        float ambientIntensity "lux estimés ARKit, optionnel"
    }

    CONSENTS {
        ObjectID _id PK
        string uid FK "uid de USERS"
        string consentType "terms · privacy · marketing · etc"
        string version
        bool   granted
        date   timestamp
        string ipAddress
        string userAgent
    }
```

## Collections

### `users`

Document représentant un utilisateur authentifié. La clé fonctionnelle est `uid` (UID Firebase), pas l'`_id` Mongo.

| Champ | Type | Notes |
|---|---|---|
| `uid` | string | UID Firebase. Clé fonctionnelle de tous les filtres `bson.M{"uid": ...}`. |
| `email` | string | Email fourni par Firebase Auth. |
| `name` | string | Nom affiché. Éditable via `PATCH /users/me` (#138). |
| `createdAt` | string | Date d'inscription au format ISO 8601 (stockée en **string**, pas en date BSON). |
| `photoData` | string (optionnel) | Photo de profil en base64. Source de vérité. |
| `photoContentType` | string (optionnel) | MIME type associé. |
| `banned` | bool | Flag de modération vérifié par le middleware Firebase à chaque requête. |
| `role` | string (optionnel) | `guest` \| `member` \| `admin` (`owner` et `support` réservés, non implémentés). **Défaut `member`** : un champ absent — tous les documents antérieurs à #377 — se normalise à la lecture, aucun backfill n'est nécessaire. N'est **jamais** alimenté depuis un binding client (#377). |
| `tier` | string (optionnel) | `free` \| `premium`. Défaut `free`. Axe **distinct** du rôle : les fusionner produirait un produit cartésien dès qu'un administrateur est aussi abonné. |
| `tierSource` | string (optionnel) | `none` \| `appstore` \| `grant` — provenance de l'abonnement, conservée pour l'audit : un `premium` doit toujours être explicable. |
| `tierExpiresAt` | date (optionnel) | Fin de période payée. Vérifiée **à la lecture** (`NormalizeTier`) : sans cela un abonnement échu resterait `premium` jusqu'au passage d'un job externe. |
| `householdSafety` | object (optionnel) | Préférences durables `avoidPetToxicity` et `avoidChildToxicity`, modifiables avec le nom via `PATCH /users/me`. Elles sont appliquées automatiquement aux nouveaux jardins. |
| `appleRefreshTokenEncrypted` | bytes (optionnel) | Refresh token Apple chiffré **AES-256-GCM**. `json:"-"` — **jamais** sérialisé vers les clients ; `nil` si l'utilisateur n'a jamais utilisé Sign in with Apple. Écrit par `linkAppleAccount`, lu par `deleteUser` pour la révocation (#210). |

### `plants`

Document du catalogue de plantes. Chaque plante embarque ses traductions multilingues afin qu'un seul `findOne` rapatrie toutes les informations.

| Champ | Type | Notes |
|---|---|---|
| `_id` | ObjectID | Clé primaire. Référencée par `PlacedPlant.plantId`. |
| `name` | string | Nom canonique. |
| `type` | string | Famille / type botanique. |
| `imageURLs` | array<string> | Depuis #527, **nos propres rendus studio** : `https://api.arbore.app/models/thumbnails/<id>.png?v=<version>`. Une seule entrée par fiche. |
| `description` | string | Description en français (servie par défaut). |
| `modelURL` | string | Nom de fichier USDZ servi par `GET /models/:filename`. |
| `translations` | map<lang, LanguageData> | Sous-document par langue (`fr`, `en`, `es`, `de`). |
| `display` | map<clé, map<lang, string>> (optionnel) | Textes courts d'affichage, `display.<clé>.<langue>`. Ajouté en base, jamais servi tel quel (voir ci-dessous). |
| `generated` | bool (optionnel) | `true` si le modèle 3D est généré par IA (badge BETA, #84). |
| `upAxis` | string (optionnel) | `"Y"` ou `"Z"` — rotation appliquée au chargement (#89). |
| `hasHeavy` | bool (optionnel) | `true` si une variante USDZ **haute définition** existe (servie via `?lod=heavy`). Pilote le swap LOD en AR — cf. [`../3d-lod-architecture.md`](../3d-lod-architecture.md). |
| `heightMeters` | float (optionnel) | Hauteur réelle de l'exemplaire, **mesurée depuis la terre** et non depuis le bas du pot : le pot change, la plante non. Son absence fait retomber le client sur sa constante de 0,5 m (`autoScaleTargetHeightMeters`), qui met toute plante à la même taille. |
| `versions` | `AssetVersions` (optionnel) | Empreintes du contenu des fichiers servis. Pilotent l'invalidation du cache de l'appareil ; leur absence laisse le client sur son comportement actuel. |
| `potless` | bool (optionnel) | `true` si le maillage **ne contient pas son pot** (sortie recoupée de l'atelier 3D). Absent ou `false` = pot inclus, comportement historique. |
| `potBase` | `PotBase` (optionnel) | Socle mesuré par l'atelier : centre, rayon, hauteur de la lèvre, en unités du modèle. Sans lui, aucun pot n'est servi. |
| `flags` | `PlantFlags` (optionnel) | Drapeaux legacy encore utilisés pour les filtres visuels et comme indice faible. Ils ne certifient plus seuls une compatibilité. |
| `botanicalProfile` | `PlantBotanicalProfile` (optionnel) | Contraintes horticoles canoniques, structurées et sourcées champ par champ. Son absence force le verdict « Probablement compatible » ou « Non adaptée », jamais « Adaptée ». |
| `source` | string (optionnel) | Libellé de provenance optionnel (catalogue curé vs entrées legacy/beta). |
| `sourceUrl` | string (optionnel) | URL d'origine optionnelle, conservée pour mise à jour ultérieure. |

##### Pourquoi les photos sont les nôtres

Les fiches portaient auparavant des liens directs vers des **CDN tiers** : 97
vers celui d'un distributeur horticole, 25 vers Unsplash. L'app ne copiait
rien : chaque appareil allait les chercher lui-même, et ces tiers voyaient
l'adresse IP de l'utilisateur, l'heure et les fiches consultées — un flux que la
politique de confidentialité ne mentionnait pas.

Les conditions d'utilisation du distributeur interdisent par ailleurs
explicitement la reproduction (articles L.122-4 et L.335-3 du Code de la
propriété intellectuelle), et une partie de ses visuels vient de banques
d'images qui les lui licencient. Héberger une copie était donc exclu.

Nos rendus studio règlent les trois points d'un coup : aucun appel tiers, aucun
droit d'autrui, et l'utilisateur voit exactement ce qu'il placera en réalité
augmentée. Ce sont les mêmes fichiers que ceux servis aux cartes du catalogue,
donc une seule entrée de cache par plante.

> ℹ️ **Le chemin de génération n'existe plus.** `generateAndInsertPlant` et son
> enrichissement Unsplash sont partis avec le microservice AiGenerator, déposé le
> 2026-09-20 (#558). Plus aucune URL tierce n'entre donc dans le catalogue, et
> #526 s'est refermée d'elle-même.

Le sous-document `translations[lang]` (type `LanguageData`) regroupe :

```
LanguageData {
  description, plantType,
  sun: {lightType, durationPerDay, orientation, windowDistance, recommendedRooms, tips},
  water: {frequency, amount, method, humidity, signsLack, signsExcess, recommendedWater},
  soilAndPot: {substrate, drainage, potSize, repotFrequency, repotSigns},
  health: {commonProblems, symptomsAndCauses, pests, treatments, prevention},
  lifeCycle: {growth, flowering, dormancy, fertilizer, pruning},
  care: {difficulty, weekly, monthly, yearly, extraTips}
}
```

Les 123 fiches portent les **quatre langues** depuis #513 et #514. Avant cela,
97 d'entre elles n'avaient que `fr` et `en`, et un lecteur hispanophone ou
germanophone voyait de l'anglais par le repli
`langue → en → n'importe laquelle`.

##### `care.difficulty` n'est pas de la prose

Ce champ est lu **par mots-clés**, pas affiché tel quel : `Plant.careDifficulty(locale:)`
le compare à une liste figée, et c'est de lui que dépend le filtre par difficulté
du catalogue. Le binaire livré aux testeurs porte sa propre copie de cette liste,
donc l'élargir côté code n'aide pas les installations déjà déployées.

Les seuls libellés reconnus, à écrire tels quels :

| niveau | `fr` | `en` | `es` | `de` |
|---|---|---|---|---|
| facile | Facile | Easy | Fácil | Einfach |
| intermédiaire | Intermédiaire | Moderate | Intermedio | Mittel |
| exigeant | Exigeant | Hard | Difícil | Anspruchsvoll |

⚠️ « Difficult » et « Demanding » ne sont **pas** reconnus, d'où « Hard » en
anglais. Les scripts d'écriture réimposent donc ces valeurs depuis l'anglais au
lieu de les confier au traducteur, humain ou machine (#485, #512).

##### Une traduction partielle fait disparaître la plante

`description` et `plantType` sont **non optionnels** côté app. Écrire une langue
sans ces deux champs ne dégrade pas l'affichage : la fiche devient indécodable et
la plante disparaît du catalogue, **dans toutes les langues**, y compris celles
qui allaient bien.

Deux protections, à deux niveaux :

- les scripts d'écriture (`scripts/translate-plant-catalog.py`,
  `scripts/apply-translation-memory.py`) vérifient la complétude de chaque fiche
  avant d'écrire, et n'écrasent jamais une langue existante ;
- depuis #515, `Plant.init(from:)` décode `translations` **langue par langue** :
  une langue illisible ne coûte que cette langue, le lecteur retombe sur `en`.

Le garde-fou du modèle existe parce que la discipline des scripts ne protège de
rien dès qu'un `$set` est tapé à la main dans `mongosh`.

#### Bloc `display` : textes courts d'affichage

Les textes longs de `translations` servent à l'assistant, aux recommandations et aux pages détaillées. Les tuiles et les en-têtes de l'app ont besoin de valeurs courtes : elles vivent à part, dans `display`, et les textes longs restent intacts.

```json
"display": {
  "waterFrequency": { "fr": "Presque tous les jours", "en": "Almost daily", "es": "Casi a diario", "de": "Fast täglich" }
}
```

- Chaque clé est un champ affiché, en camelCase **sans point ni `$`** (un point serait lu comme un séparateur de chemin par un `$set`). Chaque valeur est un objet `{fr, en, es, de}` de chaînes non vides.
- Une fiche peut ne porter qu'un sous-ensemble : une clé absente, ou une langue absente d'une clé, est normale.
- Les clés, le chemin du texte long dont chacune est le court, la longueur maximale et le nombre de lignes sont dans un seul fichier, `ArboreUi/ArboreUi/Config/display-limits.json`, embarqué dans l'app et lu aussi par le générateur de données.
- Le serveur lit le bloc (`Plant.Display`, `json:"-"`) mais ne le sert jamais brut. `GET /plants` et `GET /plants/:id` acceptent `?lang=fr|en|es|de` et renvoient alors `display` : un objet `{clé: texte}` pour cette langue seulement. Sans `lang`, aucune clé `display` : les anciens clients reçoivent ce qu'ils recevaient. Une clé dont le court manque dans la langue n'est pas émise, et le court d'une autre langue n'est jamais servi. Un `lang` hors des quatre valeurs donne 400 (`INVALID_LANG`). Le chemin de repli sans pots passe par la même composition. Il n'y a pas de cache serveur de ces réponses ; la langue est dans l'URL, donc un cache intermédiaire la distingue.
- Repli côté app, dans l'ordre : le court de la langue de l'app, puis le texte long tronqué (fin de la première phrase si elle tient dans la limite, sinon dernière frontière de mot, avec « … »), puis la chaîne « non renseigné ». Un changement de langue dans les réglages recharge la fiche.

#### Sous-document `PlantBotanicalProfile`

Le moteur environnemental utilise en priorité ce sous-document. Il contient : environnements intérieur/extérieur, température minimale, heures de soleil direct, humidité intérieure, intervalle d'arrosage, drainage, hauteur et largeur adultes, volume et profondeur minimaux du pot, tolérance au vent, à la sécheresse et aux embruns, toxicité animaux/enfants et version du schéma.

Chaque valeur est un `PlantFact<T>` (`value` + `evidence`) ou un `PlantRangeFact` (`minimum`, `maximum`, `unit`, `evidence`). `evidence` conserve `sourceName`, `sourceURL`, `reviewedAt` et `reliability`. Pour permettre le verdict **Adaptée**, la donnée utilisée doit posséder une source, une date de revue et une fiabilité `high`. Une valeur absente ou insuffisamment sourcée reste explicitement à confirmer.

Les contraintes critiques — intérieur/extérieur, rusticité, lumière directement incompatible, toxicité demandée, volume du pot et dimensions disponibles — sont évaluées avant le classement esthétique. Un conflit connu produit **Non adaptée**. Sans conflit mais avec une donnée critique inconnue, le verdict maximal est **Probablement compatible**.

#### Traits descriptifs, en valeurs closes (#792)

Le profil portait des **exigences de culture** ; il porte désormais aussi ce
qu'une plante **est**. Ces champs remplacent sept fonctions iOS qui les
déduisaient de la **description traduite** — une même plante pouvait donc être
`large` en français et `unknown` en allemand, selon la formulation du
traducteur.

| Champ | Forme | Vocabulaire |
|---|---|---|
| `size` | `PlantTraitFact` | `small` · `medium` · `large` · `unknown` |
| `kinds` | `PlantStringListFact` | 15 valeurs, de `greenPlant` à `conifer` |
| `goals` | `PlantStringListFact` | 9 valeurs, de `addColor` à `focalPoint` |
| `colors` | `PlantStringListFact` | **11 valeurs** — les neuf d'origine plus `silver` et `brown` |
| `placement` | `PlantStringListFact` | `floor` · `wall` · `ceiling` |
| `flowering` · `easyCare` · `compact` · `climbing` · `trailing` · `humidityLoving` · `airPurifying` | `PlantTraitFact` | `yes` · `no` · `unknown` |

Trois règles gouvernent leur lecture, et chacune a été violée avant #792 :

- **Le décodage tombe vers le plancher.** Une valeur hors vocabulaire devient
  `unknown`, jamais une valeur affirmative. Le plancher d'un tri-état est
  `unknown` et **jamais `no`** : un `no` est une affirmation, un champ vide est
  un silence.
- **Une liste absente et une liste vide ne sont pas la même chose.** Absente =
  on n'a pas cherché. Vide et présente = on a cherché, rien ne s'applique. Les
  éléments hors vocabulaire sont écartés **et conservés** à part, sinon une
  liste intégralement invalide se lirait comme une vacuité affirmée.
- **Un fait présent décide, même quand il dit `unknown`.** Le repli par drapeau
  ne s'applique qu'en l'absence du fait, et seul le `true` du drapeau informe.
  Avant #792, un `unknown` retombait sur un drapeau levé par prudence et
  devenait un conflit : 199 axes concernés, **108 plantes masquées à tort** du
  catalogue.

`silver` et `brown` ont été ajoutés après le premier remplissage, qui a mesuré
ce que leur absence coûtait : les bases horticoles traitent `Gray/Silver` et
`Brown/Copper` comme des couleurs de feuille de plein droit, et **78 fiches**
étaient mal décrites sans elles. `Olea europaea` est donnée `Gray/Silver;
Green` — la ramener à `green` perdait ce qui fait qu'un olivier ressemble à un
olivier — et `Salvia yangii` porte `Gray/Silver` comme **seule** couleur de
feuille, donc aucune valeur n'était disponible pour son feuillage.

`dark` est réservé au presque-noir ; un feuillage pourpre sombre relève de
`purple`. Aucune fiche ne le porte aujourd'hui.

**Les faits de liste portent un `detail`.** `PlantStringListFact` ne l'avait
pas, quand `PlantStringFact` et `PlantToxicityFact` l'ont : une clé `detail`
posée sur une liste était donc silencieusement perdue. Sur les couleurs, ce
champ dit le **niveau taxonomique** atteint — la source a fiché le cultivar, ou
seulement l'espèce. La distinction compte : *Photinia × fraseri* n'est pas
rouge, 'Red Robin' l'est. 800 fiches la portent.

`schemaVersion` passe à **2**. Aucun lecteur ne l'exploite aujourd'hui — ni
iOS, ni le web — et aucun écrivain ne le pose : la valeur est déclarative,
elle permet de savoir qu'on lit la forme antérieure aux traits.

#### Sous-document legacy `PlantFlags`

Douze booléens historiques. Ils restent utiles pour la recherche et les filtres d'apparence. Une toxicité `true` peut encore déclencher une exclusion de précaution, mais une valeur `false` ne prouve pas que la plante est sûre car l'ancien schéma confondait « faux » et « non recherché ».

| Drapeau | Signification |
|---|---|
| `toxicToPets` | Toxique pour les animaux. |
| `toxicToChildren` | Toxique pour les enfants. |
| `easyCare` | Entretien facile. |
| `shadeTolerant` | Tolère l'ombre. |
| `fullSunTolerant` | Tolère le plein soleil. |
| `droughtTolerant` | Tolère la sécheresse. |
| `humidityLoving` | Aime l'humidité. |
| `flowering` | Plante à fleurs. |
| `climbing` | Grimpante. |
| `trailing` | Retombante. |
| `compact` | Format compact. |
| `airPurifying` | Dépolluante. |

#### Sous-document `AssetVersions`

Empreinte du contenu de chaque fichier servi pour la fiche : les huit premiers
caractères hexadécimaux de son SHA-256. Elle pilote l'invalidation du cache de
l'appareil (#294).

| Champ | Type | Rôle |
|---|---|---|
| `model` | string (optionnel) | USDZ light. |
| `modelHeavy` | string (optionnel) | USDZ heavy, servi via `?lod=heavy`. |
| `thumbnail` | string (optionnel) | Vignette PNG. |
| `thumbnailModel` | string (optionnel) | **Provenance** de la vignette : la version du MODÈLE dont elle est issue. |

Un champ par fichier, parce que ce sont des fichiers distincts : remplacer le
light ne doit pas faire retélécharger le heavy, qui pèse dix fois plus. Un champ
absent signifie « empreinte non calculée » — le client retombe alors sur son
comportement d'avant et ne perd pas son cache.

##### `thumbnailModel` n'est pas une empreinte de fichier

C'est le seul des quatre à ne pas résumer un fichier servi : il dit **de quoi**
la vignette a été rendue. Il répond à « faut-il la refaire ? » — oui dès qu'il
diffère de `model`.

Il est **déclaré par le job de rendu**, pas calculé par le serveur, qui n'a pas
rendu l'image ; `EmpreinteValide` contrôle donc sa forme avant de l'écrire.

**Vide signifie « provenance inconnue », donc à refaire.** C'est l'état de
toute vignette publiée avant #694, et de toute vignette republiée sans
déclaration — auquel cas le serveur **retire** le champ au lieu de conserver
une valeur devenue fausse. Traiter « je ne sais pas » comme « sans doute à
jour » exclurait ces plantes des passes incrémentales définitivement, et le
défaut serait invisible : l'image s'afficherait normalement.

> ⚠️ **Il ne suit que le modèle, pas le moteur.** Un correctif de `rendre.py`
> ne marque donc rien comme périmé, et impose une passe complète. Mesuré le
> 2026-11-02 : les 123 vignettes d'une passe ont gardé un défaut de rendu que
> la régénération incrémentale n'a pas vu. Suivi sur #694.

##### Pourquoi une empreinte par fichier et non un compteur global

Le cache iOS des modèles est indexé par **nom de fichier**, dans
`Documents/Models/`, que la mise à jour d'une app ne vide pas. Un fichier
réécrit sous le même nom n'atteint donc aucun appareil l'ayant déjà téléchargé :
c'est #292, où les testeurs ont gardé des modèles gris jusqu'à réinstallation.

La solution apparente — une constante de version dans le binaire — est déjà en
place pour les vignettes, et #524 a mesuré ce qu'elle coûte. Elle est
**globale** : la changer invalide tout le catalogue chez tout le monde pour
corriger un seul fichier, soit 440 Mo en light. Et elle est **compilée** : la
changer n'atteint personne sans une nouvelle livraison TestFlight, donc réparer
un fichier côté serveur reste invisible.

L'empreinte du contenu n'a aucun de ces deux défauts. Elle change quand les
octets changent, jamais autrement, personne n'a à penser à l'incrémenter, et
elle voyage avec la fiche — que le client lit déjà.

Le GET conditionnel, l'autre piste de #294, est disponible côté serveur sans
rien ajouter : `serveStorageObject` finit par `http.ServeContent`, qui émet
`Last-Modified` et honore `If-Modified-Since`. Mais il coûte une requête par
fichier et par contrôle, là où l'empreinte arrive avec le catalogue.

#### Sous-document `PotBase`

Le socle mesuré par l'atelier 3D, sur lequel le pot vient se poser. Toutes les
valeurs sont en **unités du modèle de la plante**, pas en centimètres : le
maillage n'est pas à l'échelle réelle.

| Champ | Type | Rôle |
|---|---|---|
| `x`, `y`, `z` | float | Centre du socle ; `y` est la hauteur de la lèvre, où s'aligne le haut du pot. |
| `radius` | float | Rayon du socle. C'est lui qui donne l'échelle du pot. |
| `groundY` | float (optionnel) | Ligne de terre, pour l'anti-clipping du feuillage retombant (#185). Rarement mesuré à ce jour. |
| `plantHeight` | float (optionnel) | Hauteur du végétal seul. |

### `pots`

Bibliothèque de pots, **libre** : un pot va sous n'importe quelle plante. Aucune
compatibilité par plante n'est enregistrée, faute d'élément qui la justifie
(question ouverte de #623).

| Champ | Type | Rôle |
|---|---|---|
| `_id` | ObjectID | Identifiant servi tel quel au client. |
| `name` | string | Libellé. |
| `modelURL` | string | Nom de fichier USDZ, servi par `GET /models/:filename` comme ceux des plantes. |
| `rimRadius` | float | Rayon du rebord, en unités du modèle **du pot**. |
| `height` | float | Hauteur du pot. |
| `default` | bool | Pot servi quand le client n'en demande aucun. |
| `version` | string (optionnel) | Empreinte du contenu de son USDZ, même règle que `AssetVersions`. |

##### Comment plante et pot se composent, et où le calcul se fait

Une plante `potless` ne peut pas s'afficher seule. `GET /plants/:id` sert donc,
dans la même charge, un champ `pot` — celui que `?pot=<id>` demande, sinon le
pot par défaut. Un appel séparé serait toujours en série derrière celui de la
plante, puisque le client ne sait qu'après coup qu'il lui faut un pot.

La pose, elle, **n'est pas servie** : le pot est mis à l'échelle
`potBase.radius / pot.rimRadius`, centré sur le socle, sa lèvre alignée sur
`potBase.y`. Le client a les deux valeurs et fait la division.

Ce partage n'est pas arbitraire. Changer de pot ne repasse jamais par le
serveur : le socle est une mesure de la plante, indépendante du pot, et la
bibliothèque se charge une fois puis se garde. L'aperçu du sélecteur est donc
instantané et un jardin se rouvre hors ligne. Resservir la fiche entière —
traductions, profil botanique, images — pour une division serait du gaspillage,
et poser la règle des deux côtés la ferait diverger.

Le serveur garde une seule responsabilité de calcul : **refuser** de servir un
pot quand la pose n'a pas de sens — socle absent, rayon ou rebord nul. Une
plante visiblement nue se répare ; un pot posé au hasard passe pour un bug d'AR.

##### Pourquoi le modèle recoupé change de nom de fichier

Le modèle sans pot ne remplace pas l'ancien : il se dépose à côté, suffixé
`_potless`. Le cache iOS est indexé par **nom de fichier** et `Documents/Models/`
survit aux mises à jour (#294) — réécrire un fichier sous le même nom
n'atteindrait aucun appareil l'ayant déjà téléchargé. Et `GardenLocalStore`
persiste `modelURLString` dans chaque jardin enregistré : l'ancien fichier doit
rester servi, sinon les jardins déjà créés cassent.

### `gardens`

Document représentant un jardin créé par un utilisateur. Les plantes placées sont **embedded** — la lecture d'un jardin entier ne coûte qu'un `findOne`.

| Champ | Type | Notes |
|---|---|---|
| `_id` | ObjectID | Clé primaire. |
| `uid` | string | UID propriétaire (FK logique vers `users.uid`). Posé côté serveur depuis le token, filtré dans tous les CRUD. |
| `name` | string | Nom affiché. |
| `wizard` | `GardenWizardData` | Choix du wizard, méthode de scan, capture d'exposition optionnelle, localisation approximative, réponses conditionnelles et fiche d'espace optionnelle. |
| `plants` | array<`PlacedPlant`> | Plantes placées (voir ci-dessous). |
| `measurements` | `GardenMeasurements` (optionnel) | Géométrie de la pièce/jardin tracée en AR : `boundaryPoints` (polygone), `area`, `perimeter`. Acceptée en création et en mise à jour. |
| `thumbnailKey` | string (optionnel) | Clé d'image pour la vignette du jardin sur la home. |
| `createdAt`, `updatedAt` | date | Timestamps gérés par le backend (`updateGarden` met à jour `updatedAt`). |

Sous-document optionnel `wizard.location` (`GardenLocationData`) :

| Champ | Type | Notes |
|---|---|---|
| `city` | string (optionnel) | Ville issue du géocodage approximatif ou saisie manuelle. |
| `latitude`, `longitude` | float (optionnels) | Coordonnées appareil arrondies à deux décimales côté iOS avant envoi ; absentes lors d'une saisie manuelle. |
| `source` | string | `deviceApproximate` ou `manualCity`. |

Le modèle ne possède volontairement aucun champ d'adresse exacte. Le backend persiste uniquement le DTO déjà minimisé par le client.

`state.location` est réinitialisé au lancement de chaque nouveau jardin. Après le scan, l'application effectue une nouvelle mesure ponctuelle ou demande une nouvelle ville ; elle ne copie jamais la localisation d'un autre jardin.

Sous-document optionnel `wizard.lightExposure` (`GardenLightExposureData`), collecté uniquement pour une pièce, un balcon ou une terrasse :

| Champ | Type | Notes |
|---|---|---|
| `directionX`, `directionY`, `directionZ` | float | Direction visée par la caméra dans le repère AR du scan, projetée et normalisée horizontalement (`directionY = 0`). |
| `magneticYawRadians` | float (optionnel) | Lacet par rapport au nord magnétique lorsque Core Motion fournit ce repère. |
| `ambientIntensity` | float (optionnel) | Estimation instantanée de la lumière ambiante fournie par `ARLightEstimate`, en lux. |

La direction AR et le lacet magnétique permettent de relier la géométrie mesurée à une orientation réelle. La valeur de luminosité est un indice ponctuel, pas une mesure durable de l'ensoleillement.

Sous-document optionnel `wizard.conditionalAnswers` (`GardenConditionalAnswersData`), déclaré après la localisation :

| Champ | Valeurs | Contexte |
|---|---|---|
| `plantingMode` | `inGround`, `containers`, `both` | Jardin. |
| `drainage` | `fast`, `normal`, `slow` | Jardin, comportement de l'eau après une forte pluie. |
| `windExposure` | `sheltered`, `sometimesWindy`, `veryExposed` | Balcon ou terrasse. |
| `maximumContainerSize` | `small`, `medium`, `large` | Balcon ou terrasse, soit jusqu'à 10 L, jusqu'à 30 L, ou 30 L et plus. |
| `wateringCapacity` | `low`, `regular`, `frequent` | Jardin, balcon ou terrasse. |
| `directSunDuration` | `none`, `oneToThreeHours`, `fourToSixHours`, `moreThanSixHours` | Pièce ; remplace toute déduction depuis un lux instantané. |
| `indoorHumidity` | `dry`, `normal`, `humid` | Pièce. |
| `nearbyHeat` | `none`, `radiator`, `underfloorHeating`, `airConditioning`, `heatingAndAirConditioning` | Pièce. |

`containerProject` reste décodable uniquement pour les anciens jardins. La sécurité reste lisible dans `wizard.safety`, mais n'est plus redemandée pour chaque jardin : les préférences persistantes `users.householdSafety` sont chargées au démarrage du wizard et copiées dans le snapshot du nouveau jardin pour permettre les exclusions de toxicité. Une question ignorée ou « Je ne sais pas » n'est jamais encodée.

Sous-document optionnel `wizard.siteProfile` (`GardenSiteProfileData`), édité depuis le plan 2D :

| Champ | Type | Notes |
|---|---|---|
| `orientation` | `GardenOrientationData` (optionnel) | Direction 0–360°, 0° = nord. |
| `sunlight` | `GardenSunlightData` (optionnel) | Fourchette `minimumHours` / `maximumHours`. |
| `wind` | `GardenWindData` (optionnel) | `sheltered`, `light`, `moderate` ou `strong`. |
| `availableHeight` | `GardenAvailableHeightData` (optionnel) | Hauteur en mètres, déclarée tant qu'elle n'est pas mesurée. |
| `climate` | `GardenClimateData` (optionnel) | Températures historiques min/max, risque de gel, altitude et exposition littorale, avec provenance. Alimenté automatiquement par `POST /climate/profile` après la localisation quand une ville ou position approximative est disponible. |
| `plantingZones` | array<`GardenPlantingZoneData`> | Polygones X/Y/Z dans le repère du contour, nommables et excluables. |

Chaque valeur possède un `metadata` avec `source` (`measured`, `inferred`, `declared`, `regionalEstimate`), `confidence` (`high`, `medium`, `low`), ainsi que `sourceReference` et `observedAt` optionnels. Les champs restent absents tant qu'aucune donnée réelle n'est disponible ; l'interface ne fabrique pas de valeur de remplacement. L'enrichissement climat côté backend peut utiliser Météo-France Données Publiques lorsqu'une clé serveur est configurée, sinon il renvoie une estimation régionale Arbore avec une confiance plus faible.

Sous-document `PlacedPlant` :

| Champ | Type | Notes |
|---|---|---|
| `plantId` | ObjectID | FK vers `plants._id`. |
| `x`, `y`, `z` | float | Position 3D **dans le repère du jardin** (pas le repère monde ARKit, local-only iOS). |
| `note` | string (optionnel) | Note libre. |

⚠️ **Limite actuelle** : la position 3D persistée côté serveur n'inclut ni rotation ni échelle. Les transformations 4×4 réelles vivent uniquement dans le `scene_{id}.json` local côté iOS (#114).

### `consents` — RGPD

Trace d'audit append-only. Une entrée est créée à chaque action (accept/decline), jamais modifiée.

| Champ | Type | Notes |
|---|---|---|
| `_id` | ObjectID | Clé primaire. |
| `uid` | string | UID utilisateur (FK logique vers `users.uid`). |
| `consentType` | string | `"terms"`, `"privacy"`, `"marketing"`, etc. (#67). |
| `version` | string | Version du document de consentement présenté. |
| `granted` | bool | `true` si accepté, `false` si refusé/retiré. |
| `timestamp` | date | Auto-set à `time.Now()` si absent. |
| `ipAddress` | string | **Toujours vidé** par `recordConsent` : l'IP n'est pas nécessaire pour prouver le consentement et ajouterait une donnée personnelle en base. Le champ reste dans le schéma pour les documents historiques. |
| `userAgent` | string | Auto-set au User-Agent si absent. |

## Index

Déclarés dans `indexes.go` (`requiredIndexes`) et créés au démarrage par `ensureIndexesAtStartup()`, sur la base prod **et** sur `arbore_test`. L'opération est idempotente, et un échec est journalisé sans bloquer le démarrage (sans index l'API reste fonctionnelle, seulement plus lente).

| Collection | Index | Sert à |
|---|---|---|
| `users` | `{uid: 1}` **unique** | Lecture du profil d'accès à **chaque requête authentifiée** (`loadAccessProfileFromDB` : bannissement, rôle et niveau d'abonnement en une requête) + lectures/écritures de profil, et **garantie structurelle d'unicité du compte** |
| `gardens` | `{uid: 1, updatedAt: -1}` | `listGardens` (filtre `uid` + tri `updatedAt`) ; sert aussi de préfixe aux requêtes sur `uid` seul |
| `consents` | `{uid: 1, timestamp: -1}` | `getUserConsents` / `getLatestUserConsents` (filtre `uid` + tri `timestamp`) |

Avant ces index, la seule collection indexée l'était sur `_id` : chaque requête authentifiée déclenchait un **balayage complet** de `users` (audit #338, constat 7).

> ✅ **`users.uid` est unique.** Deux protections complémentaires, et il faut les deux : `createUser` en **upsert** évite de créer des doublons, mais seul l'**index unique** rend la duplication impossible — y compris pour un script, une écriture manuelle ou un futur chemin de code qui oublierait la règle (audit #338, constat 1).
>
> **Historique.** `createUser` faisait un `InsertOne` inconditionnel et `deleteUser` un `DeleteOne` : la production comptait 30 documents pour 7 uid, et l'effacement d'un compte laissait des données personnelles derrière lui alors que l'identité Firebase était supprimée. Migration appliquée le 26/07/2026 via `ArboreBackend/scripts/dedupe-users.js` : **48 → 25 documents, 0 doublon, aucun utilisateur perdu**.
>
> **Règle de fusion** : champ absent/vide → la valeur non vide gagne ; deux valeurs non vides qui diffèrent → la plus récente gagne ; `createdAt` → la plus ancienne ; `banned` → `true` si n'importe quelle copie l'est. Le survivant est le document au `_id` le plus ancien.
>
> Cette règle n'est pas « garder la copie la plus récente », et ce n'est pas un détail : mesuré en production, **2 des 7 comptes dupliqués ne portaient leur `appleRefreshTokenEncrypted` que sur leur copie la plus ancienne**. Les perdre aurait rendu la révocation du compte Apple impossible à la suppression (Guideline 5.1.1(v), cf. #210).
>
> ⚠️ **Changer les caractéristiques d'un index existant est impossible en place.** MongoDB renvoie selon le cas `IndexOptionsConflict` (**85**, les options divergent) ou `IndexKeySpecsConflict` (**86**, les specs de clé divergent). Ajouter `unique: true` à un index existant renvoie **86** — vérifié en production. `ensureIndexes` ne tente donc **pas** de remplacer l'index automatiquement : un `drop` suivi d'un `create` qui échoue laisserait la collection sans aucun index, donc en balayage complet à chaque requête authentifiée. Le log affiche à la place la commande `dropIndex`/`createIndex` à exécuter, une fois les doublons éliminés.

`plants` n'est pas indexée. Depuis la dépose du générateur (#558), plus aucune recherche par nom ne frappe Mongo : l'ancrage catalogue de #554 charge les 123 noms **une fois toutes les quinze minutes** et les apparie en mémoire, ce qui rend un index sans objet. Si une recherche par nom revenait côté base, la bonne réponse resterait un champ `nameNormalized` indexé — une regex insensible à la casse ne sait pas exploiter un index sur `name`.

## Relations entre collections

Toutes les relations sont **logiques** (par `uid` ou `ObjectID`), aucune n'est imposée par Mongo. La cohérence repose sur :

- `deleteUser` qui supprime **en cascade** : gardens → consents → (révocation Apple best-effort si `appleRefreshTokenEncrypted` présent) → user.
- Les filtres `bson.M{"_id": id, "uid": uid}` qui garantissent l'ownership sur update/delete des jardins.
- L'`uid` toujours injecté depuis le token, jamais accepté du body.
- `exportUserData` (RGPD art. 20) qui agrège user + gardens + consents, mais **exclut** `appleRefreshTokenEncrypted`.

## Note — documents en mode test

Les insertions via le sélecteur de base **test** sont étiquetées par `maybeLabelTestDoc` avec deux champs hors-schéma : `_test: true` et `_createdAtUTC`. Ces champs n'apparaissent **jamais** dans les documents de production et ne figurent dans aucune structure Go ; ils permettent un nettoyage sûr de la base de test.

## Hors-scope de cette vue

- L'ancrage des réponses d'IA sur cette collection (`catalog_context.go`) relève de [`03-components-backend.md`](03-components-backend.md).
- Les fichiers locaux iOS (`scene_{id}.json`, `worldmap_{id}.arworldmap`) sont propres au client et n'apparaissent pas dans Mongo — voir [`03-components-ios.md`](03-components-ios.md).
- Les séquences signup et sauvegarde de jardin sont documentées dans [`../flows/`](../flows/).
