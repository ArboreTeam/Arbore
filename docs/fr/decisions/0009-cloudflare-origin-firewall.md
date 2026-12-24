# ADR 0009 — Cloudflare devant le serveur, et une origine qui n'accepte que Cloudflare

- **Statut** : Accepted
- **Date** : 2026-09-05 (règles versionnées dans le dépôt, PR #402) ; complétée le 2026-12-23 pour l'IPv6 (PR #991, promue par #993)
- **Décideurs** : Équipe Arbore

## Contexte

Le back et le site web tournent sur un seul VPS. Le trafic public passe par Cloudflare (proxy, TLS « Full (strict) » avec un certificat d'origine Cloudflare). Tant que l'origine reste joignable directement, Cloudflare peut être contourné : son filtrage, son TLS et le masquage de l'adresse ne servent plus à rien.

Le trafic vers un conteneur ne traverse pas la chaîne `INPUT` de l'hôte mais `FORWARD`, par `DOCKER-USER`. Filtrer `INPUT` seul laisserait l'origine ouverte dès qu'un service publierait un port, sans aucun symptôme.

L'audit de sécurité interne du 2026-12-23 ([constat SEC-03](../../rncp/AUDIT_SECURITE.md)) a montré que l'entrée IPv6 de l'hôte n'était pas filtrée du tout.

Facteurs de décision :

- un seul point d'entrée HTTP(S) ;
- une configuration versionnée et réappliquée à chaque déploiement, sans réglage fait à la main sur la machine ;
- ne jamais couper l'accès SSH ni le trafic de retour des conteneurs ;
- suivre les plages d'adresses de Cloudflare quand elles changent.

## Décision

- **`:80` et `:443` n'acceptent que les plages Cloudflare** (et la boucle locale), par la chaîne `CF-HTTP` accrochée à `INPUT`.
- **Le trafic externe vers un conteneur passe par une liste blanche** : la chaîne `ARBORE-EXT` dans `DOCKER-USER` laisse passer les connexions établies, puis `:80` et `:443` depuis Cloudflare, et rejette le reste. Elle renvoie par `RETURN`, pas `ACCEPT`, pour ne pas court-circuiter les règles de Docker.
- **L'entrée IPv6 de l'hôte est filtrée** par la chaîne `ARBORE-IN6`, en tête d'`INPUT` : boucle locale, connexions établies, ICMPv6 et `:22` passent, le reste est rejeté. La politique par défaut reste `ACCEPT`, pour qu'une erreur dans ce bloc ne puisse pas fermer la machine.
- **Les plages Cloudflare se mettent à jour seules** : `cf-update-ranges.timer` chaque semaine télécharge, valide, sauvegarde, applique, vérifie `/health` et revient en arrière si la santé échoue.
- Tout est dans `ops/` et installé par `deploy.sh` (`ops/sbin/cf-http-firewall.sh`, `ops/sbin/cf-update-ranges.sh`, unités systemd).

## Conséquences

### Positives

- L'origine n'est joignable en HTTP(S) que par Cloudflare.
- La limitation de débit de nginx peut se fonder sur l'en-tête `CF-Connecting-IP` : seul Cloudflare joint nginx, donc l'en-tête n'est pas falsifiable par un tiers.
- Changer de serveur revient à changer l'adresse d'origine chez Cloudflare, sans changer l'adresse publique.

### Négatives

- Dépendance à Cloudflare : une panne de Cloudflare rend le service injoignable.
- `:22` reste ouvert à toutes les origines, en IPv4 et en IPv6 (protégé par l'authentification par clé et fail2ban, posés le 2026-12-23).
- Un changement de plages chez Cloudflare non récupéré bloquerait une partie du trafic jusqu'au passage suivant du timer.

## Alternatives considérées

- **Filtrer seulement `INPUT`** — écarté : le trafic vers un conteneur ne le traverse pas.
- **`ACCEPT` dans `DOCKER-USER`** — écarté : terminal pour tout le hook `FORWARD`.
- **Politique IPv6 `DROP` par défaut** — écarté : une erreur pourrait couper la machine ; retirer la chaîne `ARBORE-IN6` suffit à revenir en arrière.

## Liens

- [Vue de déploiement — réseau et pare-feu d'origine](../architecture/05-infrastructure.md)
- [VPS Bootstrap](../operations/vps-bootstrap.md)
- [`ops/README.md`](../../../ops/README.md)
- [PR #402](https://github.com/ArboreTeam/Arbore/pull/402), [PR #991](https://github.com/ArboreTeam/Arbore/pull/991), [PR #993](https://github.com/ArboreTeam/Arbore/pull/993)
