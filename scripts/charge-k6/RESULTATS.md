# Résultats du test de charge k6 — back Arbore, en local

**Mesuré le 23/12/2026, de 12 h 21 à 12 h 28 (heure de Paris), sur le Mac de développement**, avec le scénario `scenario.js` tel quel. Aucune requête n'est sortie de la machine (voir « Isolement vérifié »). Aucune donnée réelle n'a été utilisée.

## En bref

| Mesure | Résultat |
|---|---|
| **Capacité de `/health`** | **300 requêtes/s tenues sans dégradation**, le plafond du scénario. Médiane 1,04 ms, p95 2,09 ms, 0 erreur sur 49 799 requêtes, aucune itération abandonnée. Le point de rupture **n'a pas été atteint** |
| **`GET /plants?lang=fr`** (72/min) | **p50 13,9 ms, p95 20,0 ms** (max 37,8 ms). 361 requêtes, 0 erreur, 123 plantes dans chaque réponse |
| **`GET /gardens`** (36/min) | **p50 4,2 ms, p95 11,3 ms** (max 31,8 ms). 181 requêtes, 0 erreur |
| **Limiteur pendant la rafale** (300 requêtes en 1 min) | **120 acceptées, 180 refusées en 429**, exactement la limite de 120/min. Aucune 5xx. Refus rapides : p50 2,5 ms, p95 3,5 ms |
| **Seuils du scénario** | **8 sur 8 respectés** ; 51 002 vérifications réussies, 0 échec |

## Conditions

| Élément | Valeur |
|---|---|
| Machine | MacBook Air 15 pouces M2 (Mac14,15), 16 Go, macOS 27.2.1 |
| Back | Commit `d82370db` (`dev`, 1.1.2), compilé pour Linux arm64, lancé dans un conteneur OrbStack (8 CPU, 8 Go) |
| Base | MongoDB 7.0.50 jetable en conteneur, base `arbore_k6`, remplie par `seed.js` : 123 plantes et 20 jardins **synthétiques** |
| Outil | k6 v2.4.0 (installé par Homebrew), natif sur le Mac |
| Durée | 7 min 30 s, 50 641 requêtes au total |

**Lancement du back, comme prévu, avec une différence.** Dossier de travail vide, aucun `.env`, environnement vidé par `env -i`, 7 variables seulement : `PATH`, `HOME`, `GIN_MODE=test`, `PORT`, `MONGODB_URI`, `MONGODB_DB`, `ARBORE_API_KEY` (une valeur inventée). Le journal du back confirme :
- « .env not loaded » ;
- « Sentry désactivé » ;
- « auth Firebase désactivée (dev only) » ;
- aucune clé Mistral.

La différence : le back tourne dans un **conteneur** et non directement sur le Mac. Le code n'accepte qu'un port, pas une adresse d'écoute : lancé sur le Mac, il aurait écouté sur toutes les interfaces, donc été joignable depuis le réseau local. En conteneur, son port n'est publié que sur **127.0.0.1**, comme celui de MongoDB.

## Isolement vérifié

Pendant tout le test, un relevé toutes les 5 s des connexions TCP du back (67 relevés, lus dans `/proc/net/tcp` et `/proc/net/tcp6`) n'a trouvé **que deux sortes de connexions** :
- vers MongoDB (`:27017`), sur le réseau privé du test ;
- depuis la passerelle de ce réseau, c'est-à-dire les clients k6 arrivant par la publication sur 127.0.0.1.

**Aucune adresse hors de ce réseau** : rien vers Atlas, Firebase, Sentry, Mistral ni Internet.

`scenario.js` refuse par ailleurs toute cible autre que `http://127.0.0.1`, et `seed.js` toute base autre que `127.0.0.1/arbore_k6`. Les deux gardes ont été testées.

**Ménage fait** : conteneurs, réseau Docker et les 8 volumes anonymes créés par l'image `mongo:7` supprimés ; binaires supprimés ; les ports 18080 et 27017 sont libres. Aucun autre conteneur de la machine n'a été touché.

## Détail par phase

### A. Socle — `GET /health`, montée de 10 à 300 requêtes/s

