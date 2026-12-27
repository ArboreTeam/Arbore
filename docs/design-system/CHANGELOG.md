# Journal du UI Kit

## v0.1 · 7 décembre 2026 · brouillon

- Jetons existants (couleurs claires et sombres, typographie, espacements, rayons), repris de la documentation d'interface v2 de Hugo Rath (livrable n° 73).
- Contrastes calculés pour chaque couleur de texte ; propositions de teintes conformes AA.
- Icônes : Fluent Emoji comme famille unique, huit règles d'usage, échelle de cinq tailles, premier vocabulaire.
- Listes et tuiles : navigation avec icône, contenu sans emoji, tuiles plates avec emoji, page santé avec emoji et code couleur.
- Gratification et retours : moments, haptique, son, garde-fous.
- Accessibilité, textes courts, décisions ouvertes.

## v0.2 · 7 décembre 2026

- Nouvelle section « Écrans, avant / après », à partir des captures de la version 1.0.4 de l'App Store : vue RA (placement et sélection, maquette des redesigns pour le test n° 61), jardin suggéré, page Jardin, Soins.
- Vert de marque en texte sur fond sombre ajouté aux points d'accessibilité et aux décisions ouvertes.

## v0.3 · 7 décembre 2026

- Échelle d'icônes validée : 28 / 32 / 40 / 56 / 96 pt.
- Teintes de texte adoptées pour le contraste AA : textSecondary #565C53, textMuted #646A61, nouveaux jetons dangerText #B4433E et successText #3D7749. À reporter dans ArboreDesignSystem.swift.
- Ton : tutoiement partout, dans les quatre langues, après le 16 décembre.
- Soins : bouton de planification dans la page, plus de bouton flottant.

## v0.4 · 7 décembre 2026

- Section 8 : catalogue ouvert par « + » sur la RA ; retracé et ajustement d'un jardin rouvert, avec la suite proposée (ajouter des plantes ou fermer). Le choix d'une plante en touchant la surface reprend le même catalogue.
- Section 6 : boutons et repères sur la RA (une action principale en vert de marque, boutons secondaires sur verre, réticule unique à trois états lisibles en mots, style de sélection unique).

## v0.5 · 7 décembre 2026

- Deux onglets, comme un fichier Figma : « UI Kit » (composants et règles) et « Écrans iOS » (15 pages complètes construites avec le kit). Une case affiche la version actuelle à côté de chaque écran, à partir des captures du 7 décembre (`screens/avant/`).
- Deux versions du choix de plante en RA : feuille à deux hauteurs (A) ou barre de suggestions (B).
- Bouton flottant gardé, avec sa règle ; feuille à deux hauteurs ajoutée aux composants.
- Jardin suggéré : aucune plante cochée par défaut, la recommandation est facultative.

## v0.6 · 9 décembre 2026

- Kit reconstruit à partir du code de `dev` : inventaire de design et 98 captures du simulateur produits par Claude Code le 7 décembre.
- Composants aux valeurs du code : AppCard (rayon 20, filet, ombre 8 %), boutons 52 / ghost 48 / danger rouge plein, SettingsRow en cartes séparées avec pastille 42, tuile Essentiels plate (pastille 30) et ligne de guide en relief (pastille 38), GardenStatBadge, FilterChip 34, contrôle segmenté 40, carte de choix (carré 50, rond 24), PlantCard, SuggestedPlantCard, état vide, bouton flottant 56, boutons de verre RA.
- Chaque élément porte une étiquette : code, proposition ou dette.
- Emojis Fluent placés dans les pastilles existantes, à 60 % de leur taille. L'échelle d'icônes du 7/12 est à revalider.
- Page santé reprise sans bord coloré : structure de HealthSectionCard sur AppCard, couleurs de section sur les jetons.
- Nouvelle section « Dette de design » (3 vocabulaires de couleurs, 2 échelles de texte, 215 couleurs en hex, 661 tailles en dur, 174 rayons, police arrondie, 3 cartes de choix…).
- Écrans iOS refaits avec ces composants ; versions actuelles remplacées par les captures du simulateur quand elles existent.

## v0.6.1 · 9 décembre 2026

