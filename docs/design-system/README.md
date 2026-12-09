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
