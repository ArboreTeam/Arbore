# Flux — Placement AR (création et réouverture)

Ce document décrit le **flux complet d'ouverture de la vue AR** qui permet à l'utilisateur de placer des plantes en réalité augmentée. Deux entrées principales : la création d'un jardin neuf (depuis le wizard) et la réouverture d'un jardin existant (depuis la Home). Le code de référence est `ARGarden/GardenARPlacementView.swift`.

## Vue d'ensemble

| Mode | Entrée | Comportement |
|---|---|---|
| `.create` | Sortie du wizard → `ARViewContainerMeasure` (perimeter) **ou** `LiDARScanWizardView` (LiDAR) | Démarre une session ARKit fraîche, l'utilisateur place les plantes manuellement, sauvegarde finale via `Valider`. |
| `.reopen` | Tap sur une carte jardin de la Home | Tente de relocaliser la `ARWorldMap` sauvegardée. En cas d'échec, le manual replace (#111) prend le relais. |

Le pivot entre ces deux modes est porté par la machine d'états [`RelocationPhase`](../state-machines/relocation-phase.md) documentée séparément.

## Diagramme

```mermaid
flowchart TB
    home([Tap sur carte jardin Home])
    wizard([Sortie wizard<br/>bouton Placer mes plantes en AR])

    open["GardenARPlacementView.onAppear"]
    detect_mode{mode ?}

    create_flow["Mode .create<br/>session ARKit fraîche<br/>boundary connue depuis wizard"]
    place_create["Utilisateur place les plantes<br/>via picker catalogue + modes Sol/Mur/Plafond"]

    reopen_flow["Mode .reopen<br/>charge worldmap arworldmap"]
    arkit_reloc["ARKit relocalize la WorldMap"]
    reloc_result{relocalize OK ?}

    load_normal["loadGardenFromDisk<br/>plantes restaurées via ARAnchor"]

    manual["RelocationPhase.scanning<br/>coaching overlay + bouton<br/>Replacer manuellement"]
    user_choice{choix utilisateur}
    trace["RelocationPhase.tracingBoundary"]
    morph["RelocationPhase.morphingPreview"]
    adjust["RelocationPhase.adjusting"]

    save["captureCurrentState<br/>+ archivedData WorldMap<br/>+ PUT /gardens.plants"]
    dismiss([Retour Home])

    home --> open
    wizard --> open
    open --> detect_mode

    detect_mode -->|create| create_flow
    create_flow --> place_create
    place_create --> save

    detect_mode -->|reopen| reopen_flow
    reopen_flow --> arkit_reloc
    arkit_reloc --> reloc_result

    reloc_result -->|OK mapped| load_normal
    load_normal --> save

    reloc_result -->|KO limited| manual
    manual --> user_choice
    user_choice -->|tap Replacer manuellement| trace
    user_choice -->|tap X| dismiss
    trace --> morph
    morph -->|confirmer placement| adjust
    morph -->|annuler| trace
    adjust --> save

    save --> dismiss

    classDef startN fill:#08427B,stroke:#073B6F,color:#fff
    classDef state  fill:#1168BD,stroke:#0B4884,color:#fff
    classDef cond   fill:#2E7D32,stroke:#1B5E20,color:#fff
    classDef ar     fill:#6A1B9A,stroke:#4A148C,color:#fff
    classDef endN   fill:#999,stroke:#666,color:#fff
    class home,wizard startN
    class open,create_flow,reopen_flow,load_normal,save state
    class detect_mode,reloc_result,user_choice cond
    class place_create,manual,trace,morph,adjust ar
    class dismiss endN
```

## Mode `.create` — création nouvelle session

L'entrée se fait depuis la sortie du wizard (cf. [`garden-creation.md`](garden-creation.md)). La vue AR reçoit déjà :

- `selectedPlants: [Plant]` — set de plantes choisies par l'utilisateur.
- `boundaryPoints: [SIMD3<Float>]` — polygone du sol tracé en non-LiDAR.
- `measurementWorldMapId: String?` — UUID renseigné si le scan a été fait en LiDAR (la WorldMap a déjà été sauvegardée par `LiDARScanWizardView` au chemin `worldmap_{measurementWorldMapId}.arworldmap`).
- `mode: .create`.

**Comportement** :

1. `ARSession` démarrée fraîchement (pas de relocalisation à tenter).
2. La boundary est dessinée au sol en cylindres bleus.
3. L'utilisateur choisit un mode **Sol**, **Mur** ou **Plafond**, ouvre le **picker catalogue** via le bouton **+**, puis tape sur une surface compatible pour placer une plante. Il peut ensuite drag/scale/rotate.
4. Chaque modification (pose, déplacement, rotation, suppression, annuler/rétablir) enregistre le jardin sans action de l'utilisateur : la WorldMap actuelle est archivée, le `scene_{id}.json` est écrit, et `PUT /gardens/:id` envoie l'état des plantes au backend. Le bouton **Terminer** n'enregistre rien de plus qu'un dernier état : c'est la sortie de la vue. Cf. « Enregistrement automatique ».
5. Retour Home avec feedback de succès.