| Statistique | Valeur |
|---|---|
| Requêtes | 49 799 (le nombre exact prévu par la rampe : aucune n'a été abandonnée faute de capacité) |
| Médiane | 1,04 ms |
| p90 | 1,77 ms |
| p95 | 2,09 ms (seuil < 50 ms) |
| p99 | sous 150 ms (seuil respecté ; la valeur exacte n'est pas dans le résumé exporté) |
| Maximum | 55,2 ms |
| Erreurs | 0 (seuil < 0,1 %) |
| CPU du conteneur du back | 14 à 15 % au palier de 300 requêtes/s ; mémoire de 15 à 29 Mo |

**Lecture :** à 300 requêtes/s, le back utilise environ 15 % d'un conteneur à 8 CPU. Sa capacité sur cette route est donc nettement au-dessus de 300 requêtes/s. Je ne cite pas de chiffre au-delà : il n'a pas été mesuré. Pour le trouver, il faudrait une rampe plus haute, ce qui sort du scénario validé.

### B. Catalogue — `GET /plants?lang=fr`, 72 requêtes/min pendant 5 min

| Statistique | Valeur |
|---|---|
| Requêtes | 361, toutes en 200, chacune avec ses 123 plantes |
| Médiane (p50) | **13,9 ms** |
| p90 | 18,3 ms |
| p95 | **20,0 ms** (seuil < 250 ms) |
| Maximum | 37,8 ms |

Chaque réponse fait environ 334 Ko : 123 plantes synthétiques avec deux traductions de 400 caractères. La taille du catalogue réel n'a pas été mesurée, pour ne pas interroger la production. Elle peut différer.

### C. Jardins — `GET /gardens`, 36 requêtes/min pendant 5 min, en même temps que B

| Statistique | Valeur |
|---|---|
| Requêtes | 181, toutes en 200 (20 jardins par réponse) |
| Médiane (p50) | **4,2 ms** |
| p90 | 8,2 ms |
| p95 | **11,3 ms** (seuil < 150 ms) |
| Maximum | 31,8 ms |

### Limite — rafale de 5 requêtes/s sur `/plants` pendant 1 min (300 requêtes)

| Statistique | Valeur |
|---|---|
| Réponses 200 | **120** |
| Réponses 429 | **180** |
| Autres codes | aucun (pas de 5xx, pas d'erreur réseau) |
| Latence des 429 | médiane 2,5 ms, p95 3,5 ms (seuil < 20 ms), max 6,9 ms |

**Lecture :**
- Le limiteur de l'API authentifiée accepte **exactement** les 120 requêtes de sa fenêtre d'une minute, puis refuse tout le reste.
- Un refus coûte environ 5 fois moins qu'une réponse normale du catalogue (2,5 ms contre 13,9 ms) : sous la rafale, le back ne fait pas de travail inutile.
- La rafale a commencé 90 s après la fin de B et C, donc sur une fenêtre neuve. Elle n'a eu que 8 utilisateurs virtuels simultanés au plus : c'est un test de justesse du limiteur, pas de forte concurrence.

## Limites de la mesure

À écrire dans le dossier telles quelles :

1. **C'est le Mac qui est mesuré, pas le VPS.**
   - k6 et le back partagent la même machine.
   - Le trajet Mac → conteneur ajoute la traversée de la publication de port d'OrbStack.
   - La production a 4 vCPU et passe par Cloudflare puis nginx, ce que ce test ne reproduit pas.
2. **Base locale et synthétique.** MongoDB est sur la même machine, sans réseau jusqu'à Atlas. En production, chaque lecture ajoute l'aller-retour vers Atlas, qui n'a pas été mesuré. Les latences de `/plants` et `/gardens` sont donc des **minima**.
3. **Un seul utilisateur.** Sans Firebase, toutes les requêtes portent le même uid. La charge de B et C est donc plafonnée par le limiteur (108/min au total, sous les 120 permis). Ce test **ne mesure pas** la capacité de `/plants` et `/gardens` au-delà de 120 requêtes/min. Il aurait fallu l'une des deux options du README, non retenues.
4. **Journalisation par requête.** En mode « auth désactivée », le back écrit un avertissement à chaque requête authentifiée, ce qui ajoute un peu de travail sur B, C et la rafale. La production n'a pas ce coût.
5. **Une seule passe.** Les chiffres ne sont pas une moyenne de plusieurs passes ; une seconde passe donnerait leur dispersion.
6. **`seed.js` corrigé avant la mesure.** Sa garde lisait `db.getMongo().host`, que mongosh ne fournit pas. Elle lit maintenant l'URI de connexion et refuse tout autre hôte que 127.0.0.1. La correction a été vérifiée (refus sur une autre base). Le scénario `scenario.js` est inchangé.

## Incident pendant la préparation

Une première tentative montait le binaire depuis le Bureau dans le conteneur. macOS protège le Bureau : OrbStack s'est bloqué sur la lecture, puis s'est arrêté. Il a fallu le relancer.

Le test a ensuite été refait **depuis le début**, en copiant le binaire dans le conteneur au lieu de le monter. Aucune requête de k6 n'avait été envoyée pendant la tentative bloquée.

La demande de macOS « OrbStack souhaite accéder au dossier Bureau » n'est pas nécessaire et peut être refusée.

## Fichiers bruts

Les sorties brutes de la passe (`resultat-k6.json`, `k6.txt`, relevé des connexions et de la consommation toutes les 5 s) ne sont pas versionnées : elles contiennent les adresses du réseau privé de test. Une nouvelle passe les régénère dans le dossier de travail.