- Page santé refaite entièrement avec les composants de l'app : en-tête en AppCard, compteurs en tuiles Essentiels, sections en AppCard avec pastille 40, outils avec pastille 30, bouton primary.
- Tous les contenus gardés, dans le même ordre et mot pour mot (problèmes courants, symptômes et causes, parasites courants, traitements, prévention, outils utiles, scan).
- Tableau de correspondance ancien / nouveau rendu, élément par élément.

## v0.7 · 9 décembre 2026

- Gabarit des pages du guide d'entretien : en-tête AppCard, sections AppCard à pastille 40, six blocs (titre : valeur, puces, tâches, ligne à pastille, paragraphe, verdict + source), un bouton primary.
- Six écrans refaits avec leurs contenus actuels, mot pour mot : Lumière, Eau, Sol et pot, Sécurité du foyer, Cycle de vie, Entretien.
- Défauts de contenu relevés : verdicts de sécurité en anglais, textes en double, phrases recollées, nom « Substrat et pot » / « Sol et pot ».

## v0.8 · 9 décembre 2026

- Section 5 : les 6 pattes d'icônes de la pipeline posées dans les vrais composants, à leur vraie taille.

## v0.9 · 9 décembre 2026

- Panneau « Jeu d'icônes » : choisir une patte (V3 p1, p2, p3 ; V4 p2b, p4, p5), une idée et une variante ; les icônes remplacent l'ensemble emoji + pastille dans les écrans iOS (ou seulement l'emoji, pastille de la DA gardée).
- Mode comparaison : une version B de chaque écran, à gauche ou à droite.
- 1 584 SVG générés avec `assets-pipeline/generate.mjs --concept=all` pour les 6 pattes, rangés dans `icons/sets/<patte>/`.
- Les emojis hors catalogue restent en Fluent, entourés en pointillés.

## v0.10 · 9 décembre 2026

- Catalogue de la pipeline passé à 50 concepts : 30 ajoutés (mesures et espace, temps et cycle, soins et outils, profil et app). 3 744 SVG pour les 6 pattes, régénérés à l'identique de `assets-pipeline/output-v3-full` et `output-v4-full`.
- Les concepts portent le nom de l'emoji qu'ils remplacent : la correspondance est automatique.

## v0.11 · 9 décembre 2026

- Mode « Choisir en cliquant sur une icône » : un clic sur une icône d'un écran ouvre un panneau avec toutes les pattes × idées × variantes de son concept, en images, à 18, 25, 40 ou 64 pt, et l'aperçu dans les pastilles réelles.
- Portée du choix : partout où cet emoji apparaît, ou seulement à cet endroit. On peut aussi prendre l'icône d'un autre concept.
- Presets : enregistrer, charger, supprimer ; export et import en JSON pour les partager ou les versionner. Un preset peut servir de version B.

## v0.12 · 9 décembre 2026

- Preset « DA icônes v1 » chargé par défaut à la première ouverture : base p2b Sticker Vivant, idée 4, variante expressive, 36 choix icône par icône.
- `presets/DA-icones-v1.json` (le preset), `presets/DA-icones-v1/liste-icones.csv` (les 85 icônes des écrans, avec l'icône retenue) et les SVG retenus à côté.

## v0.13 · 9 décembre 2026

- Identifiant fixe sur chaque icône (`data-icid`, ex. `profil.notifications`, `fiche.temperature`) : les choix icône par icône ne dépendent plus de la position dans l'écran.
- Conversion automatique des presets à l'ancien format (`s-profil:4`), à l'ouverture comme à l'import. `presets/DA-icones-v1.json` passe au format 2.

## v0.14 · 9 décembre 2026

- Preset par défaut : « DA icônes v2 ». Seul changement avec la v1 : l'icône de célébration passe de la pluie d'étoiles à la rosette à ruban (trophy, idée 4).
- Les deux presets sont livrés dans la liste du kit et dans `presets/`.

## v0.15 · 12 décembre 2026

- Fiche plante alignée sur l'app : tuiles Lumière, Eau, Entretien, Croissance. La tuile Température, qui n'existait pas, est retirée ; Croissance reçoit la pousse en trois étapes (p2b, idée 3, expressive), comme dans l'app. Preset « DA icônes v2 » et sa liste mis à jour en conséquence.
- Écrans signalés quand ils n'existent pas encore dans l'app (fin du replacement RA, célébration).
- Dette mise à jour après la refonte : mode daltonien inactif, couleurs sans jeton, barre d'onglets sous iOS 26, onglet Achats, icônes p2b en sombre ; les pages du guide passent en résolu.
- Récapitulatif de ce qui est appliqué dans l'app (#891 à #895).

## v0.16 · 12 décembre 2026

- Icônes régénérées avec les deux nouveautés de la pipeline : variante sombre `__dark` de chaque SVG, utilisée automatiquement par le kit en thème sombre ; recadrage `--trim` (dessin sur 56 px de 64, sauf v3-tile).
- 7 488 SVG dans `icons/sets/`. Le pack `presets/DA-icones-v2/` contient les paires claire et sombre de chaque icône retenue.

## v0.17 · 13 décembre 2026

- RA, à partir des tests sur iPhone du 13/12 (captures du build de dev en « avant ») :
  - nouveaux écrans « mesurer l'exposition », « tracer le jardin à la création » (deux états), « toucher une plante », « confirmer le placement » ;
  - « confirmer le placement » : fantômes translucides et états en mots (À sa place, À vérifier, Hors du nouveau tracé) à la place des sphères de couleur ; emplacement relatif, pas de points cardinaux ;
  - couleur guide unique de la RA, #3D7749 avec liseré blanc, pour le réticule prêt, les tracés et leurs coins ; création et retracé ont le même rendu ;
  - consigne sous le réticule selon ce qu'on vise (surface libre, plante visée, plante sélectionnée, tracé), en verre clair et texte foncé ;
  - une seule action principale à la fois au tracé : « Ajouter un point » puis « Valider le tracé » ;
  - carte de sélection : nom commun, jamais le nom produit ; anneau centré sous la base du pot, diamètre ≈ pot × 1,3.
- Preset « DA icônes v2 » : fiche.temperature retiré (la tuile n'existe pas dans l'app).


## v0.18 · 13 décembre 2026

- Section 8 « Gratification et retours » refaite à partir de l'inventaire du code du 13/12 (20 vibrations dans 8 fichiers, aucun point central, aucun son) :
  - barème en cinq niveaux : rien, sélection et pose, validation, refus, jalon ; un jeton par événement (choix, planteSelectionnee, plantePosee, coinAjoute, traceValide, enregistre, refus, echec, jardinCree…) ;
  - pour chaque jeton : haptique iOS, son (rare, seulement la célébration et peut-être la pose), équivalent visible ou VoiceOver, et ce que fait le code aujourd'hui ;
  - architecture : point central ArboreFeedback, prepare() au début du geste, déclenchement dans l'action, délai minimum par jeton, Core Haptics avec repli, journal en debug ;
  - réglages « Vibrations » et « Sons » dans Profil › Accessibilité ;
  - retiré : la récompense de série, annuler/rétablir qui vibraient ; un refus n'est plus une erreur.

## v0.19 · 14 décembre 2026

- Questionnaire : écran « recherche des plantes » animé, avec un texte d'étape qui change même quand les animations sont réduites (#915) ; « Notre IA » remplacé par une phrase exacte (calcul par règles).
- Jardin suggéré : « Tout sélectionner », rien de coché au départ (décision du 7/12), bouton principal qui compte les plantes.
- Nouvel écran « RA · plantes à placer » : file des plantes cochées au-dessus du dock, pose une à une avec consigne nommée, « Passer », entrée en RA dès le premier modèle prêt, file enregistrée avec le jardin.

## v0.20 · 14 décembre 2026

- Nouvel écran « Mon jardin · Plan, avec plusieurs plantes » (trois états) : cadrage ajusté au jardin, contour vert guide avec liseré blanc, quadrillage de 50 cm et barre d'échelle, chaque plante en cercle à sa taille adulte avec sa photo, étiquettes masquées quand elles se gênent, alerte « plantes trop serrées » (zone hachurée et texte avec la distance à ajouter, « Ajuster en RA »), fiche courte au toucher. Un seul titre, barre d'onglets qui ne recouvre plus les cartes.
- Jardin suggéré : bouton « Retour » secondaire (repris de #915).

## v0.21 · 14 décembre 2026

- Plan 2D, après un premier essai sur iPhone avec 7 plantes :
  - « Recentrer » remplace « ⤢ » : icône de visée, et le bouton n'apparaît qu'après un pincement ou un déplacement (plan déjà cadré, il n'avait aucun effet) ;
  - largeur adulte absente mais catégorie de taille connue : cercle estimé en pointillés (petite 30 cm, moyenne 60 cm, grande 120 cm), « Taille adulte estimée » dans la fiche courte ; l'alerte « trop serrées » ne compare toujours que des diamètres connus ;
  - une étiquette qui recouvre le cercle d'une autre plante est masquée, sauf celle de la plante touchée ;
  - fiche courte opaque ; « Voir la fiche » ouvre la fiche complète ;
  - plus de tracé des zones de plantation, qui doublait le contour d'un trait pâle décalé.

## v0.23 · 22 décembre 2026

- Section 9 : couleurs et tailles pour les défauts d'accessibilité A24, A31 et A33, proposées le 21, validées le 22 et appliquées dans l'app :
  - `placeholder` clair passe de #9B9F98 (2,69 sur carte) à #646A61 (5,56) ; sombre inchangé ;
  - pastilles de Soins en couleurs de texte : `dangerText`, nouveau `infoText` (#2A6F8C, sombre #6FB3D2), `successText` ;
  - jours hors du mois en `textMuted` plein et graisse normale : ils restent touchables, donc soumis à 4,5 ;
  - jardin suggéré : sous-titres en `textSecondary`, scores en `successText`, nouveau `warningText` (#A35A00, sombre #E0A040) et `dangerText` ;
  - boutons destructifs sur le nouveau `dangerFill` #B4433E dans les deux thèmes (blanc à 5,51) ;
  - cercle de choix non coché en `fieldBorder` (4,0 sur carte) ;
  - fiche plante : tuiles des essentiels sur une colonne aux tailles Accessibilité ; recherche du catalogue en police du corps, sur plusieurs lignes et sans loupe aux tailles Accessibilité.
- Texte d'exemple vérifié en capture à côté d'un champ rempli, dans les deux thèmes : différence nette, sans italique.

## v0.24 · 27 décembre 2026

- Section 9, tableau des plafonds, et écran « Mon jardin · Plan » : aux tailles Accessibilité, dès `accessibility1`, les noms quittent le plan. Chaque plante y porte un numéro (pastille vert principal, chiffre blanc, plafonné à `xxxLarge` comme les noms) et une légende sous le plan, avant l'alerte « plantes trop serrées », donne le numéro et le nom de chaque plante, en texte de contenu sans plafond. Aucun nom ne disparaît aux tailles Accessibilité (A29). Validé par Antonin le 27 décembre sur capture.
- Numéros dans l'ordre de lecture du plan (de haut en bas, puis de gauche à droite) ; VoiceOver lit « 1. Géranium-lierre » sur la photo.
- Au texte par défaut et jusqu'à `xxxLarge`, la règle des étiquettes (v0.20, v0.21) ne change pas : une étiquette qui en gêne une autre est masquée, le nom s'affiche au toucher.

## v0.25 · 27 décembre 2026

- Section 9, tableau des plafonds : sixième plafond, pour un symbole SF posé dans un rond ou une pastille de taille fixe. Il grandit avec le texte jusqu'à ce que son dessin occupe 72 % du cadre (mesuré sur le symbole lui-même), jamais sous sa taille par défaut. Sans ce plafond, « ≡ », « ••• », la croix de fermeture ou la pastille de la photo du profil se faisaient rogner en AX5 (A35, trouvé le 27 décembre sur les captures d'A29). Dans le code : `ArboreFont.icon(_:size:weight:inside:)`.
- Boutons d'en-tête du jardin : zone de toucher de 44 pt autour du rond de 42 pt.