À ce stade, `RelocationPhase` reste à sa valeur initiale `.scanning` mais aucun overlay manual replace n'apparaît — la machine n'est pas pertinente en mode `.create`.

### Interface de placement

Le HUD garde la caméra comme surface principale : la barre haute contient retour, undo/redo et validation avec des boutons compacts, tandis que le dock bas tient sur une seule rangée. En placement, le dock affiche les modes **Sol/Mur/Plafond**, la capture photo/vidéo de partage et l'ajout de plante, puis se replie automatiquement sur le mode actif pour libérer la caméra. Quand une plante est sélectionnée, ce même dock remplace les actions de placement par le mode édition compact : nom de la plante, quitter l'édition, rotation, zoom +/− et suppression. L'indicateur lux n'est plus affiché ; la luminosité reste seulement un signal interne pour les anciennes heuristiques d'auto-placement. Le bouton de partage ouvre un mode capture dédié inspiré de l'app Caméra : HUD masqué, réticule de placement caché, déclencheur central, sélecteur **Photo/Vidéo** compact, compteur pendant l'enregistrement vidéo et miniature de la dernière capture. La miniature ouvre une galerie AR locale persistée pour le jardin ; les captures peuvent être supprimées, et toucher une capture ouvre ensuite une page édition/partage séparée avec reprise, partage et ajout facultatif du logo Arbore.

Le catalogue AR s'ouvre dans une feuille à deux hauteurs (cf. « Toucher une surface ouvre le choix de la plante ») et reçoit le `GardenWizardDTO` du jardin. L'onglet **Pour cet endroit**, sélectionné par défaut, utilise le profil botanique sourcé et les données réellement disponibles : intérieur/extérieur, rusticité, soleil direct, sécurité connue, volume du pot, drainage, arrosage, vent, humidité et dimensions. Les contraintes critiques sont appliquées avant le classement. Les trois verdicts sont **Adaptée**, **Probablement compatible** et **Non adaptée**. Une fiche non auditée ne peut jamais recevoir « Adaptée » ; elle peut rester dans la sélection par défaut comme probablement compatible si au moins un critère connu est favorable. L'onglet **Toutes les plantes** conserve ces badges et demande confirmation avant de poser une plante non adaptée. La compatibilité physique **Sol/Mur/Plafond** reste un filtre dur indépendant.

La recherche est complétée par trois raccourcis (**Fleuries**, **Compactes**, **Faciles**) et par une page de préférences organisée en cinq familles : objectif, type de plante, couleurs et feuillage, dimensions, puis entretien. Chaque famille ouvre une sous-page visuelle et contextuelle au type d'espace ainsi qu'au mode Sol/Mur/Plafond. Plusieurs choix d'une même famille sont combinés en OU ; les familles actives sont combinées en ET. Le bouton fixe affiche le nombre de résultats avant validation.

La page rappelle que l'**adaptation Arbore** reste active : lumière, climat disponible, vent, drainage, arrosage, humidité, sécurité connue, dimensions et mode de plantation proviennent du jardin et ne sont donc pas redemandés comme préférences. Les filtres manuels expriment uniquement l'intention de l'utilisateur. Toucher le badge ouvre séparément les raisons favorables, incompatibilités et informations manquantes.

Pour préserver la fluidité, les caractéristiques textuelles et structurées de chaque plante sont indexées une seule fois hors du rendu SwiftUI. L'index est conservé quinze minutes en mémoire, les scores adaptés au jardin sont calculés une fois à l'ouverture et le tri est réutilisé par la recherche et les filtres. Les miniatures utilisent d'abord le cache disque puis le rendu distant. Un PNG dépourvu de la signature du design courant est écarté : la photo catalogue s'affiche immédiatement comme aperçu pendant qu'une miniature corrigée est régénérée localement depuis l'USDZ.

### Éclairage de la scène

La scène RA n'utilise plus l'éclairage par défaut de SceneKit (`autoenablesDefaultLighting`), qui colle une lumière à la caméra : éclairée de face, une surface mate perd tout relief, et le pot en céramique ressortait lisse et blanc. `ARSceneLighting` (`ARGarden/ARSceneLighting.swift`) pose à la place une lumière directionnelle venue du haut et légèrement de côté. L'ambiance estimée par ARKit (`automaticallyUpdatesLighting`) et l'`environmentTexturing` ne changent pas : seule la lumière principale est remplacée.

La direction de cette lumière est fixe dans le monde : c'est elle qui donne le relief. Son intensité et sa température suivent la pièce : à chaque image, `ARSceneLighting.follow` les rapproche de ce qu'ARKit estime (`ARLightEstimate.ambientIntensity` et `ambientColorTemperature`), par petits pas pour que la lumière ne clignote pas, et entre des bornes. Une lumière fixe, trop forte et trop chaude, rendait le feuillage jaune et brillant.

