# Audit d'accessibilité de l'app iOS (synthèse)

Synthèse de l'audit d'accessibilité mené du **21 au 22/12/2026**, avec le statut au **24/12/2026**. Elle reprend le texte de la preuve 26 du dossier ; la preuve elle-même, avec ses captures et le tri des alertes, est hors du dépôt.

> Les défauts de cet audit sont numérotés **A17 à A34**. Les constats de l'audit de sécurité du serveur ([`AUDIT_SECURITE.md`](AUDIT_SECURITE.md)) sont numérotés SEC-01 à SEC-17 : les deux séries sont indépendantes.

## Méthode

1. **Audit automatique d'Xcode** (`performAccessibilityAudit`, tous types d'alertes), au simulateur iPhone 17 Pro sous iOS 26.2, sur un jardin factice qui n'envoie rien au réseau. Chaque écran est audité deux fois : au texte par défaut, puis à la plus grande taille Accessibilité (AX5). Les alertes sont ensuite triées à la main, d'après les captures : vrai défaut, faux positif, choix assumé ou non attribuable.
2. **Vérification d'affichage** : un script photographie chaque écran en clair et en sombre, au texte par défaut et agrandi, et signale les textes coupés et les écarts avec le UI Kit.
3. **Parcours VoiceOver sur un iPhone réel**, le 21/12 : libellés, états annoncés (« sélectionné »), ordre de lecture.
4. **Après chaque correction**, l'audit automatique est relancé sur les écrans touchés, avec les mêmes règles de tri.

## Résultats de la première passe (21/12/2026)

- **602 alertes sur 29 écrans** : 129 attribuées à un vrai défaut (98 au texte par défaut, 31 en AX5), 381 faux positifs, 72 choix assumés, 20 non attribuables.
- Ces 129 alertes relèvent de **17 défauts** (A17 à A33) : 6 de gravité haute, 7 moyenne, 4 faible, sur 13 écrans.
- Le parcours VoiceOver sur iPhone en a ajouté **un** : A34, gravité haute. Dans le questionnaire, des appuis répétés sur « Continuer » sautaient des étapes, jusqu'au scan obligatoire.
- Sur iPhone, tous les libellés et états vérifiés avec VoiceOver fonctionnaient : champs de connexion, bouton de l'assistant, onglets, jours du calendrier.
- **Total : 18 défauts.**

## Corrections

| PR | Défauts | Ce qui change |
|---|---|---|
| #964 | A17 à A22 | champs sans nom, bouton de l'assistant sans nom, calendrier coupé en AX5, onglets et jours qui ne réagissaient que sur le texte, textes coupés, choix de style qui se chevauchaient |
| #965 | A34 | un appui n'avance que d'une étape ; le scan ne se saute plus |
| #971 | A23, A25, A26, A27, A30 en partie | titres marqués comme titres, icônes décoratives masquées, bouton grisé annoncé comme désactivé, libellés complets ; lecture regroupée de la compatibilité, rôle pour « À placer » |
| #972 | A28, A32 | zones de toucher de 44 pt, bouton d'affichage du mot de passe |
| #970 | A24, A31, A33 | contrastes à 4,5 pour le texte et 3 pour les contours, couleurs du UI Kit v0.23, recherche du catalogue lisible en AX5 |
| #978 | hors liste | bouton flottant de Soins : nom pour VoiceOver (« Créer une routine »), icône qui tient en AX5, marge du bas de la liste calculée sur sa taille |

Chaque correction est couverte par des tests d'interface ou des tests unitaires. Toutes sont dans la **1.1.2**, soumise à Apple le 22/12/2026 et publiée sur l'App Store, et dans la 1.1.3.

## Statut au 24/12/2026

