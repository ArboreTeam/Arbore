# Arbore UI Kit

La direction artistique d'Arbore, versionnée avec le code.

- **`index.html`** : le kit visuel. S'ouvre directement dans un navigateur (double-clic sur Mac), sans serveur ni connexion. Bouton en haut à gauche pour passer du thème clair au thème sombre.
- **`icons/`** : les icônes Fluent Emoji utilisées dans le kit (licence MIT, `icons/LICENSE-FluentEmoji.txt`).
- **`CHANGELOG.md`** : ce qui change d'une version à l'autre.

## Où le ranger dans le dépôt

`docs/design-system/`, à côté du code. Le kit évolue dans les mêmes PR que l'interface : une PR qui ajoute ou modifie un composant met à jour le kit et le journal.

## La source de vérité

Pour le code, ce sont les jetons Swift (`DesignSystem/ArboreDesignSystem.swift`). Le bloc `:root` en tête de `index.html` en est la copie : si l'un change, l'autre change dans la même PR.

## Les versions

`v0.x` tant que l'équipe valide les propositions (marquées « à valider » dans la page). `v1.0` quand le kit décrit l'app réellement livrée.

## Importer les icônes dans l'app

Les icônes de l'app viennent d'un **preset** exporté du kit (`presets/DA-icones-v2.json`, format `arbore-icon-preset`, version 2) et du dossier de même nom à côté (`presets/DA-icones-v2/`, qui porte les SVG et `liste-icones.csv`). `scripts/import-icons.mjs` les verse dans l'app, sans dépendance (Node 18 ou plus) :

```sh
# Voir ce qui changerait (n'écrit rien, code de sortie 1 s'il y a un écart)
node scripts/import-icons.mjs docs/design-system/presets/DA-icones-v2.json --check

# Appliquer
node scripts/import-icons.mjs docs/design-system/presets/DA-icones-v2.json

# Mettre à jour seulement les icônes déjà dans le catalogue, sans en ajouter
node scripts/import-icons.mjs docs/design-system/presets/DA-icones-v2.json --existing-only

# Prendre les SVG manquants dans une sortie du pipeline d'icônes (option répétable)
node scripts/import-icons.mjs <preset.json> --pipeline assets-pipeline/output-v4-full/p2b
```

Il écrit trois choses, et rien d'autre :

- un imageset par icône dans `ArboreUi/ArboreUi/Assets/Assets.xcassets/Icons` : SVG, « Preserve Vector Data », rendu « original », nommé `patte__concept__idée__variante` ;
- la variante sombre : si `<nom>__dark.svg` existe à côté du SVG source (le pipeline les produit sous ce nom), elle est posée dans l'imageset avec l'apparence « Dark » ;
- les constantes de `ArboreIcons` (`DesignSystem/ArboreIcon.swift`) qui manquent, dans un bloc « Importées du kit » en fin d'énumération. Les constantes existantes ne sont pas touchées ; pour donner un nom métier à une icône importée, déplace sa constante dans le groupe qui lui correspond.

Les icônes à importer sont celles du preset (surcharges par concept et par emplacement) et celles de `liste-icones.csv`. Le SVG est cherché d'abord dans le dossier d'export du preset, puis dans chaque `--pipeline`. Avec `--prefer-pipeline`, l'ordre s'inverse : le SVG du pipeline (recadré, avec sa variante sombre `__dark.svg` à côté) remplace celui du kit. Avec `--refresh-catalog`, les imagesets déjà au catalogue mais absents du preset sont rafraîchis eux aussi, sans recevoir de constante. Le script est idempotent, ne supprime jamais rien (une icône sortie du preset reste dans le catalogue jusqu'à ce que quelqu'un la retire), et s'arrête avant toute écriture si le preset n'est pas à la bonne version ou si un SVG manque.

Tests : `node --test scripts/import-icons.test.mjs`.