Les valeurs de base, les bornes, la direction et le pas de suivi vivent dans `ArboreDesign.ARLightingStyle` (`DesignSystem/ARLightingStyle.swift`), nulle part ailleurs. Elle projette l'ombre des plantes, voir « Ombre au sol ».

Avec le drapeau de compilation `SHOW_DEBUG_TOOLS` (builds Debug uniquement), une ligne des Debug Tools du profil rétablit l'ancien éclairage, pour comparer. Rien ne s'affiche dans la vue RA. La console reçoit toutes les cinq secondes l'éclairage en cours, les images par seconde, l'état thermique et les valeurs de la lumière (catégorie `AR.Session`). Rien de cela n'existe dans un build livré.

### Plantes à placer

Les plantes cochées au jardin suggéré arrivent en RA dans une file « à placer », au-dessus du dock (`PlantPlacementQueue`, `PlantPlacementQueueBar`, UI Kit v0.19).

- Chaque toucher sur une surface pose la plante en tête, puis passe à la suivante. La consigne sous le réticule la nomme (« Touche pour planter : Hibiscus »).
- « Passer » renvoie la tête en fin de file ; toucher une vignette la met en tête.
- On entre en RA dès que le premier modèle est prêt ; les autres se téléchargent pendant la pose, avec un anneau sur leur vignette. Une plante encore en téléchargement ne peut pas être en tête.
- File vide : elle disparaît, un toast dit « Tes N plantes sont posées », et le « + » comme le toucher d'une surface ouvrent de nouveau le catalogue.
- Une plante posée sélectionnée volontairement, ou une plante choisie dans le catalogue, estompe la file sans la vider ; relâcher la plante, ou toucher une vignette, la reprend. Une simple pose ne la suspend jamais.
- La file est enregistrée avec le jardin (`PersistedARScene.pendingPlants`) : à la réouverture, les plantes non posées sont encore là.
- VoiceOver annonce « À placer, 4 sur 7, hibiscus ». Le jeton `plantePosee` joue à chaque pose, rien de plus.

Le placement automatique reste coupé (`automaticSuggestionPlacementEnabled = false`).

### Ombre au sol

Chaque plante posée porte une ombre douce au sol, cohérente avec la lumière principale. Le sol réel est une image de caméra, pas une géométrie : il ne peut pas recevoir d'ombre. `PlantAssembler` pose donc sous chaque plante un plan invisible (`arbore_ombre`), dont la matière n'affiche que l'ombre reçue (`lightingModel = .shadowOnly`), et la lumière principale projette une ombre différée (`ARSceneLighting.configureShadow`).

- Le plan est posé par `Assembly.place` : la plante posée, son remplacement en haute définition et son fantôme ont la même ombre. Une plante suspendue n'en a pas.
- Sa taille couvre l'emprise de la plante plus sa hauteur couchée par la lumière, pour que le bord flou ne soit jamais coupé.
- Il écrit sa profondeur, sans quoi l'ombre différée n'apparaît pas, et il est soulevé de 2 mm pour ne pas scintiller avec le sol.
- Il n'est pas touchable : il déborde de la plante, et les tests de toucher de la vue RA l'excluent (`PlantAssembler.hitTestOptions`).
- Opacité, flou, nombre d'échantillons, taille de la carte d'ombre, portée et taille du plan vivent dans `ArboreDesign.ARLightingStyle`.

Coût : une carte d'ombre de 1024 pixels et une seule cascade pour toute la scène. Avec `SHOW_DEBUG_TOOLS`, une ligne des Debug Tools coupe l'ombre pour comparer, et le journal `AR.Session` indique `ombre=oui` ou `ombre=non` à côté des images par seconde et de l'état thermique.

### Modes multi-surfaces

La session ARKit détecte maintenant les plans horizontaux et verticaux (`planeDetection = [.horizontal, .vertical]`). Le réticule utilise le mode courant pour choisir son raycast :

| Mode | Surfaces acceptées | Règle plante |
|---|---|---|
| **Sol** | `floor`, `shelf`, `table`, `windowsill`, `furniture`, ou fallback estimé horizontal | Toutes les plantes. Les étagères/tables/rebords restent donc du mode Sol. |
| **Mur** | `wall`, plan vertical infini, ou fallback estimé vertical | Plantes `climbing`/`trailing` ou reconnues par mots-clés de catalogue (lierre, pothos, philodendron scandens, hoya, ceropegia, etc.). |
| **Plafond** | `ceiling`, plan horizontal infini au-dessus de la caméra, ou fallback estimé au-dessus de la caméra | Plantes retombantes/suspendues uniquement. |

