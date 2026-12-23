# `ops/nginx/` — configuration du reverse-proxy

Appliquée par `deploy.sh` vers `/etc/nginx/conf.d/`, validée par `nginx -t`
**avant** rechargement. Une configuration invalide interrompt le déploiement
sans toucher au service en cours.

## Contenu

| Fichier | Installé vers | Rôle |
|---|---|---|
| `00-journaux-anonymes.conf` | `/etc/nginx/conf.d/` | `map` qui tronquent les IP journalisées : /24 en IPv4, /48 en IPv6, `-` sinon (politique de confidentialité 2.7) |
| `arbore.conf` | `/etc/nginx/conf.d/` | `api.arbore.app` → back de prod |
| `arbore-dev.conf` | `/etc/nginx/conf.d/` | `api-dev.arbore.app` → back de dev |
| `web.conf` | `/etc/nginx/conf.d/` | `web.arbore.app` → web de prod |
| `generator.conf` | `/etc/nginx/conf.d/` | `generator.arbore.app` → atelier 3D |
| `racine/nginx.conf` | `/etc/nginx/nginx.conf` | Configuration racine : son `log_format main` écrit les variables tronquées de `00-journaux-anonymes.conf` |

**`racine/nginx.conf` est dans un sous-dossier exprès.** `deploy.sh` installe
chaque `*.conf` de ce dossier dans `conf.d/`. Un `nginx.conf` complet posé là
(avec ses blocs `events` et `http`) ferait échouer `nginx -t`.

**Les deux fichiers de journalisation vont ensemble.** Le `log_format` de
`racine/nginx.conf` sans les `map` de `00-journaux-anonymes.conf` fait échouer
`nginx -t` (variables inconnues). À l'inverse, les `map` sans ce `log_format`
ne servent à rien, et les journaux contiennent les adresses complètes. Ils ont
été posés à la main le 2026-12-22, puis remis dans le dépôt pour qu'une machine
refaite par `deploy.sh` garde des journaux tronqués.

À la restauration (`nginx -t` en échec), `deploy.sh` remet aussi l'ancien
`nginx.conf`.

## Ce qui n'est PAS ici

Les **certificats** `/etc/ssl/cloudflare/origin.{pem,key}` — ce sont des
secrets, et ils restent hors dépôt. Une machine neuve doit les recevoir avant
que les blocs `listen 443` ne fonctionnent ; nginx refusera de démarrer sinon.

C'est le troisième geste manuel d'une migration, après l'installation de Docker
et la pose de la clé age.