- **16 défauts corrigés sur 18.** Restent ouverts :
  - **A29** : sur le plan du jardin, l'alerte de proximité, « Ajuster en RA », les noms et l'échelle ne grandissent pas avec la taille du texte. **Corrigé sur `dev` le 27/12/2026 (PR #1018), pas encore publié** : la 1.1.3 en vente a toujours le défaut. Aux tailles Accessibilité, chaque plante porte un numéro sur le plan et une légende sous le plan donne tous les noms (UI Kit v0.24) ; la vérification d'affichage contrôle désormais par OCR que chaque nom se lit ;
  - **une partie d'A30** : « fermer le pop-up » lu deux fois. Doublon relevé par l'audit au simulateur, non confirmé sur iPhone, gravité faible, laissé en l'état faute de temps.
- **Alertes attribuées à un vrai défaut, sur les 13 écrans concernés** : de **129 à 18** (de 98 à 11 au texte par défaut, de 31 à 7 en AX5), chaque écran remesuré après la dernière correction qui le touche. Ces 18 alertes se répartissent ainsi :
  - 15 pour A29, sur le plan ;
  - 2 « texte coupé » sur la feuille d'acceptation en invité : la capture montre le texte entier, l'outil mesure pendant l'ouverture de la feuille ;
  - 1 contraste sur Soins (2,78), sur une pastille à moitié sous le bouton flottant au moment de la capture ; les pastilles voisines identiques mesurent 4,56.
- Le texte d'exemple des champs se distingue d'un texte saisi : contraste 5,56 contre 16,5 en clair, 7,02 contre 16,1 en sombre.

## Défauts trouvés après l'audit

Trouvés le **27/12/2026** sur les captures de la correction d'A29 (plan du jardin, texte par défaut et AX5), **après les deux passes de l'audit** (audit automatique du 21 au 22/12 et parcours VoiceOver du 21/12). A37 a été relevé le même jour, à la relecture de la correction d'A35. Ils ne changent pas les totaux ci-dessus : 18 défauts pour l'audit, A17 à A34.

| Défaut | Gravité | Écrans | Constat | Correction |
|---|---|---|---|---|
| **A35** | moyenne | en-tête du jardin (Plan et Soins), Soins, boutique, profil, réglages, assistant, liste des jardins, profil de l'espace, création de routine, mot de passe oublié | en AX5, un symbole SF dans un rond ou une pastille de taille fixe grandissait sans plafond et se faisait rogner : « ≡ » et « ••• » de l'en-tête du jardin, pastille de la photo du profil, croix de fermeture, goutte de la carte « Arroser » de Soins… 33 sites relevés en mesurant chaque symbole à sa taille AX5 | le symbole grandit jusqu'à occuper 72 % du cadre, jamais plus (UI Kit §9 v0.25) ; boutons d'en-tête du jardin à 44 pt de zone de toucher. Test : `IconesDansUnCadreTests`, rouge sans la correction |
| **A36** | faible | plan du jardin, fiche courte d'une plante | au texte par défaut, « Taille adulte estimée : Ø 30 cm… » perdait la hauteur de la plante : la ligne était mesurée sur une seule ligne et tronquée, dans les quatre langues | la ligne passe à la suite. Test : `PlanFicheCourteUITests` (français, anglais, allemand, espagnol), rouge sans la correction ; la vérification d'affichage cherche désormais les textes coupés dans la fiche ouverte |
| **A37** | moyenne | fiche courte du plan, assistant (historique et conversation), Soins (calendrier), profil, liste des jardins, pages de réglages, mot de passe oublié | des boutons ronds réagissaient sur leur seul dessin, sous les 44 pt annoncés par le UI Kit : croix de la fiche (24 pt), retirer la photo du chat (28), mois précédent et suivant (34), photo du profil (36), retour du chat (38), photo du chat et retour de la liste des jardins (40), croix des réglages, du mot de passe oublié, fermer et nouvelle conversation du chat (42). Six d'entre eux n'avaient pas de nom : VoiceOver lisait « Caméra », « Fermer » ou « Ajouter », le nom du symbole. En AX5, les initiales du profil touchaient le bord de leur rond | zone de toucher de 44 pt sans changer le dessin ni décaler la mise en page (captures identiques au pixel au texte par défaut), aucune zone n'en recouvrant une autre ; noms VoiceOver en français, anglais, allemand et espagnol ; 12 pt de marge autour des initiales. Test : `ZonesDeToucher44UITests` (7 tests, 30 assertions rouges sans la correction) |

Statut : corrigés sur `dev`, pas encore publiés ; la 1.1.3 en vente a toujours les trois défauts.

## Limites

- L'audit automatique et la vérification d'affichage sont faits **au simulateur**, pas sur un iPhone.
- L'audit d'Apple ne donne pas de gravité : elle a été **attribuée par l'équipe**.
- En AX5, l'audit de l'écran Soins ne se termine pas (la boucle est dans le contrôle d'Apple) : cet écran a été relu sur captures.
- L'audit automatique n'a pas été repassé après la PR #978 ; le bouton est vérifié par un test d'interface et sur captures en AX5.
- L'iPhone du parcours VoiceOver affichait l'app en anglais : les libellés français n'ont pas été écoutés.
- Le parcours VoiceOver sur iPhone **n'a pas été refait** après les PR #971, #972, #970 et #978.

## Documents liés

- [`PLAN_ASSURANCE_QUALITE.md`](PLAN_ASSURANCE_QUALITE.md) : indicateurs de qualité, dont l'accessibilité
- [`../fr/testing/ios.md`](../fr/testing/ios.md) : tests d'interface de l'app
- [`../design-system/index.html`](../design-system/index.html), section 9 : règles d'accessibilité du UI Kit