Le raycast essaie `existingPlaneGeometry`, puis `existingPlaneInfinite`, puis `estimatedPlane`. Ce fallback rend les murs/plafonds blancs plus faciles à viser, tout en gardant le filtrage plante/surface avant la pose. Avant de créer l'`ARAnchor` final, `PlacementReliabilityScorer` combine la source du hit, l'état de tracking, la taille du plan, la distance caméra et la stabilité du réticule pendant quelques dixièmes de seconde. Les surfaces estimées doivent donc rester stables brièvement avant validation ; sinon un feedback court demande de balayer la surface. Le catalogue est filtré en mode Mur/Plafond, et le tap affiche un message HUD si la plante ou la surface ne correspond pas.

Chaque pose sauvegarde aussi un `surfaceAnchor` relatif à la surface : source du hit, score, normale, centre/étendue du plan, offset local et position monde. À la réouverture, si une plane actuelle correspond à cette surface sauvegardée, la plante est recollée sur cette plane avant le fallback par coordonnée Y. Si une plante a d'abord été posée sur un hit estimé et qu'ARKit détecte ensuite une vraie plane compatible, l'app migre automatiquement son ancrage vers cette plane et met à jour la metadata persistée.

## Mode `.reopen` — réouverture jardin existant

L'entrée se fait depuis la Home, tap sur une carte jardin. La vue AR reçoit :

- `existingGardenId: String` — ID du jardin Mongo.
- `mode: .reopen`.

**Comportement** :

1. `onAppear` charge en parallèle :
   - La WorldMap depuis disque (`GardenLocalStore.worldMapURL(for: id)`).
   - Le scene JSON (positions des plantes) depuis disque.
2. `ARSession` est démarrée avec `initialWorldMap` posée sur la WorldMap chargée → ARKit entre en mode **relocalisation**.
3. Le coaching overlay (composant `ScanningCoachingOverlay`) est affiché au bas de l'écran sous forme de carte compacte au thème Arbore, **non-bloquante** : l'utilisateur voit la caméra, les gestes attendus et peut bouger son téléphone.
4. ARKit lance un thread de relocalisation qui tourne tant que `frame.camera.trackingState != .normal`.

À partir de là, deux chemins possibles.

### Chemin nominal : relocalisation réussie

`session(_:didUpdate:)` détecte que la WorldMap est passée en état `.mapped` :

1. `loadGardenFromDisk` est appelé. Il restaure :
   - Chaque plante via son `ARAnchor` lu dans la WorldMap (les ancres reprennent leur position exacte).
   - Les modèles USDZ depuis `ModelCacheManager` (déjà cachés sur disque, pas de re-téléchargement).
2. La vue passe en mode édition : l'utilisateur peut modifier les positions, ajouter/retirer des plantes via le picker.
3. À la validation, même flow de sauvegarde que `.create`.

