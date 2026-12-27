# Tests iOS (front)

Les tests de l'application iOS vivent dans deux cibles : `ArboreUi/ArboreUiTests/` (unitaires + intégration, XCTest) et `ArboreUi/ArboreUiUITests/` (XCUITest). Ils combinent des **tests purs déterministes** (mathématiques de reconstruction 3D / morphing, sans ARKit ni réseau) et des **tests d'intégration** qui frappent le vrai backend et Firebase.

## Tests unitaires — pipeline AR / reconstruction 3D

Ces fichiers n'instancient que des types Swift simples (`@testable import ArboreUi`, `XCTest`, `simd`) : rapides et déterministes.

| Fichier | Couvre |
|---|---|
| `ArboreUi/ArboreUiTests/MarchingCubesTests.swift` | `MarchingCubes.extractMesh(...)` : grille vide, coins tous positifs/négatifs, un coin négatif (3 sommets), plan SDF, filtrage `minWeight`. |
| `ArboreUi/ArboreUiTests/ARTapSelectionTests.swift` | Sélection au toucher en RA : toucher une plante la sélectionne, en toucher une autre change la sélection, toucher la plante sélectionnée ne change rien, toucher à côté après une sélection volontaire désélectionne sans poser, alors qu'après une pose (sélection d'office) le toucher suivant pose la plante suivante. Consigne sous le réticule : les quatre textes du kit et leurs priorités. |
| `ArboreUi/ArboreUiTests/TSDFGridTests.swift` | Intégration SDF en moyenne pondérée, troncature, résistance aux outliers, cap `maxWeight`, vote de catégorie, carving pondéré, couleur, `snapshot()`/`clear()`, et **thread-safety** (`test_concurrentIntegrate_isThreadSafe`). |
| `ArboreUi/ArboreUiTests/VoxelGridTests.swift` | Insert/lookup, quantification voxel, indépendance du `snapshot()`, éviction FIFO + tombstones, filtres de bruit (`minObservations`/`minNeighbors`), vote majoritaire, thread-safety. |
| `ArboreUi/ArboreUiTests/MeanValueCoordinatesTests.swift` | Coordonnées MVC pour le morphing de jardin : somme à 1, poids uniformes au centre, one-hot au sommet, mélange linéaire sur arête, stabilité numérique près d'un sommet, `signedArea`. |
| `ArboreUi/ArboreUiTests/ARReticleStateTests.swift` | Repères de la RA : état du cercle (recherche, prêt, impossible) selon la surface visée, une surface instable n'est pas un refus, une consigne traduite par état et par mode de pose, couleur du cercle indépendante du type de surface. Ligne « type · exposition » de la carte de plante sélectionnée : jamais de valeur supposée. |
| `ArboreUi/ArboreUiTests/ReplacedPlantTests.swift` | Aperçu du replacement : état d'une plante replacée (à sa place, à vérifier, hors du nouveau tracé), place relative au point de vue (neuf zones, inversées vu d'en face), titre qui compte toutes les plantes et s'accorde en nombre. Libellés de compatibilité : le niveau intermédiaire donne « Plutôt adaptée » sans donnée manquante ni réserve, « À confirmer » sinon, sans changer le niveau calculé. |
| `ArboreUi/ArboreUiTests/GardenOutlineRendererTests.swift` | Tracé du jardin en RA, source unique : les mêmes points donnent les mêmes nœuds, matières et rayons pour la création et le retracé ; trait plein avec liseré et un point par coin, tous de même taille ; ancien tracé en pointillés sans coins ; valeurs lues dans `ARGuideStyle` ; redessiner remplace le contour précédent. |
| `ArboreUi/ArboreUiTests/PlantAssemblerTests.swift` | Assemblage unique d'une plante et de son pot en RA : une plante recoupée posée porte le nœud du pot, son fantôme aussi, au même endroit et à la même taille ; le fantôme n'ajoute que la transparence et l'anneau ; le pot reste après le passage en haute définition ; un même modèle de pot sert à plusieurs plantes. Ombre au sol : un plan invisible qui ne montre que l'ombre, à plat au fond du pot, assez grand pour l'ombre la plus longue, identique pour le fantôme, absent sous une plante suspendue, jamais doublé, non touchable. |
| `ArboreUi/ArboreUiTests/DistortionAnalyzerTests.swift` | `DistortionAnalyzer.score(...)` (identité, équivariance d'échelle), seuils `severity` (.ok/.moderate/.severe), `cardinalZone`. |
| `ArboreUi/ArboreUiTests/GardenMorpherTests.swift` | `GardenMorpher.morph(...)` : identité, mise à l'échelle, translation, delta de sol, winding inversé, snap hors-polygone, repli sur incompatibilité de sommets, perf (`measure {}`). |
| `ArboreUi/ArboreUiTests/SurfaceClassifierTests.swift` | Classifieur heuristique non-LiDAR : mur, sol (tolérance ±10 cm), plafond, étagère vs table, rebord de fenêtre. |
| `ArboreUi/ArboreUiTests/SceneUnderstandingControllerTests.swift` | `effectiveThrottleSeconds(for:)` (scaling thermique) et `shouldIntegrateForMotion(...)` (gating au mouvement). |
| `ArboreUi/ArboreUiTests/SurfaceTapRoutingTests.swift` | Toucher en RA : une surface sous le cercle sans plante sélectionnée ouvre le sélecteur ; sans surface rien de nouveau ; avec une plante sélectionnée le toucher pose comme avant ; pendant la manipulation d'une plante posée il la relâche. La surface retenue ne sert qu'une fois, un nouveau toucher la remplace, fermer le sélecteur l'oublie. |
| `ArboreUi/ArboreUiTests/ReticleHintTests.swift` | Consigne sous le réticule, source unique : un seul état, donc un seul texte quelle que soit la combinaison ; l'ordre de priorité des cas ; la consigne s'efface quand une autre interface occupe l'écran. |
| `ArboreUi/ArboreUiTests/DepthCalibrationTests.swift` | `DepthCalibration.fitAffine(...)` (récupération affine LS, round-trip métrique, robustesse outlier) et la variante RANSAC `fitAffineRANSAC(...)`. |
| `ArboreUi/ArboreUiTests/PerimeterTracingTests.swift` | Tracé du périmètre du jardin : quatre points posés en diagonale deviennent quand même une frontière valide (réordonnancement automatique), un point trop proche d'un existant est rejeté, `undo` retire bien le dernier point **posé** et non le dernier de l'ordre calculé. |
| `ArboreUi/ArboreUiTests/PlacementReliabilityTests.swift` | Fiabilité du placement : la géométrie existante est plaçable sans délai de stabilité, un plan estimé exige une courte stabilisation avant validation, un tracking dégradé ou une surface incompatible bloquent le placement. |
| `ArboreUi/ArboreUiTests/GardenAutosaveTests.swift` | Enregistrement automatique du jardin, sans RA : une rafale de modifications ne donne qu'un enregistrement, une modification arrivée pendant un enregistrement en relance un, une scène pas prête reporte puis force, un échec réseau est retenté mais pas une session invité, « Terminer » enregistre sans attendre. Création unique d'un jardin sans identifiant : une création dont la réponse se perd ne donne pas de doublon. Renvoi après panne (`GardenPendingSync`) : renvoyé puis oublié, abandonné après cinq échecs. |
| `ArboreUi/ArboreUiTests/PlantPlacementCompatibilityTests.swift` | Modes de placement d'une plante : seuls sol/mur/plafond existent, les plantes retombantes nommées au catalogue autorisent le plafond, les grimpantes et retombantes le mur, une plante de sol ordinaire ni l'un ni l'autre — et les drapeaux structurés suffisent à ouvrir les modes spéciaux. |

## Tests réseau, cache & vie privée (unitaires + intégration)

Les classes d'intégration live sont désactivées par défaut. Elles exigent
`ARBORE_RUN_LIVE_INTEGRATION_TESTS=1`, un hôte de test signé (accès Keychain),
Firebase et le backend de test. L'absence du flag produit un `XCTSkip` explicite
au lieu de créer des comptes sur la production pendant une suite locale.

| Fichier | Couvre |
|---|---|
| `ArboreUi/ArboreUiTests/NetworkManagerTests.swift` | **Unitaire** : singleton, validité `AppConfig.baseURL`/`apiKey`, `HTTPMethod`, cas `NetworkError`, décodage Codable (`UserResponse`, `BackendConsent`, `User`…). **Intégration** : crée un utilisateur Firebase de test, `POST /users`, puis `/health`, `/plants`, `/users/:uid`, `/consents`, suppression self-authz. |
| `ArboreUi/ArboreUiTests/RGPDEndpointsIntegrationTests.swift` | RGPD : `GET /users/export` (200 + structure), export sans Authorization → 401, `DELETE /users` en cascade (compteurs gardens/consents), delete sans auth → 401. |
| `ArboreUi/ArboreUiTests/ModelCacheManagerTests.swift` | **Unitaire** : `ModelCacheError`, répertoire de cache, `getCacheSize()`/`clearCache()`, `getModelURL(for:"")` → `.invalidModelURL`. **Intégration** : download + cache d'un USDZ, 2ᵉ appel via cache, modèle inexistant → 404, download non authentifié refusé. |
| `ArboreUi/ArboreUiTests/PrivacySettingsViewTests.swift` | Enregistrement local des changements de consentement (`consent_<type>_lastChanged`, historique), décodage `BackendConsent`, présence `AppConfig.privacyPolicyVersion`. Intégration : sync push/pull des consentements, anciennes routes insécures → 404, `/plants` exige le token Firebase. |
| `ArboreUi/ArboreUiTests/FirebaseConfigDiagnosticTests.swift` | Diagnostics CI : secrets `AppConfig` chargés (pas de placeholder), `FirebaseApp.configure()`, connectivité Firebase (création/suppression d'un utilisateur diagnostic), connectivité backend `/health`. |
| `ArboreUi/ArboreUiTests/AIProcessingPreferenceTests.swift` | Réglage « Traitement IA » (#549) : sans valeur enregistrée on suit le défaut du projet, une valeur explicite est respectée, la clé est bien celle de l'écran Confidentialité, et — point central — **le réglage n'est pas consigné dans le registre des consentements** (c'est une préférence de fonctionnalité, pas un consentement RGPD) alors que les vrais consentements, eux, y restent consignés. |
| `ArboreUi/ArboreUiTests/PlantHealthScannerTests.swift` | Logique pure du scan de santé : descriptions d'erreurs non vides et icônes distinctes par cas, `llmError` embarquant son message, validateur de luminosité (image sombre rejetée / image claire acceptée), colorimétrie (vert = sain, brun ≠ vert), et décodage du contrat `/diagnose` (forme normalisée, champs optionnels tolérés, **maladie sans nom = échec de décodage**). |
| `ArboreUi/ArboreUiTests/LocalDataOwnershipTests.swift` | Propriété des données locales : un identifiant inconnu n'a pas de propriétaire, `forget` est idempotent, rien n'est visible sans session, une revendication sans session n'écrit rien, la déconnexion efface l'état de consentement **et rien d'autre** — les fichiers de scène restent sur disque. |
| `ArboreUi/ArboreUiTests/SentryAnonymisationTests.swift` | Anonymisation Sentry : sans consentement aucun identifiant ne subsiste, l'adresse IP est **remplacée et non effacée** (constante entre deux événements), l'identifiant d'installation est retiré, l'UUID du binaire est conservé ; même avec consentement ni e-mail ni nom ne partent ; les traces réseau ne passent qu'avec consentement ; le SDK reste éteint pendant les tests. |
| `ArboreUi/ArboreUiTests/GuestAccessTests.swift` | Parcours invité : reconnaissance des cas `accountRequired` / `emailNotVerified`, un compte banni n'est pas confondu avec un invité, les corps malformés retombent proprement **sans divulguer d'interne**, les codes correspondent au contrat backend, et les chaînes invité sont traduites. |
| `ArboreUi/ArboreUiTests/LinkedProfileCompletionTests.swift` | Compte lié par e-mail non vérifié (F17) : aucun appel backend avant la vérification, puis profil, nom Firebase et consentements dans cet ordre, profil conservé en attente si le backend échoue ; au relancement, verrou réarmé seulement pour un e-mail lié non vérifié avec profil en attente (`EmailVerificationResumeTests`). |
| `ArboreUi/ArboreUiTests/GuestLinkingTests.swift` | Liaison invité → compte (F17), sans Firebase : session anonyme → lien, sinon parcours normal ; `credentialAlreadyInUse` / `emailAlreadyInUse` → conflit sans fusion ; jeton renouvelé après le lien et avant le profil backend ; aucune purge locale (attributions, consentements, scènes) ; chaînes présentes dans les quatre langues. UI : `LiaisonInviteUITests` (sous-titre invité, profil invité → inscription, via `-mockInvite`). |
| `ArboreUi/ArboreUiTests/AccountIdentityTests.swift` | Identité affichée du compte (F17), sans Firebase : rafraîchie dès le lien et après l'enregistrement du nom, pas de publication sans changement, nom du fournisseur prioritaire, `displayName` écrit seulement s'il manque, découpage prénom/nom. |
| `ArboreUi/ArboreUiTests/DisplayNameRepairTests.swift` | Comptes inscrits par e-mail avant la 1.1.1 (3), sans Firebase ni réseau : nom du backend recopié dans Firebase seulement s'il y manque, jamais par-dessus un nom existant ni pour une session invité, rien sans nom backend ou sur erreur ; nom d'inscription (`signUpFullName`). |
| `ArboreUi/ArboreUiTests/PlantThumbnailDecodingTests.swift` | Cache de vignettes (`PlantThumbnailCache`) : une image préparée expose ses pixels sans attendre le rendu, réduction aux besoins de la carte sans agrandir une petite vignette, des octets invalides rendent `nil` plutôt que de planter, une seconde lecture rend la même instance, et une réécriture remplace l'image en mémoire. |
| `ArboreUi/ArboreUiTests/PlantClosedTraitsTests.swift` | Traits en valeurs closes (#792). Le test qui décide de tout : **une fiche dont la prose et le nom contredisent ses valeurs stockées donne le même résultat** qu'une fiche nue — deux instantanés construits, l'un vierge, l'autre bourré des mots-clés des sept anciennes fonctions d'inférence, doivent être identiques. Plus le plancher d'un tri-état (`unknown`, jamais `no`) et les trois critères d'entretien sans source close, qui rendent `nil` : le test documente le trou plutôt que de le laisser surprendre. *Remplace `PlantCatalogTraitsCacheTests`, supprimé avec la mémoïsation qu'il mesurait — son test de performance chronométrait « ~15 ms par plante » de balayage de prose, un coût qui n'existe plus.* |
| `ArboreUi/ArboreUiTests/GardenPlanLayoutTests.swift` | Plan du jardin avec plusieurs plantes (UI Kit v0.20) : cadrage ajusté au contour avec 12 pt de marge, même loin de l'origine, cercles adultes inclus ; 40 cm en pointillés sans diamètre connu ; plantes trop serrées au-delà de 10 cm de recouvrement, seulement entre diamètres connus, distance à écarter arrondie aux 10 cm ; étiquettes masquées quand elles se chevauchent ; barre d'échelle en longueur ronde ; données défectueuses : jardin vide, jardin d'un seul point, plante sans largeur, diamètres nuls, négatifs ou NaN, positions incomplètes, NaN ou infinies, conversions en entier sur NaN et l'infini. |

## Tests catalogue, données botaniques & localisation

Ces fichiers protègent le **contrat de données** du catalogue : ce qui est affiché,
ce qui est filtré, et ce qui est traduit. Leur règle commune est qu'une donnée
**absente** ne doit jamais être devinée — ni transformée en valeur par défaut, ni
faire disparaître une plante.

| Fichier | Couvre |
|---|---|
| `ArboreUi/ArboreUiTests/PlantCatalogContextTests.swift` | Recommandation de plantes selon le contexte du jardin : un jardin ombragé recommande une plante tolérante à l'ombre, **une plante toxique n'est jamais recommandée** quand la sûreté animale est demandée, les données inconnues restent marquées « à vérifier », préférences en OU dans un groupe et ET entre groupes, conflit de température = exclusion dure avant classement, jardin côtier récompensant la tolérance au sel, exigence de pot excluant une plante de balcon. |
| `ArboreUi/ArboreUiTests/PlantCareDifficultyTests.swift` | Difficulté d'entretien et toxicité : une donnée absente donne **« inconnu »** et non un niveau par défaut, la difficulté explicite prime sur les drapeaux, les trois niveaux sont reconnus dans les quatre langues, « exigeant » est testé avant « facile », le repli ne produit jamais « intermédiaire », une toxicité inconnue est exclue d'un filtre de sûreté, et le profil botanique prime sur les drapeaux. |
| `ArboreUi/ArboreUiTests/PlantTranslationDecodingTests.swift` | Décodage des traductions : une langue incomplète **ne fait pas disparaître la plante**, le repli anglais reste disponible après rejet, une traduction au texte vide est conservée pour ses données structurées, les sections riches survivent au décodage par langue, un bloc mal formé n'emporte pas la fiche. |
| `ArboreUi/ArboreUiTests/PlantDisplayNameTests.swift` | Nom des plantes à l'affichage : le code de conteneur du produit est retiré et un nom en capitales reprend une casse de nom propre, un nom déjà propre n'est pas touché, le nettoyage est stable, et la recherche trouve aussi bien le nom affiché que celui du catalogue. |
| `ArboreUi/ArboreUiTests/LocalizationCoverageTests.swift` | Garde-fou de localisation (#578) : chaque clé critique — dont `AI_DISCLAIMER` et `AI_DISCLAIMER_SCAN` — est définie dans les **quatre** langues (fr/en/es/de), et les traductions ne sont pas de simples copies du français. |
| `ArboreUi/ArboreUiTests/PlantThumbnailRenderingTests.swift` | Rendu des vignettes : l'URL distante embarque la version de design pour contourner le cache CDN, le cadrage recule la caméra pour une plante large et tient compte de la profondeur quand elle est inclinée, et le détecteur hérité rejette une vignette sans marqueur de design courant. |
| `ArboreUi/ArboreUiTests/GardenLocationDTOTests.swift` | DTO de localisation du jardin : la position de l'appareil est **arrondie avant encodage**, une ville saisie manuellement ne contient aucune coordonnée, round-trip du profil de site (métadonnées et zones), une estimation d'ensoleillement n'est pas fabriquée à partir d'une lumière instantanée, et un profil manuel distant reste prioritaire pendant la réparation. |
| `ArboreUi/ArboreUiTests/ArboreNotificationPlannerTests.swift` | Planification des rappels : format des identifiants, la date n'est pas décalée sans signal, chaud + sec avance de deux jours, la pluie en extérieur recule d'un jour, et les rappels (arrosage, entretien, fin de projet) portent le bon identifiant, la bonne catégorie et un corps de repli. |
| `ArboreUi/ArboreUiTests/ARSceneLightingTests.swift` | Éclairage de la scène RA : la lumière directionnelle remplace celle de la caméra, sa direction fixe vient de `ARLightingStyle`, elle vient du haut et d'un côté, avec une ombre douce réglée par le style, que l'on peut couper sans toucher à la lumière ; son intensité et sa température suivent l'estimation de la pièce, en proportion, entre leurs bornes et par petits pas ; valeurs de base sans estimation ; l'appliquer plusieurs fois ne la double pas ; la bascule vers l'ancien éclairage et retour. |
| `ArboreUi/ArboreUiTests/ArboreFeedbackTests.swift` | Retours haptiques, point central `ArboreFeedback` (UI Kit v0.18, section 8) : chaque jeton donne le retour du barème ; délais minimums (50 ms pour un choix, 1 s pour un refus) ; le jardin créé ne vibre qu'une fois par jardin ; réglage « Vibrations » coupé, rien n'est joué ni préparé ; le motif `jardinCree.ahap` est dans l'app. |
| `scripts/check-feedback-central.py` | Contrôle de la CI (job `ios_ui`) : aucun générateur haptique, `.sensoryFeedback`, moteur Core Haptics ni son système hors d'`ArboreFeedback`, sauf les 5 lignes du code inactif, marquées et plafonnées. |
| `ArboreUi/ArboreUiTests/AISuggestionLoadingTests.swift` | Chargement du jardin suggéré : l'étape affichée avance avec le temps, reste sur la dernière si le calcul dure, ne sort jamais de la liste ; chaque étape est traduite. Avec `GardenSuggestionCategoryTests`, aucune plante suggérée n'est cochée d'office. |
| `ArboreUi/ArboreUiTests/PlantPlacementQueueTests.swift` | File « à placer » : tête = première plante prête, téléchargement en cours jamais en tête, pose qui fait avancer le compteur, « Passer », vignette en tête, suspension sans vidage, fin de file, file enregistrée avec le jardin et relue, ancien jardin sans file ; consigne qui nomme la plante en tête. |
| `ArboreUi/ArboreUiTests/ContrastesCouleursTests.swift` | Contrastes WCAG des jetons de couleur, recalculés dans les deux thèmes (UI Kit §9 v0.23, A24 et A31) : texte d'exemple des champs sur carte et sur fond, pastilles de Soins dans leur teinte à 12 %, scores de compatibilité, jours hors du mois, blanc sur le bouton destructif (4,5 au moins) ; contour du cercle de choix non coché (3 au moins). |
| `ArboreUi/ArboreUiTests/MargeBoutonFlottantTests.swift` | Sous Soins, la marge du bas de la liste laisse la place du bouton flottant (sa marge, ses 56 pt, un espacement), jamais moins que celle de la barre d'onglets. |
| `ArboreUi/ArboreUiTests/PlanTailleDuTexteTests.swift` | Plan du jardin (A29) : les noms des plantes et l'échelle gardent 10 pt par défaut, grandissent avec le texte et s'arrêtent à `xxxLarge` ; numéros et légende seulement aux tailles Accessibilité (dès AX1), numéros dans l'ordre de lecture du plan. |
| `ArboreUi/ArboreUiUITests/PlanTailleDuTexteUITests.swift` | Sur le plan du jardin factice, en AX5, l'alerte « plantes trop serrées » reste sous le plan, agrandie, avec « Ajuster en RA » ; la légende sous le plan donne le numéro et le nom de chaque plante ; au texte par défaut, pas de légende. |
| `ArboreUi/ArboreUiTests/IconesDansUnCadreTests.swift` | Symboles SF dans un cadre fixe (A35, UI Kit §9 v0.25) : en AX5, chacun des sites corrigés (symbole, taille, graisse, cadre) tient dans son cadre ; sans plafond, tous débordaient ; au texte par défaut, la taille ne change pas ; un symbole étroit grandit plus qu'un large. |
| `ArboreUi/ArboreUiUITests/PlanFicheCourteUITests.swift` | Fiche courte du plan (A36) : pour chaque plante du jardin factice, en français, anglais, allemand et espagnol, la ligne de taille adulte a la hauteur qu'il faut pour s'écrire entière dans sa largeur (une ligne tronquée garde la hauteur d'une seule). |
| `scripts/test_verify_display_noms.py` | Contrôles de `scripts/verify-display` sur l'écran du plan : nom absent de la légende aux tailles Accessibilité, nom masqué sur le plan qui ne s'affiche pas au toucher au texte par défaut ; texte tronqué dans la fiche courte ouverte, description exceptée. |
| `ArboreUi/ArboreUiTests/LibellesAccessibiliteTests.swift` | Libellés VoiceOver composés : jour et mois dans les 4 langues (« 21 décembre », « December 21 », « 21. Dezember », « 21 de diciembre »), case d'acceptation qui nomme les deux documents, valeur de compatibilité (« 72 %, Bonne compatibilité »). |

## Tests UI (XCUITest)

| Fichier | Couvre |
|---|---|
| `ArboreUi/ArboreUiUITests/ArboreUiUITests.swift` | Smoke de démarrage (#66), **agnostique à l'état** : l'app démarre et atteint un état interactif (foreground, au moins un contrôle tappable, écran login ou onglet Accueil), plus `test_launchPerformance` ; screenshot en `tearDown`. |
| `ArboreUi/ArboreUiUITests/ArboreUiUITestsLaunchTests.swift` | Test de lancement généré par Xcode (`testLaunch()` + capture d'écran « Launch Screen »). |
| `ArboreUi/ArboreUiUITests/VerificationAffichageUITests.swift` | Capture des écrans pour `scripts/verify-display.sh` : photographie chaque écran du jardin factice et consigne son arbre d'accessibilité. **Sauté** sans `ARBORE_VERIFY_DISPLAY=1`, donc jamais exécuté par le job `ios_ui`. |
| `ArboreUi/ArboreUiUITests/PanneauPlanteUITests.swift` | Vérification rapide du panneau de plante du plan : touche une plante du jardin factice, photographie le panneau, contrôle qu'il n'affiche pas d'état de santé inconnu et que les boutons de zoom restent atteignables. **Sauté** sans `ARBORE_VERIFY_DISPLAY=1`, donc jamais exécuté par le job `ios_ui`. |
| `ArboreUi/ArboreUiUITests/PlanJardinUITests.swift` | Plan du jardin sur le jardin factice : « Voir détails » de la fiche courte ouvre la fiche complète, et « Recentrer » n'apparaît qu'après un pincement, reste dans le cadre du plan, puis disparaît. Sans variable d'environnement. |
| `ArboreUi/ArboreUiUITests/ZonesDeToucherUITests.swift` | Zones de toucher sur le jardin factice : le bord d'une carte de style choisit cette carte et non sa voisine, les onglets Plan et Soins et les jours du calendrier réagissent hors de leur texte et annoncent lequel est choisi. Sans variable d'environnement. |
| `ArboreUi/ArboreUiUITests/QuestionnaireEtapesUITests.swift` | Appuis répétés dans le questionnaire de création, sur le jardin factice : « Continuer » et « Retour » ne changent que d'une étape, et le scan ne se saute pas. Sans variable d'environnement. |
| `ArboreUi/ArboreUiUITests/AuditAccessibiliteUITests.swift` | Audit d'accessibilité automatique d'Xcode (`performAccessibilityAudit(for: .all)`) sur les écrans du jardin factice : relève chaque alerte avec son élément, une capture et l'arbre d'accessibilité, page par page. Il relève, il ne juge pas : jamais en échec à cause d'une alerte. **Sauté** sans `ARBORE_AUDIT_A11Y=1`, donc jamais exécuté par le job `ios_ui` ; lancé à la main (voir [Audit d'accessibilité automatique](#audit-daccessibilité-automatique)). |
| `ArboreUi/ArboreUiUITests/RappelArrosageUITests.swift` | Rappels d'arrosage sur le jardin factice : intervalle tiré de `wateringIntervalDays` (2 à 4 jours donne 2, 7 à 14 donne hebdomadaire), en espagnol et en allemand, 7 jours sans donnée, réglage de l'utilisateur repris, choix de l'utilisateur gardé quand la fiche arrive après (`-mockDelaiFiche`). Une capture par étape. Sans variable d'environnement. |
| `ArboreUi/ArboreUiUITests/DatesRappelUITests.swift` | Dates du formulaire de rappel dans les 4 langues : « Commencer le » (« 14 déc. 2026 », « 14 dic 2026 », « 14.12.2026 », « 14 Dec 2026 »), calendrier ouvert, langue choisie dans l'app qui l'emporte, heure en 24 h hors anglais. Une capture par langue. Avec `AppLocaleTests` (le réglage « système » donne la locale de l'appareil). |
| `ArboreUi/ArboreUiUITests/LibellesAccessibiliteUITests.swift` | Ce que VoiceOver lit, sur le jardin factice : aucune icône lue par son nom de symbole (A25), « Scanner la pièce en 3D » désactivée sans LiDAR (A26), case d'acceptation qui nomme les deux documents et jour du calendrier annoncé avec son mois (A27), compatibilité du jardin suggéré lue en une fois (A30), bouton flottant de Soins nommé « Créer une routine » et d'au moins 44 pt. Les titres (A23) se relèvent avec idb : XCUITest n'expose pas ce trait. Sans variable d'environnement. |
| `ArboreUi/ArboreUiUITests/ZonesDeToucher44UITests.swift` | Zones de toucher d'au moins 44 × 44 pt (UI Kit §9, A32) sur la connexion, l'inscription, l'acceptation en invité, la fiche, le catalogue, le jardin suggéré et la file « à placer » ; un appui sous le texte de « Mot de passe oublié ? » ouvre la réinitialisation ; l'œil du mot de passe grandit en AX5 et se nomme « Afficher le mot de passe » puis « Masquer le mot de passe » (A28). A37 : les petits boutons ronds (fiche courte du plan, chat, calendrier des Soins, photo du profil, liste des jardins, réglages, mot de passe oublié) réagissent sur 44 pt, portent leur nom VoiceOver et leur zone n'en recouvre aucune autre ; un appui hors du rond dessiné ferme la fiche du plan ; en AX5, les initiales du profil gardent 8 pt au moins jusqu'au bord de leur rond. Écrans factices `chat` et `chat-photo`. |

> `ArboreUi/ArboreUiTests/ArboreUiTests.swift` est un placeholder utilisant le nouveau framework `Testing` ; les tests substantiels utilisent XCTest. Le projet `ArboreARkit` dispose aussi de cibles de tests (placeholders) buildées en CI avec `continue-on-error`.

## Vérification automatique de l'affichage

`scripts/verify-display.sh` compile l'app en Debug, l'ouvre au simulateur sur un
**jardin factice**, photographie chaque écran atteignable sans caméra, le compare
au UI Kit et signale les défauts d'affichage. Il écrit un rapport HTML autonome
(kit, app, app en Accessibilité 3, en clair et en sombre) et un résumé JSON.

```sh
scripts/verify-display.sh                       # tout, rapport dans ~/Desktop/Arbore-refonte/verification
scripts/verify-display.sh --ecrans fiche,profil --variantes clair-defaut
scripts/verify-display.sh --udid <UDID> --derived-data <dossier> --out <dossier> --kit-zip <zip>
```

Il rend `0` sans alerte, `1` s'il y en a, `2` si le script lui-même échoue. Une
passe complète (22 écrans, 4 variantes, 314 captures) dure environ 33 minutes,
build compris.

### Le jardin factice : `-mockGarden`

Le schéma `ArboreUi` en Debug parle à l'API de **production**. Regarder un écran
en lançant l'app, c'est donc lire des données réelles, et parfois en écrire. Le
jardin factice supprime ce risque :

- `-mockGarden` ouvre l'app directement sur l'accueil, « connectée », avec le
  jardin « Mon balcon » (terrasse, 1,64 m², 5,90 m, orientation Est), quatre
  plantes aux fiches complètes et des soins à venir ;
- **rien ne sort** : un `URLProtocol` posé sur toutes les sessions du processus
  sert les réponses de l'API depuis des données locales et refuse tout le reste
  (Firebase, téléchargements) ; Sentry reste éteint ;
- **rien n'est persisté** : les réglages semés vivent dans le domaine volatil
  des arguments de lancement, et les deux fichiers posés dans `Documents` sont
  retirés au premier lancement ordinaire ;
- `-mockScreen <nom>` ouvre un écran à sa vraie place dans l'app (`accueil`,
  `catalogue`, `fiche`, `sante`, `guide-lumiere`, `guide-eau`, `guide-sol`,
  `guide-securite`, `guide-cycle`, `guide-entretien`, `profil`, `jardin-plan`,
  `jardin-soins`, `questionnaire-<étape>`, `questionnaire-lieu`, `celebration`) ;
- trois options servent l'audit d'accessibilité : `-mockSansReperage` laisse
  les icônes de la DA masquées de l'accessibilité, comme dans l'app réelle
  (sans lui, elles portent `arbore-icon:<nom>` pour ce script) ;
  `-mockDeconnecte` ouvre l'écran de connexion ; `-mockSansJardin` donne un
  compte sans jardin.

Le code vit dans `ArboreUi/ArboreUi/MockGarden/`, entièrement sous `#if DEBUG`,
comme chacune de ses accroches. Le script le vérifie avant de compiler
(`scripts/verify-display/garde_release.py`) : la moindre référence à
`MockGarden` hors d'un bloc `#if DEBUG` le fait échouer. La configuration `Dev`,
qui ne définit pas `DEBUG`, n'embarque pas le jardin factice non plus.

L'absence de trafic est prouvée de deux façons indépendantes, consignées dans le
rapport : le journal de l'interception (chaque requête vue, servie ou refusée),
et les sockets du processus relevées par `lsof` quatre fois par seconde pendant
toute la capture.

### Ce qui est signalé, et comment

La capture est faite par `VerificationAffichageUITests` (XCUITest), qui
enregistre pour chaque écran l'image et l'arbre d'accessibilité : type, libellé
et cadre de chaque élément. L'analyse croise les deux.

| Signalement | Méthode | Limites |
|---|---|---|
| Texte coupé | Le texte est **lu dans l'image** (Vision). Une ligne finissant par « … » alors que le libellé d'accessibilité n'en contient pas est une troncature. | Ne voit pas un texte rogné net, sans points de suspension. Une troncature voulue se consigne dans `scripts/verify-display/exceptions.json`. |
| Textes superposés | Deux éléments « texte » dont les cadres se recouvrent d'au moins 30 % du plus petit. | Ne voit pas un texte recouvert par une image, ni les textes fondus dans un élément combiné. |
| Sous la barre d'onglets | En bas de défilement, tout texte, bouton ou image qui croise le cadre de la barre ; sur toute capture, un élément hors zone défilante qui la croise. | Suppose le bas atteint (14 captures au plus par écran). |
| Image vide | Écart-type de la luminance sous 1,5 dans le cadre de l'image. | Une image de substitution non unie passe. |
| Symbole SF à un emplacement du CSV | Pour chaque ligne de `docs/design-system/presets/DA-icones-v2/liste-icones.csv`, le libellé est cherché à l'écran, puis l'image la plus proche. Sous `-mockGarden`, une icône de la DA porte l'identifiant `arbore-icon:<nom>` ; toute autre image à cet endroit est un symbole SF. | Un libellé reformulé ou fondu dans un élément combiné sort « non vérifiable », jamais « conforme ». |
| Icône qui déborde | Cadre de l'icône hors de son conteneur, cadre qui croise un texte voisin, dessin qui touche le bord sur plus de 30 % d'un côté, ou dessin présent juste au-delà du cadre. | L'arbre d'accessibilité ne décrit pas les pastilles : une pastille plus petite que le cadre de l'icône n'est vue que si le fond change au bord. |
| Variante sombre absente | Les couleurs du dessin, fond exclu, sont comparées entre la capture claire et la capture sombre. Écart moyen sous 6 sur 255 : même image. | Une variante sombre presque identique à la claire est signalée à tort. |
| Texte coupé dans la fiche courte du plan | Sur les captures `jardin-plan-toucher`, seule la détection « texte coupé » tourne, limitée aux lignes lues dans la fiche ouverte (`plan.sheet`). La description (`plan.sheet.description`), coupée sur deux lignes, l'est exprès et n'est pas regardée. Les autres détecteurs ne tournent pas sur ces captures : l'arbre d'accessibilité y garde les éléments que la fiche recouvre. | Comme « Texte coupé » : il faut des points de suspension lus dans l'image. |
| Nom de plante illisible (écran du plan) | Les noms viennent du manifeste du jardin factice (`plantes`), jamais d'une liste recopiée. Ils sont cherchés dans le **texte lu dans l'image**, pas dans l'arbre d'accessibilité. Aux tailles Accessibilité (variantes `ax3`) : chaque nom doit se lire dans la légende sous le plan (`plan.legend`) ; un nom absent, ou l'absence de légende, est une alerte. Au texte par défaut : le UI Kit (v0.20, v0.21) masque une étiquette qui en gêne une autre, c'est voulu ; un nom absent du plan (`plan.map`) doit alors se lire quand on touche la plante. Pour cela, la capture relance l'app et touche chaque plante tour à tour (écran `jardin-plan-toucher` du rapport) ; un nom qui ne s'affiche pas au toucher est une alerte. | Un nom coupé sur deux lignes est recollé dans l'ordre de lecture ; un nom mal lu par Vision (lettre confondue) est signalé à tort. La légende doit tenir dans les 14 captures de l'écran. |

Seules les **alertes** font échouer le script. Les points « à vérifier » sont
des indices trop fragiles pour bloquer : par exemple des points de suspension
lus dans l'image sans qu'aucun libellé d'accessibilité ne les confirme. Un
élément qui défile sous un en-tête ou une barre d'action fixes est tenu pour
recouvert, donc ignoré.

Le rapport contient aussi la liste des **symboles SF restants hors RA** (écran,
endroit, symbole, sens), produite par `scripts/verify-display/symboles_sf.py`
à partir des sources et écrite en Markdown à côté du rapport.

### Dépendances

Aucune n'entre dans le dépôt. Playwright (capture du kit) est pris dans le cache
de `npx` s'il y est, sinon installé dans `~/Library/Caches/arbore-verify-display`.
L'outil de mesure d'image est un fichier Swift compilé à la volée. L'archive du
kit se passe par `--kit-zip` ou `ARBORE_KIT_ZIP` et se décompresse dans
`/tmp/arbore-kit/<version>`.

## Audit d'accessibilité automatique

`AuditAccessibiliteUITests` passe l'audit d'Xcode, tous types confondus, sur
les écrans du jardin factice, et écrit pour chaque page un JSON (alertes,
élément visé, arbre d'accessibilité) et une capture. Le tri entre vrais défauts
et faux positifs se fait ensuite, à la main. Il ne tourne pas en CI : sans
`ARBORE_AUDIT_A11Y=1`, il rend un `XCTSkip`.

Les noms d'écran sont ceux de `-mockScreen`, plus `connexion`, `inscription`,
`acceptation-invite`, `accueil-sans-jardin` et `mesure-ra` (vue RA du tracé, en
mode simulé). La taille du texte se règle sur le simulateur avant le lancement.

```sh
cd ArboreUi
xcrun simctl ui <UDID> content_size large      # ou accessibility-extra-extra-extra-large
TEST_RUNNER_ARBORE_AUDIT_A11Y=1 \
TEST_RUNNER_ARBORE_AUDIT_OUT="$PWD/build/audit" \
TEST_RUNNER_ARBORE_AUDIT_VARIANTE=defaut \
TEST_RUNNER_ARBORE_AUDIT_ECRANS=connexion,accueil,fiche \
xcodebuild test -workspace ArboreUi.xcworkspace -scheme ArboreUi \
  -destination "platform=iOS Simulator,id=<UDID>" -parallel-testing-enabled NO \
  -only-testing:ArboreUiUITests/AuditAccessibiliteUITests
```

Les relevés vont dans `<ARBORE_AUDIT_OUT>/<variante>/<écran>__pNN.json|png`.
Limites : l'audit d'Apple ne donne pas de gravité, ne remplace pas une écoute
avec VoiceOver sur un iPhone, et celui de Soins en Accessibilité 5 ne se termine
pas (boucle dans le contrôle d'Apple).

## Exécution

> **Lister avant de copier.** Les destinations codées en dur se périment à
> chaque version de Xcode : relevé le 2026-11-13 sur une machine de
> développement, le seul runtime installé était **iOS 26.2** et aucun
> « iPhone 16 Pro » n'existait ; le 15/12/2026, il a aussi disparu de l'image
> `macos-15` de la CI. Les commandes ci-dessous **ne demandent donc plus de
> simulateur par son nom** : `scripts/pick-ios-simulator.sh` affiche l'UDID d'un
> iPhone qui existe vraiment, sur le runtime iOS le plus récent (la CI fait de
> même ; `ARBORE_SIMULATOR_UDID` impose un simulateur précis). Pour savoir ce
> que porte ta machine :
>
> ```sh
> xcrun simctl list devices available
> ```
>
> La cible de déploiement du projet, elle, reste **iOS 18.2**
> (`IPHONEOS_DEPLOYMENT_TARGET`) : c'est la version minimale supportée, pas
> celle du simulateur sur lequel on teste.

```sh
# Toute la suite (simulateur)
cd ArboreUi && xcodebuild test \
  -workspace ArboreUi.xcworkspace -scheme ArboreUi \
  -destination "platform=iOS Simulator,id=$(../scripts/pick-ios-simulator.sh)" \
  -resultBundlePath build/TestResults.xcresult

# Intégrations Firebase/backend (hôte signé, environnement de test uniquement)
ARBORE_RUN_LIVE_INTEGRATION_TESTS=1 xcodebuild test \
  -workspace ArboreUi.xcworkspace -scheme ArboreUi \
  -destination 'platform=iOS,id=<UDID_APPAREIL>' \
  -only-testing:ArboreUiTests/NetworkManagerIntegrationTests \
  -only-testing:ArboreUiTests/ModelCacheManagerIntegrationTests \
  -only-testing:ArboreUiTests/PrivacySettingsIntegrationTests \
  -only-testing:ArboreUiTests/RGPDEndpointsIntegrationTests

# Une suite ciblée
cd ArboreUi && xcodebuild test \
  -workspace ArboreUi.xcworkspace -scheme ArboreUi \
  -destination "platform=iOS Simulator,id=$(../scripts/pick-ios-simulator.sh)" \
  -only-testing:ArboreUiTests/TSDFGridTests

# Menu interactif local
./ci-ui-local.sh
```

En CI (`.github/workflows/ci.yml`, job `ios_ui`), les secrets (`GoogleService-Info.plist`, `Secrets.xcconfig`) sont reconstruits depuis les secrets GitHub Actions, et — si `ARBORE_API_KEY_TEST` est fourni — les écritures sont routées vers la base `arbore_test` (#159). Les résultats sont parsés depuis le `.xcresult` (xcresultparser) en formats CLI/txt/html/JUnit.

## Couverture

Collectée depuis le 2026-11-03. Elle ne l'était **nulle part** avant : le
schéma ne portait pas `codeCoverageEnabled`, et aucune invocation
`xcodebuild` de la CI ne passait `-enableCodeCoverage`. 54 000 lignes de Swift
sans aucun chiffre.

Elle est désormais activée **dans le schéma partagé**, et non seulement sur la
ligne de commande de la CI : un `xcodebuild test` local et un ⌘U dans Xcode la
collectent aussi. `onlyGenerateCoverageForSpecifiedTargets` la limite à
`ArboreUi.app` — compter les bundles de test eux-mêmes n'apprend rien.

```sh
# après un `xcodebuild test -resultBundlePath <bundle>.xcresult`
xcrun xccov view --report --only-targets <bundle>.xcresult
xcrun xccov view --report --files-for-target ArboreUi.app <bundle>.xcresult
```

Première mesure, bundle unitaire seul : **6,94 %** — 6 164 / 88 850 lignes,
335 tests passés, 26 sautés (les quatre suites d'intégration, qui se
neutralisent quand le backend est injoignable).

La répartition compte plus que le total. Les **mathématiques** de l'AR sont
testées ; la **vue** ne l'est pas du tout :

```
   0.0%       0/14749   ARGarden          (dont 10 513 pour GardenARPlacementView.swift)
   0.0%       0/12563   Views/DetailPageInfo
   0.0%       0/8223    Views/GardenSteps
   2.7%     572/21511   Views
  20.9%    1517/7258    LoginAuth
  41.8%     394/943     ARGarden/SceneUnderstanding/Voxel
  46.2%      67/145     ARGarden/SceneUnderstanding/Calibration
  65.9%     489/742     Thumbnail
```

Un **cliquet** est posé (`.github/couverture-planchers.json`) : le job
`ios_ui` échoue si la couverture descend sous le plancher. Ce n'est pas un
objectif : un seuil choisi sur un chiffre qu'on vient de découvrir serait
arbitraire. Le job `ios_ui` affiche le total et les vingt
fichiers qui manquent le plus de couverture, pour qu'on le voie bouger à
chaque PR. Les manques qui comptent sont listés dans #725.

## Limites connues

- Les tests d'intégration dépendent du backend de test et de Firebase ; ils sont
  **skippés** sans opt-in explicite ou si `/health` ne répond pas. Ne pas activer
  le flag contre la production dans la CI courante.
- Pas de couverture E2E déterministe pour les parcours login → jardin → plante (hors-scope actuel des tests UI).
- Caméra, RoomPlan, ARKit, localisation réelle et comportement thermique doivent
  être validés sur appareils physiques avec la
  [matrice P1](p1-appareils-physiques.md).