Ce chemin est le plus rapide en UX (quelques secondes pour la relocalisation si l'éclairage est similaire).

### Chemin dégradé : relocalisation échoue

Si après quelques secondes la WorldMap reste en `.limited` (changement d'éclairage entre sessions, environnement modifié — cf. issue #96), le coaching overlay reste affiché avec le bouton secondaire **« Replacer manuellement »** accessible.

À ce moment, deux options pour l'utilisateur :

| Action | Effet |
|---|---|
| Continuer à attendre / bouger le téléphone | L'ARKit `relocalize` peut encore réussir si l'éclairage devient compatible. Si jamais, la machine reste à `.scanning`. |
| Tap **« Replacer manuellement »** | `enterManualReplacement()` → la machine [`RelocationPhase`](../state-machines/relocation-phase.md) bascule sur `.tracingBoundary` et le flux manuel prend le relais. |
| Tap retour | Dismiss complet, retour Home sans modification du jardin. |

Une fois le manual replace lancé (`tracingBoundary` → `morphingPreview` → `adjusting`), la fin du flow rejoint le chemin de sauvegarde commun.

## Enregistrement automatique

Le jardin ne dépend plus d'un bouton. Le tour initial de mesure d'utilisabilité a montré que trois participants sur cinq quittaient la vue sans toucher la coche verte, et perdaient leur jardin : le travail fait dépendait d'une action que rien n'annonçait.

**Quand.** Le coordinateur appelle `noteGardenChanged()` après chaque modification faite par l'utilisateur : une plante dont le modèle vient d'être attaché à la scène, la fin d'un déplacement, une rotation, une suppression, un annuler ou un rétablir. Rien pendant le rechargement d'un jardin rouvert, la relocalisation, le retracé ou l'aperçu du manual replace : les plantes y sont en transit, et enregistrer écraserait le jardin par un état intermédiaire. L'ajustement (`adjusting`), lui, s'enregistre comme la pose : l'aperçu a été confirmé, et chaque plante déplacée est un choix. Son bouton s'appelle donc **Valider**, et non plus « Valider et sauvegarder ».

**Regroupement.** `GardenAutosaveScheduler` (`ARGarden/GardenAutosave.swift`) attend 1,5 s de silence après la dernière modification, ne laisse tourner qu'un enregistrement à la fois, et reporte tant qu'un modèle charge encore (la capture ne verrait pas sa plante). Une rafale de gestes ne donne donc qu'un `PUT`.

**Échec réseau.** L'écriture locale passe toujours en premier, et c'est elle qui garantit le jardin : Garden > Care et le plan lisent `scene_{id}.json`. Un envoi refusé est retenté après 5, 15 puis 30 s tant que la vue est ouverte, puis à la sortie. Si rien n'est passé, l'identifiant du jardin est noté dans `GardenPendingSync` et la liste des plantes est renvoyée au prochain chargement de l'accueil, cinq tentatives au plus. Une session invité n'est jamais retentée : le serveur refusera, et l'alerte « compte requis » n'apparaît qu'à **Terminer**.

**Jardin sans identifiant.** Dans le wizard, le jardin est créé au tracé : son premier enregistrement est déjà un `PUT`. Pour un jardin ouvert sans identifiant, `GardenRemoteIdentity` le crée au premier enregistrement, une seule fois. Si la réponse d'une création se perd, la tentative suivante relit `GET /gardens` et adopte le jardin déjà créé au lieu d'en créer un second ; si la liste est illisible, elle ne crée rien.

**Sortie.** **Terminer** force un dernier enregistrement puis appelle `onValidated`. La flèche retour écrit elle aussi la dernière modification en attente avant de fermer : elle ne sert plus à abandonner des changements. Un toast « Jardin enregistré automatiquement » (`Views/ArboreToast.swift`, le premier toast de l'app) apparaît en fondu après chaque enregistrement, puis s'efface. La barre du haut suit le UI Kit : retour, annuler/rétablir et **Terminer** en boutons de verre de 42 pt, **Terminer** en vert de marque, chacun avec son libellé VoiceOver.

## Contenu d'un enregistrement

Quelle que soit l'origine du flow (`create`, `reopen` nominal, `reopen` manual replace), chaque enregistrement appelle `captureCurrentState` qui :

1. Itère sur les nodes de plante et lit leur transform 4×4. Pour chaque plante :
   - Si une override drag/teleport est présente dans `pendingDragTransform[uuid]`, l'utilise (issue #138 — garantit que le dernier geste utilisateur est persisté même si le `rebaseAnchorAtCurrentPosition` échoue silencieusement).
   - Sinon, lit le transform de l'`ARAnchor` associée.
   - En dernier recours, lit `node.simdWorldTransform` directement.
2. Persiste aussi `surfaceType`, `surfaceHeight`, `placementMode` et `surfaceAnchor` pour conserver l'intention de pose (`floor`, `wall`, `ceiling`) et la relation relative à la surface entre deux sessions.
3. Archive la `ARWorldMap` actuelle via `NSKeyedArchiver` et l'écrit sur disque (`worldmap_{id}.arworldmap`).
4. Sérialise le scene JSON (positions, modèles, scales) et l'écrit sur disque (`scene_{id}.json`).
5. Émet un `PUT /gardens/:id` avec les positions actualisées (champ `plants[]` du document `gardens`).

**Contour enregistré.** Le contour, sa surface et son périmètre partent avec les plantes, dans `scene_{id}.json` et dans les mesures du `PUT`. Ils doivent être dans le même repère qu'elles, celui de la session en cours ; `GardenSaveBoundary.resolve` (`ARGarden/ManualReplacement/GardenSaveBoundary.swift`) choisit, au même endroit pour le local et le serveur :

- à la création, le contour qui vient d'être mesuré ;
- après un replacement manuel validé (`adjusting`, `completed`, puis `scanning` si l'utilisateur ajoute des plantes), le **nouveau** contour tracé s'il a au moins 3 points, sa surface et la somme de ses côtés au sol ;
- sinon, le contour de l'enregistrement existant : à une réouverture relocalisée par ARKit, la session a retrouvé l'ancien repère.

Avant ce choix (#997), un replacement manuel enregistrait les plantes dans le nouveau repère et relisait l'ancien contour : sur le plan 2D, les plantes tombaient loin du contour. Les jardins déjà replacés ainsi ne se réparent pas seuls ; il faut refaire leur replacement. `GardenReplacementPlanFrameTests` couvre le cas.

`pendingDragTransform` n'est purgée qu'à **Terminer**, juste avant la fermeture : un enregistrement automatique en a encore besoin pour le suivant.

## Cas particuliers

| Situation | Comportement |
|---|---|
| **Premier lancement, app fraîchement installée, jardin créé sur un ancien device** | Aucun fichier `worldmap_{id}.arworldmap` n'existe sur le nouvel appareil. La relocalisation est impossible. → Issue #114 : reconstruction depuis le backend, prévue Sprint 3+. |
| **Plante dont le modèle USDZ n'est pas téléchargé** | `ModelCacheManager` télécharge en tâche de fond. La plante apparaît en placeholder (sphère grise) puis est remplacée par le vrai modèle quand disponible. |
| **Permission caméra refusée** | iOS bloque l'ouverture d'`ARSession`. La vue affiche un état d'erreur avec un bouton pour ouvrir les Réglages. |
| **Device sans LiDAR ouvrant un jardin créé avec LiDAR** | La WorldMap LiDAR contient des plans hautement densifiés. La relocalisation reste possible mais avec une qualité dégradée. Pas de support spécial à ce jour. |
| **App backgroundée pendant 30+ secondes** | ARKit perd le tracking. Au retour, `session(_:didUpdate:)` détecte `.limited` et le coaching overlay peut réapparaître si l'on est en mode `.reopen`. |

## Gestes disponibles

| Geste | Effet |
|---|---|
| Tap sur une plante posée | La sélectionne : `handleTapToPlace` teste d'abord le modèle sous le doigt (`ARTapSelectionRoute`, `ARGarden/ARTapSelection.swift`). Toucher une autre plante change la sélection ; toucher à côté la relâche sans rien poser, mais seulement si la sélection est volontaire (toucher sur la plante ou pression longue). Une plante qui vient d'être posée n'est **pas** sélectionnée : un anneau de confirmation l'entoure environ une seconde (`ARGuideStyle.placementConfirmationDuration`), puis s'efface, sans dock d'édition ni file « à placer » suspendue. Le toucher suivant sur une surface pose la plante suivante : la pose en série reste à un toucher par plante. Seule une sélection volontaire ouvre le dock d'édition et estompe la file ; toucher ailleurs la relâche et la file revient. Annuler reste le moyen rapide de corriger la dernière pose. La pression longue continue de sélectionner. En `.adjusting`, la sélection reste au réticule. Le toucher prend la plante sous le doigt, sinon celle que vise le réticule. La capsule sous le réticule suit ce qu'on vise (cas de `ReticleHintState`, l'état unique de la consigne) : « Touche pour planter » sur une surface libre, « Touche pour modifier » sur une plante, « Touche ailleurs pour la relâcher » quand une plante est sélectionnée volontairement, « Touche le sol pour ajouter un coin » pendant le retracé. Une seule capsule, aucune bulle d'aide en plus. |
| Tap sur une surface compatible avec une plante sélectionnée | Téléporte la plante à la position raycast du mode courant. |
| Long-press + drag | Déplace la plante en continu. |
| Pinch | Met à l'échelle (si autorisé pour la plante). |
| Two-finger rotate | Rotation autour de l'axe Y. |
| Tap n'importe où, une surface sous le cercle de visée, **sans** plante sélectionnée | Ouvre le sélecteur de plantes ; la plante choisie est posée là où le cercle se trouvait au moment du tap. |

### Toucher une surface ouvre le choix de la plante

Au tour initial de mesure d'utilisabilité, les cinq participants ont tapé sur le cercle de visée sans rien obtenir : l'app demandait de choisir la plante d'abord (bouton **+**) et la surface ensuite, alors qu'ils désignaient l'endroit avant de se demander quoi y mettre. L'ordre est donc accepté dans les deux sens.

`handleTapToPlace` demande sa décision à `SurfaceTapRouting.route` (`ARGarden/SurfaceTapRouting.swift`) :

- pas de surface sous le cercle : rien de nouveau, le message habituel s'affiche ;
- surface et plante sélectionnée : pose, comme avant ;
- surface, pas de plante, une plante déjà posée en cours de manipulation : le tap la relâche, comme avant ;
- surface, pas de plante : le hit du cercle et sa fiabilité sont retenus (`TouchedSurfaceMemory`), et `onSurfaceTappedWithoutPlant` ouvre `PlantCatalogARView`.

Une fois la plante choisie et ses modèles téléchargés, la vue poste `.gardenARPlaceAtTouchedSurface` et le coordinateur pose la plante sur le hit retenu, par la même fonction `place(...)` et avec les mêmes contrôles (compatibilité plante/surface, fiabilité) qu'un tap ordinaire. La surface retenue ne sert qu'une fois : la plante reste sélectionnée, et les taps suivants posent sous le cercle. Fermer le sélecteur sans choisir oublie la surface.

**Consigne.** Tant qu'une surface est prête sous le cercle et qu'aucune plante n'est choisie, la capsule sous le cercle dit « Surface prête · touche pour planter », en texte foncé sur verre clair. Il n'y a qu'une capsule dans toute la vue RA (`ReticleHint`), pilotée par un seul état (`ReticleHintState`, `ARGarden/ReticleHint.swift`) calculé à un seul endroit : une évolution qui veut dire autre chose sous le réticule ajoute son cas à cet état, elle ne pose pas sa propre capsule. Deux consignes ne peuvent donc pas se superposer. Quand la consigne change, le contenu de la capsule change d'un coup, sans fondu : l'ancien et le nouveau texte ne sont jamais lisibles en même temps. Seules l'apparition et la disparition de la capsule sont fondues.

**Feuille à deux hauteurs (version A du UI Kit).** Le catalogue reste un seul composant, `PlantCatalogARView`, présenté en `.sheet` avec les hauteurs `.medium` et `.large` et une poignée toujours visible. Après un toucher sur une surface, il s'ouvre à mi-hauteur sur l'onglet **Pour cet endroit** : la RA reste visible, les filtres rapides et le compteur sont masqués, et une ligne invite à tirer la feuille. Tirée en haut, elle passe sur **Toutes** avec tous les filtres, sauf si l'utilisateur a déjà choisi un onglet lui-même. Le bouton **+** ouvre la même feuille directement en grand.

La pose se fait sous le cercle de visée, pas sous le doigt : le placement lui-même n'a pas changé. Le code couleur du cercle, les retours haptiques, le bouton **+** et la manipulation d'une plante posée sont inchangés.

## Hors-scope de ce flux

- Le détail de la machine d'états `RelocationPhase` (transitions, guards, comportement annuler) est documenté dans [`../state-machines/relocation-phase.md`](../state-machines/relocation-phase.md).
- Le détail mathématique du morphing MVC est dans `ManualReplacement/MeanValueCoordinates.swift` (math pure, testable isolément).
- Le **per-screen spec** complet de `GardenARPlacementView` — inventaire de ses widgets internes et de ses overlays — est dans [`../screens/garden-ar-placement.md`](../screens/garden-ar-placement.md).
- La spec backend du save (`PUT /gardens/:id`) est dans [`../architecture/03-components-backend.md`](../architecture/03-components-backend.md).

## Repères visuels de la vue RA

Habillage issu du UI Kit v0.17 (`docs/design-system/index.html`, « Vue RA · repères » et écrans « RA · … »).

**Une seule source.** `ArboreDesign.ARGuideStyle` (`DesignSystem/ARGuideStyle.swift`) porte toutes les valeurs visuelles de la RA : couleur guide `#3D7749` et son liseré blanc, diamètre du tube du tracé (1 cm) et des coins (2,5 cm), motif des pointillés, couleur de l'ancien tracé, réticule, anneaux, couleurs des états. Aucun écran n'en écrit en dur, et `scripts/check-ar-hardcoded-colors.py`, lancé par le contrôle iOS de la CI avant la compilation, échoue s'il trouve une couleur construite à la main dans `ARGarden/` ou dans le tracé de création.

**Un seul tracé.** `GardenOutlineRenderer` (`ARGarden/GardenOutlineRenderer.swift`) est le seul composant qui dessine le contour d'un jardin. Il reçoit des points et un type, tracé en cours ou ancien tracé, et rend les nœuds SceneKit ; il ne connaît aucun écran et n'a aucune valeur à lui. La création d'un jardin (`ARViewContainerMeasure`) et le retracé d'un jardin rouvert l'appellent tous deux et ne dessinent plus rien eux-mêmes : leur rendu est identique par construction, et `GardenOutlineRendererTests` le vérifie. Le tracé en cours est un trait plein en couleur guide, liseré blanc, un petit point à chaque coin ; l'ancien tracé est en pointillés, sans coins. Il n'y a plus de grosse sphère pour le point en cours : le réticule suffit.

**Un seul réticule, trois états.** Le cercle ne change plus de couleur selon le type de surface. `ARReticleState.resolve` décide entre recherche, prêt et impossible, et l'unique capsule sous le cercle (`ReticleHint`, pilotée par `ReticleHintState`) le dit en mots :

| État | Consigne (mode Sol) | Quand |
|---|---|---|
| Recherche | « Balaye lentement le sol » | pas de surface, ou surface encore instable |
| Prêt | « Touche pour planter » | surface fiable et acceptée par le mode |
| Impossible | « Surface trop inclinée » | surface présente mais refusée |

En modes Mur et Plafond, la consigne nomme la surface cherchée. Sur une surface prête, la consigne dépend de la plante choisie : « Touche pour planter » s'il y en a une, « Surface prête · touche pour planter » sinon, puisque toucher ouvre alors le choix de la plante. Ces cas s'ajoutent à `ReticleHintState` par ordre de priorité ; le lot visuel n'a pas de capsule à lui. Les consignes et panneaux sont en texte foncé sur verre clair (`arLightGlass`), lisibles devant un mur blanc.

**Sélection.** Une plante sélectionnée n'est plus recolorée : un anneau, construit une fois à l'attache du modèle, apparaît à son pied. Il se centre sous le pot et le dépasse à peine (rayon du pot × 1,3), d'après `PlantFootprint`. Quand le pot est un nœud à part (plante recoupée, pot posé d'après `potBase`, souvent à quelques centimètres de l'origine du modèle), c'est lui qui est mesuré. Quand le pot fait partie du modèle, le centre vient de la tranche qui touche le sol et le rayon de la tranche basse, sans les feuilles qui retombent. Ni l'origine du modèle ni le centre de sa boîte englobante ne conviennent : un feuillage penché les décale du pot. Pendant l'ajustement d'un jardin rouvert, les plantes sélectionnables portent le même anneau, estompé. Le dock devient `ARSelectedPlantCard` : nom débarrassé du code de conteneur du produit (« ABELIA EDWARD GOUCHER.C 5 » devient « Abelia Edward Goucher »), puis « type · exposition » tiré de deux valeurs closes de la fiche, la nature botanique et les tolérances d'exposition, traduites par l'app (jamais de la prose du catalogue, dont le champ « type » est une phrase ; si l'une manque l'autre s'affiche seule), puis ✕, rotation et corbeille, seule en rouge plein.

**Rouvrir un jardin.** Le retracé s'intitule « Retrace ton jardin », avec la consigne, l'ancien tracé en pointillés et le compteur « points · m² », accordé en nombre par `Localizable.stringsdict`. Sous le cercle, la consigne devient « Touche le sol pour ajouter un coin » : jamais une consigne de plantation. Comme sur l'écran du kit, le nouveau tracé est un trait plein vert de marque avec un petit point à chaque coin ; l'ancien est en pointillés gris. Annuler et Effacer sont sur verre clair, Valider en vert de marque ; l'aperçu du replacement suit la même règle.

**Un seul assemblage.** `PlantAssembler` (`ARGarden/PlantAssembler.swift`) est la seule façon d'assembler une plante et son pot : modèle, correction d'axe, pot d'une plante recoupée posé sur son socle. La plante posée, son remplacement en haute définition et son fantôme dans l'aperçu passent par lui. Avant, le fantôme et le modèle haute définition avaient chacun leur chargement, et tous deux perdaient le pot.

**Aperçu du replacement.** Chaque ancienne plante apparaît en fantôme à son nouvel emplacement : la plante assemblée par `PlantAssembler`, pot compris, sur laquelle `GhostRenderer.makeGhost` ne pose que la transparence et l'anneau en pointillés. Le fantôme reste sur le modèle léger le temps de l'aperçu. Tant que le modèle n'est pas disponible (ou s'il ne vient pas), un repère nommé tient sa place. L'état est dit en mots (`ReplacedPlantStatus`, `ARGarden/ManualReplacement/ReplacedPlant.swift`) : « À sa place », « À vérifier » quand l'analyse de déformation lève une alerte (écart d'au moins 20 % aux trois coins les plus proches), « Hors du nouveau tracé » quand `GardenMorpher` a dû ramener la plante sur le bord. Au-dessus de chaque fantôme, une petite capsule dit son état ; elle garde la même taille à l'écran quelle que soit la distance et ne sort pas de l'écran. Un anneau en pointillés marque son pied. Chaque état a son signe et sa couleur, qui ne font que doubler le mot : ✓ vert, ! doré foncé, ↘ rouge. Le panneau titre en deux comptes disjoints, « X à leur place, Y à vérifier », dont la somme fait le total de la liste (« N plantes replacées, M à vérifier » se lisait comme deux catégories, #1000) ; sans plante à vérifier, « N plantes replacées ». Il est accordé en nombre, et liste les plantes avec leur place et leur état ; son titre ne porte une icône d'alerte que si une plante est hors du tracé. Cette place (`GardenRelativeZone`) est relative au point de vue de l'utilisateur, « au fond à gauche », « au centre » : ce n'est pas une orientation, la boussole n'est pas utilisée.

**Fin du replacement.** Valider l'ajustement ne ferme plus le jardin d'office : `ReplacementDoneSheet` annonce « Ton jardin est replacé » avec le nombre de plantes, et propose « Ajouter des plantes » (retour au placement ordinaire, dock et « + » compris) ou « Fermer le jardin ».

**Badge de compatibilité du catalogue.** Le calcul garde ses trois niveaux et ses seuils, mais le niveau intermédiaire a deux libellés (`PlantSuitabilityLabel`) : « Plutôt adaptée » quand toutes les données sont connues et qu'aucune réserve n'est levée, « À confirmer » dès qu'une donnée manque ou qu'une réserve existe. Même icône et même couleur pour les deux. L'ancien « Probablement compatible » était coupé sur les cartes.

**VoiceOver.** Les trois modes de pose ont un libellé (« Mode de pose : Sol ») et annoncent leur état sélectionné ; la sélection d'une plante est annoncée (« Abélia, sélectionnée ») ; les icônes décoratives sont masquées. Les libellés de la barre du haut (retour, annuler, rétablir) sont portés par le changement qui refait cette barre.
