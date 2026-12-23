# C4 — Niveau 3 : Composants Backend

Cette vue ouvre le container **Backend API** (Go 1.26 + Gin) et expose ses modules principaux.

Le code est organisé autour d'un `main.go` (**3 030 lignes**, `wc -l` au 2026-11-13) regroupant déclarations de types, handlers et bootstrap, complété par :

- `middleware/` pour l'authentification et l'autorisation — `api_key.go`, `firebase_auth.go`, `roles.go`, `security.go` ;
- des fichiers spécialisés — `config.go`, `secrets.go`, `crypto.go`, `apple_revocation.go`, `setdefault.go`, `indexes.go`, `httplogging.go`, `observability.go`, `account_cleanup.go`, `climate.go` ;
- la **couche IA** — `llmprovider.go`, `mistral_provider.go`, `llm_throttle.go`, `catalog_context.go`, `httphardening.go`, `promptsafety.go`, `diagnose_normalize.go` ;
- le **stockage des assets** — `storageprovider.go`, `storage_s3.go`, `storage_guard.go`.

Pour la vue d'ensemble des containers, consulter [`02-containers.md`](02-containers.md). Pour les composants côté iOS et web, consulter [`03-components-ios.md`](03-components-ios.md) et [`03-components-web.md`](03-components-web.md).

## Topologie en couches

```mermaid
flowchart TB
    client["📱 Client iOS / 🌐 Web<br/>(HTTPS)"]

    subgraph backend["⚙️ Backend API (Go / Gin)"]
        direction TB
        public["Routes publiques<br/>/health · GET /models/thumbnails/:filename"]
        apikey["Groupe API-key-only<br/>(APIKeyMiddleware) · GET /config"]
        protected["Groupe protégé<br/>(APIKeyMiddleware + FirebaseAuthMiddleware)"]
        handlers["Handlers HTTP<br/>users · plants · gardens · consents · models · assistant IA"]
        access["Accès données + clients externes<br/>(driver MongoDB · crypto · apple)"]
        storage["StorageProvider + garde<br/>(filesystem · R2 / S3 / MinIO)"]

        apikey --> handlers
        protected --> handlers
        handlers --> access
        handlers --> storage
    end

    mongo[("[System Ext]<br/>MongoDB Atlas")]
    firebase_admin["[System Ext]<br/>Firebase Admin SDK"]
    apple["[System Ext]<br/>Apple ID (SIWA)"]
    llm["[System Ext]<br/>Fournisseur IA<br/>(Mistral AI, UE)"]
    storage_ext[("Disque du VPS<br/>arbore-data/models-<env>")]

    client --> public
    client --> apikey
    client --> protected
    protected --> firebase_admin
    access --> mongo
    access --> apple
    handlers --> llm
    storage --> storage_ext

    classDef ext   fill:#999,stroke:#666,color:#fff
    classDef layer fill:#1168BD,stroke:#0B4884,color:#fff
    classDef cont  fill:#2E7D32,stroke:#1B5E20,color:#fff
    class public,apikey,protected,handlers,access,storage layer
    class client cont
    class mongo,firebase_admin,apple,llm,storage_ext ext
```

Le backend expose **six niveaux d'accès** distincts, définis dans `buildRouter()` : des routes **publiques** (aucun middleware), un groupe **API-key-only**, un groupe **protégé** (clé API *puis* token Firebase), un sous-groupe **`account`** fermé aux invités, un sous-groupe **`admin`**, et un groupe **`/internal`** pour les appelants qui ne sont pas des personnes (#696). Cette discipline est imposée par la composition des `router.Group(...)`.

`buildRouter()` est extrait de `main()` précisément pour être atteignable depuis les tests : le classement de chaque route entre ces groupes est verrouillé par un test d'inventaire (#381), qui échoue tant qu'une route ajoutée n'est pas explicitement rangée.

## Middleware

Le sous-dossier `middleware/` expose deux middlewares chaînés, dans cet ordre pour le groupe protégé.

| Fichier | Fonction | Rôle |
|---|---|---|
| `middleware/api_key.go` | `APIKeyMiddleware()` | Lit l'en-tête `X-API-Key` et le compare en **temps constant** (`crypto/subtle.ConstantTimeCompare`) à `ARBORE_API_KEY`. En-tête absent → `401 MISSING_API_KEY` ; clé invalide → `401 INVALID_API_KEY`. Si la clé correspond à `ARBORE_API_KEY_TEST`, le **sélecteur de base** (`DBSelectorKey`) est posé sur `test`, sinon `prod` — c'est le mécanisme de routage prod/test (#159). |
| `middleware/firebase_auth.go` | `InitFirebase()` | Initialise le SDK Admin Firebase au démarrage à partir de `FIREBASE_SERVICE_ACCOUNT_PATH`. En `GIN_MODE=release`, tout credential manquant/illisible est **fatal** ; en dev, l'auth est désactivée (fail-open). |
| `middleware/firebase_auth.go` | `FirebaseAuthMiddleware()` | Exige `Authorization: Bearer <token>` (`401 MISSING_AUTH_HEADER` / `INVALID_AUTH_FORMAT`), vérifie le token (`401 INVALID_TOKEN`), charge le **profil d'accès** (rôle + niveau d'abonnement + bannissement), applique le **contrôle de bannissement** (`403 ACCOUNT_BANNED`) et la **vérification d'email** (`403 EMAIL_NOT_VERIFIED` pour toutes les routes sauf `POST /users`, #110 — **et sauf les invités**, qui n'ont pas d'email), puis pose `uid`, `email` et le profil d'accès dans le contexte Gin. Le rôle `guest` est déduit de `sign_in_provider == "anonymous"` et imposé **après** la lecture en base, de sorte que `banned` reste opposable à une session anonyme (#381). SDK indisponible → `503 AUTH_UNAVAILABLE` en release (fail-closed). |
| `middleware/firebase_auth.go` | `LoadAccessProfileFunc` | Hook configurable injecté depuis `main.go` (`loadAccessProfileFromDB`) ; lit en **une seule requête** le bannissement, le rôle et le niveau d'abonnement. Un utilisateur absent de la base n'est pas une erreur : profil par défaut `member`/`free` — c'est le cas nominal de `POST /users`, qui s'exécute avant sa propre création. |
| `middleware/roles.go` | `RequireAccount()` / `RequireRole()` | Gardes d'autorisation. `RequireAccount` ferme la route aux invités (`403 ACCOUNT_REQUIRED`) ; formulé en « tout sauf `guest` » pour qu'un rôle ajouté plus tard ne soit pas exclu par oubli. Les deux **échouent en fermeture** (`500 AUTHZ_CONTEXT_MISSING`) si le profil d'accès est absent du contexte, c'est-à-dire si le garde a été monté sans `FirebaseAuthMiddleware` en amont. |
| `middleware/roles.go` | `NormalizeRole()` / `NormalizeTier()` | Normalisation à la lecture. Toute valeur vide ou inconnue replie sur `member`/`free` — **jamais** `guest` ni `admin` — ce qui rend tout backfill inutile et évite qu'une lecture dégradée n'ouvre ou ne ferme un accès par accident. `NormalizeTier` applique aussi l'expiration d'abonnement, sans dépendre d'un job externe. |

**Ordre critique** : `APIKeyMiddleware` précède `FirebaseAuthMiddleware` — inutile de consommer une vérification Firebase pour une requête sans clé applicative valide.

## Handlers HTTP (main.go)

### Routes publiques (aucun middleware)

| Endpoint | Handler | Notes |
|---|---|---|
| `GET /health` | `healthHandler` | Healthcheck Docker. Renvoie `{status, service, commit}`. `commit` est le SHA git injecté à la compilation (`-ldflags -X main.buildCommit`), et vaut `unknown` pour un binaire construit à la main. C'est le moyen de vérifier ce qui tourne réellement en production : `curl -s https://api.arbore.app/health \| jq -r .commit`. Remplace un `version` codé en dur qui n'était jamais mis à jour (cf. #341). |
| `GET /models/thumbnails/:filename` | inline (**public**) | Sert les PNG du catalogue depuis `THUMBNAILS_DIR`. Rejette `..` / `/`, exige `.png`. |
| `POST /public/inscriptions` (+ `OPTIONS`) | `creerInscriptionSite` (`inscriptions_site.go`) | Inscription depuis le site vitrine, qui est une page statique sans serveur. Corps `{email, consentement, source, siteWeb}` : `consentement` doit valoir `true`, `siteWeb` est un pot de miel. Garde l'adresse normalisée, la source, la version du texte de consentement et la date, dans `inscriptions_site` (index unique sur `email`). Rend `201 {ok:true}` que l'adresse soit nouvelle ou non, pour ne rien révéler. CORS propre, sans identifiants, ouvert à `https://www.arbore.app` et `https://arbore.app` ; 10 requêtes par heure et par IP ; corps limité à 2 Kio. Chaque inscription acceptée (hors pot de miel) incrémente `inscriptions_stats` `{jour, source, n}`, sans adresse, IP ni navigateur. Index TTL : purge à 3 ans. Conservation, suppression sur demande et mesure du taux de conversion : [`../operations/inscriptions-site.md`](../operations/inscriptions-site.md). |

### Groupe API-key-only (`APIKeyMiddleware` seul)

| Endpoint | Handler | Notes |
|---|---|---|
| `GET /config` | `getConfig` (`config.go`) | Données de référence non sensibles nécessaires **avant** authentification : version de config, options du wizard (styles, expositions, sols…), barèmes d'entretien, poids du moteur de suggestion. Exige `X-API-Key` mais **pas** de token (#236). |

### Groupe protégé (`APIKeyMiddleware` + `FirebaseAuthMiddleware`)

Tous ces handlers reçoivent l'`uid` via `c.Get("uid")` après passage des deux middlewares.

Le sous-groupe `account` (`RequireAccount`) ne contient plus que ce qui suppose
un **document utilisateur** : profil, consentements, liaison Apple. Les jardins
en sont sortis avec #393 — ils y figuraient parce que rien ne garantissait le
sort de leurs données quand Firebase supprime un compte anonyme environ 30 jours
après sa création, et le job de réconciliation apporte cette garantie.

Sont sorties avec eux `GET /users/export` et `DELETE /users`, sans lesquelles le
stockage serait indéfendable : un invité aurait des données sur le serveur sans
pouvoir y accéder (art. 15) ni les effacer (art. 17). Sa session courante est le
seul moment où il peut exercer ces droits — après, il n'a plus aucune identité à
prouver.

#### Domaine Users (`/users`)

| Endpoint | Handler | Authz |
|---|---|---|
| `POST /users` | `createUser` | uid issu du token, ignore tout `uid` du body. **Seule route exemptée** de la vérification d'email. |
| `GET /users/:uid` | inline | self-only : `tokenUID == :uid` sinon `403`. |
| `POST /users/:uid/photo` | `uploadUserPhoto` | self-only ; multipart `photo`, stockée en base64 dans Mongo. |
| `GET /users/:uid/photo` | `getUserPhoto` | self-only ; renvoie les octets bruts ou `204`. |
| `GET /users/export` | `exportUserData` | RGPD art. 15 et 20 — user + gardens + consents au format JSON. **Atteignable en session invité** : l'absence de document `users` n'est pas une erreur, le profil est renvoyé vide et `metadata.hasProfile` passe à `false`. |
| `PATCH /users/me` | `updateUserSelf` | self ; seul `name` éditable, trimé, max 100 runes (#138). |
| `POST /users/me/apple-link` | `linkAppleAccount` | self ; échange l'`authorizationCode` Apple contre un refresh token, **chiffré** puis stocké (#210). |
| `DELETE /users` | `deleteUser` | self ; cascade gardens + consents, révocation Apple best-effort, puis user. **Atteignable en session invité** (art. 17). La cascade Mongo est `purgeUserData`, partagée avec le job de réconciliation pour que les deux chemins ne divergent pas. |

#### Domaine Plants (`/plants`)

| Endpoint | Handler | Notes |
|---|---|---|
| `POST /plants` | `createPlant` | Insertion (auth standard, pas d'authz supplémentaire). |
| `GET /plants` | `getPlants` | Catalogue complet. Une plante `potless` y est servie avec son pot par défaut, comme sur la fiche : l'invariant tient à la source, et aucun appelant ne peut l'oublier. Accepte `?lang=fr\|en\|es\|de` : la réponse porte alors `display`, les textes courts de cette seule langue (voir [le bloc `display`](04-data-model.md)). Sans `lang`, aucune clé `display`. `lang` invalide : 400, code `INVALID_LANG`. |
| `GET /plants/:id` | `getPlantByID` | Validation `ObjectIDFromHex`. Une plante `potless` est servie avec un champ `pot` : celui de `?pot=<id>`, sinon le pot par défaut. Accepte `?lang=` comme `GET /plants` : `display` n'est émis que si `lang` est donné. |
| `GET /pots` | `getPots` | Bibliothèque de pots. Chargée une fois par le client puis gardée : changer de pot ne repasse pas par le serveur. |

#### Domaine Gardens (`/gardens`) — ouvert aux invités depuis #393

| Endpoint | Handler | Authz |
|---|---|---|
| `POST /gardens` | `createGarden` | uid forcé depuis le token. |
| `GET /gardens` | `listGardens` | Filtre par `uid`, tri `updatedAt` desc. |
| `GET /gardens/:id` | `getGardenByID` | Filtre `_id AND uid` (ownership, #222). |
| `PUT /gardens/:id` | `updateGarden` | Filtre `_id AND uid` ; mise à jour partielle (champs optionnels). |
| `DELETE /gardens/:id` | `deleteGarden` | Filtre `_id AND uid`. |

#### Domaine Consents (`/consents`) — RGPD

| Endpoint | Handler | Notes |
|---|---|---|
| `POST /consents` | `recordConsent` | Capture IP et User-Agent automatiquement si absents. |
| `GET /consents` | `getUserConsents` | Tri par timestamp descendant. |
| `GET /consents/latest` | `getLatestUserConsents` | Dernière entrée par `consentType`. |

#### Domaine Models 3D (`/models`)

| Endpoint | Handler | Notes |
|---|---|---|
| `GET /models/:filename` | `servePlantModel` (**protégé**) | Sert le modèle USDZ. Rejette `..` / `/` / `\`, exige `.usdz`, `Content-Type: model/vnd.usdz+zip`. Le paramètre `?lod=heavy` sert la variante haute définition depuis `./models/heavy/` (cf. [`../3d-lod-architecture.md`](../3d-lod-architecture.md)). |
| `POST /models/thumbnails/:plantId` | `uploadPlantThumbnail` (**admin**) | Sous `RequireAdmin()`. PNG uniquement, **8 Mo** (`maxThumbnailBytes`), `plantId` validé comme ObjectID puis réécrit depuis celui-ci. Le backend **recalcule** `versions.thumbnail` sur les octets qu'il vient d'écrire (#687) : publier une empreinte qui ment devient impossible. |

> Contrairement au PNG de thumbnail (public), `GET /models/:filename` est dans le groupe **protégé** : la consultation d'un modèle 3D exige clé API **et** token Firebase.

> Ce tableau annonçait jusqu'au 2026-11-03 une restriction par
> `THUMBNAIL_UPLOAD_ALLOWED_UIDS` et une limite de 100 Mo. Ni l'une ni l'autre
> n'existe dans le code : la variable n'y apparaît nulle part, et la limite est
> de 8 Mo.

### Groupe `/internal` (clé d'API + clé interne, sans Firebase)

Ajouté par #696, pour les appelants qui **ne sont pas des personnes** :
l'ouvrier de vignettes et l'atelier, tous deux sur le réseau interne. Un robot
ne peut pas tenir de session Firebase.

| Endpoint | Handler | Pourquoi |
|---|---|---|
| `GET /internal/plants` | `getPlants` | savoir quelles plantes rendre |
| `GET /internal/models/:filename` | `servePlantModel` | télécharger le modèle USDZ |
| `POST /internal/models/thumbnails/:plantId` | `uploadPlantThumbnail` | déposer la vignette rendue |
| `POST /internal/test-accounts/verify` | `verifierCompteDeTest` | provisionner un compte de test à email **vérifié** |

La dernière n'a pas de jumelle, et c'est voulu. Depuis #377, une adresse non
vérifiée est refusée sur toute route authentifiée sauf `POST /users` et
`DELETE /users`. Les suites d'intégration iOS créaient des comptes jetables
qu'aucune boîte mail ne peut valider : **dix tests sur vingt-sept** échouaient
en `EMAIL_NOT_VERIFIED` le jour où ils ont enfin tourné (2026-11-03, #725).

`verifierCompteDeTest` pose `emailVerified` via le SDK Admin. **Ce n'est pas
une dérogation au portillon** : le jeton émis ensuite porte réellement
`email_verified: true`, et le contrôle s'applique normalement. On provisionne
un compte conforme plutôt que de désactiver la règle.

> **L'option écartée mérite d'être écrite.** Conditionner la dérogation à la
> clé d'API de test aurait été plus simple — et aurait vécu **en production** :
> relevé le 2026-11-03, `ARBORE_API_KEY_TEST` est présente sur le backend de
> prod. Cette clé est dans la CI et sur les machines de développement ;
> quiconque la détient aurait pu agir sans adresse vérifiée, et le portillon
> aurait cessé d'être éprouvé par qui que ce soit.

Deux gardes propres à cette route, en plus des deux clés : l'adresse doit
appartenir à **`@arbore.test`** — TLD réservé par la RFC 2606, non résoluble,
donc qui ne désigne jamais une personne — et la route **ne crée rien**. Elle
marque une identité que l'appelant a déjà créée et dont il détient le mot de
passe.

Les trois autres sont les **mêmes handlers** que leurs jumelles authentifiées,
pas des copies : ni `getPlants` ni `uploadPlantThumbnail` ne lisent d'identité
d'appelant. `servePlantModel` a d'ailleurs été extrait d'une fermeture pour
être monté **deux fois** depuis un seul corps — deux copies auraient voulu dire
deux définitions des contrôles de chemin à garder d'accord.

Trois propriétés à ne pas défaire :

- **Les deux clés sont exigées ensemble.** La clé d'API seule — celle que porte
  l'app iOS — n'ouvre pas ces routes. C'est aussi elle, et elle seule, qui
  choisit la base : il n'y a pas de seconde façon d'en désigner une.
- **La clé interne ne confère aucun rôle** et n'ouvre aucune route de compte.
  Elle remplace le compte de service administrateur Firebase qu'il aurait
  fallu créer — un compte humain détourné, avec son mot de passe dans les
  secrets et le droit d'écrire tout le catalogue, pour déposer des images.
- **Clé absente, la porte se ferme.** `InternalKeyMiddleware` répond **503
  `INTERNAL_ROUTES_DISABLED`**, quoi qu'on lui présente. Le piège est précis :
  `ConstantTimeCompare(fourni, configuré)` jugerait un en-tête **vide** égal à
  une clé **vide**. Un test l'épingle nommément.

La production ne porte pas la clé : elle ne fait pas tourner d'ouvrier, donc
la surface n'existe pas chez elle.

#### Domaine Assistant IA (`/chat`, `/diagnose`)

Ces deux routes sont des **proxies** vers **Mistral AI**, en service depuis le 2026-09-20 (#555) et seul fournisseur depuis le retrait de Gemini le 2026-11-29 : le backend relaie l'appel côté serveur pour que la clé ne soit **jamais** exposée au client. Le prompt système part dans un tour `system` en tête des `messages`, séparé du contenu utilisateur.

| Endpoint | Handler | Notes |
|---|---|---|
| `POST /chat` | `handleChat` | Assistant jardinage conversationnel (historique + message + image optionnelle). Réponse en texte brut (markdown retiré). **Langue** : l'assistant répond dans la langue du message de l'utilisateur ; si le message est ambigu (un mot, un nom de plante, une photo sans texte), il répond dans la langue de l'app (`fr`, `en`, `es`, `de`), qui est la langue de repli. Registre toujours familier : tu, tú, du, ton chaleureux et neutre en anglais, jamais vous, usted ni Sie. Il ne se présente que si on lui demande qui il est. Un rappel court en anglais (`chatReminder`, champ `LLMRequest.Reminder`) est ajouté au texte du tour courant, après le message, donc en dernier élément envoyé au modèle ; il n'entre jamais dans l'historique. Il est collé au tour utilisateur plutôt qu'envoyé en message système final, car l'API de Mistral exige que le dernier tour soit celui de l'utilisateur. Les fiches du catalogue ancrées dans la conversation restent dans le prompt système, jamais dans le tour de l'utilisateur, entre les marqueurs `<<<FICHES_CATALOGUE_DEBUT>>>` et `<<<FICHES_CATALOGUE_FIN>>>`, sous un en-tête qui les annonce comme données de référence à ne jamais attribuer à l'utilisateur. Le prompt interdit de citer un nom d'enseigne, de fournisseur, de magasin ou de marque (®/™) ; par défense en profondeur, `epurerEnseignes` (liste unique `motsEnseigne`, `catalog_context.go`) retire ces mentions et les marques ®/™ du texte des fiches avant injection, sans toucher à la base. Chaque requête journalise la langue de repli et sa source (`body`, `accept-language`, `default`), jamais le contenu ; le serveur ignore la langue que le modèle emploie réellement. `resolveChatLanguage` (`chat_language.go`) prend le champ optionnel `language` du corps, sinon l'en-tête `Accept-Language` (builds 1.1.0 et antérieures, qui n'envoient pas le champ ; plus fort poids `q` d'abord), sinon `fr` ; une langue non prise en charge donne `fr`. `chatSystemPrompt(lang)` ajoute la consigne de langue et localise la phrase de refus hors sujet la réponse « bloquée » et les messages d'erreur utilisateur de `/chat` (400 message vide, 429 `AI_BUSY`, 502 `AI_NO_ACCESS` et panne), dans la même langue résolue (`chatErrorText`). |
| `POST /diagnose` | `handleDiagnose` | Diagnostic phytopathologique à partir d'une photo + données colorimétriques. Réponse **JSON normalisée** (cf. ci-dessous). |

Les handlers construisent une requête **neutre** (`LLMRequest`) et l'envoient via l'interface `LLMProvider` : ils ignorent tout du fournisseur. Avant l'envoi, ils **ancrent** la requête sur le catalogue (cf. `catalog_context.go` ci-dessous). L'implémentation `MistralProvider` (`mistral_provider.go`) porte la clé dans l'en-tête `Authorization` (jamais dans l'URL, qui fuiterait dans les `*url.Error`), avec retries à backoff et **propagation du `context`** : un client déconnecté annule l'appel en cours (`http.NewRequestWithContext`). L'erreur brute n'est jamais renvoyée au client — log serveur, `502` générique, et la cause déclarée à Gin pour que Sentry la reçoive. Un refus de droits (401, 402, 403) est classé en `ErrLLMSansDroits` et distingué d'une panne. Ajouter un fournisseur = ajouter une implémentation de `LLMProvider`, sans toucher aux handlers ; Gemini, qui a précédé Mistral, a été retiré le 2026-11-29 (cf. [`../operations/fournisseurs-llm.md`](../operations/fournisseurs-llm.md)).

### Fournisseur IA & durcissement (#303, #312, #319)

Les proxies `/chat` et `/diagnose` sont découplés du fournisseur concret via `LLMProvider` ; le rate limiting et le cap de corps sont mutualisés avec le reste du groupe protégé (`middleware/security.go`) :

| Fichier | Rôle |
|---|---|
| `llmprovider.go` — `LLMProvider` | **Abstraction du fournisseur** : interface + types neutres (`LLMRequest`/`LLMResult`) + sélection via `AI_PROVIDER` (défaut `mistral`). Les handlers ignorent le fournisseur concret (couplage faible). |
| `mistral_provider.go` — `MistralProvider` | **Seule implémentation** : traduction du payload (`messages` avec le prompt système en tête, image en URI de données), appel HTTP (`Authorization`, retries sur 429 et 5xx uniquement), extraction des choix. |
| `middleware/security.go` — `WindowLimiter` | **Rate limiting par `uid`** (fenêtre fixe, quotas minute + jour) : `/chat` 20/min, `/diagnose` 6/min (couvre aussi generate/uploads/thumbnails). Les quotas **journaliers** sont modulés par profil via `TieredWindowLimiter` — `/chat` 10 (invité) / 100 (free) / 500 (premium), `/diagnose` 3 / 20 / 100 : c'est le quota journalier qui borne la dépense chez le fournisseur, donc l'endroit où le niveau d'abonnement a du sens. Le quota minute reste uniforme, il protège le service contre les rafales. Dépassement → `429` + en-têtes `X-RateLimit-*`. Clé du compteur via `rateLimitKey` : `uid` authentifié en priorité, sinon l'IP réelle rendue par `TrustedClientIP` (`CF-Connecting-IP` puis `X-Real-IP`, validées comme IP). **`X-Forwarded-For` n'est jamais lu** — nginx le construit avec `$proxy_add_x_forwarded_for`, donc sa partie gauche vient du client et rendait le quota contournable (audit #338, constat 2). Mémoire bornée (constat 10) : purge des entrées expirées toutes les minutes indépendamment de la fenêtre (avant, une fenêtre de 24 h gardait une entrée expirée jusqu'à 48 h), et plafond de `limiterMaxEntries` compteurs — au-delà, les plus anciens sont évincés et l'événement est journalisé. Compromis assumé : évincer rend du quota gratuit, ce qui reste préférable à une croissance mémoire non bornée. |
| `middleware/security.go` — `MaxBodyBytes` | **Cap du corps** (10 Mo) global sur le groupe protégé : `413` anticipé sur `Content-Length` + `http.MaxBytesReader` (gère le chunked). |
| `middleware/entetes_securite.go` — `SecurityHeaders`, `NoStore` | **En-têtes de sécurité** (constat S1 des tests d'intrusion, décembre 2026). `SecurityHeaders`, global : `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer` sur toute réponse, refus et 404 compris. `NoStore`, sur les groupes `protected` et `internal`, en premier : `Cache-Control: no-store`, même sur un 401. Un handler peut remplacer `Cache-Control` après coup ; les deux routes d'actifs publics, hors de ces groupes, gardent `public, max-age=14400`. |
| `httphardening.go` — `newServer` | **Timeouts serveur explicites** (`ReadHeaderTimeout` 15 s anti-Slowloris, `ReadTimeout` 60 s, `WriteTimeout` 300 s, `IdleTimeout` 120 s) au lieu de `router.Run`. |
| `httphardening.go` — `backoffOrCancel` | Backoff des retries **interruptible** par le `context` (pas d'attente ni de rappel du fournisseur pour une requête abandonnée). |
| `main.go` — `hardenClientIPResolution` | **Résolution non falsifiable de l'IP client** : `SetTrustedProxies(nil)` coupe la lecture de `X-Forwarded-For` (gin fait confiance à tous les proxies par défaut), et `TrustedPlatform = "X-Real-IP"` s'appuie sur l'en-tête que nginx écrase systématiquement. Échec fatal au démarrage. |
| `indexes.go` — `ensureIndexesAtStartup` | **Index Mongo sur les champs `uid`** créés au démarrage (idempotent, non bloquant). Évite un balayage complet de `users` à chaque requête authentifiée. Cf. [modèle de données](04-data-model.md#index). |
| `observability.go` — `initSentry` | **Reporting Sentry** (#388) : panics interceptés et 5xx remontés, ainsi que les échecs de démarrage. **No-op sans DSN**. Détails dans [`../operations/observability.md`](../operations/observability.md). |
| `promptsafety.go` | **Anti-prompt-injection** : clause de sécurité prioritaire ajoutée aux system prompts (le contenu utilisateur est une donnée, jamais une instruction) ; entrées bornées (message, historique) ; `plantName` assaini (une ligne, sans caractères de contrôle) et encadré comme donnée non fiable au lieu d'être interpolé brut. |
| `mistral_provider.go` — `MistralProvider` | Implémentation Mistral, **seul fournisseur**, en service depuis le 2026-09-20 (#555). Forme Chat Completions : prompt système en tour `system`, rôle `assistant` (et non `model`), image en objet `image_url` portant une URI de données. Les trois sont verrouillées par test. Modèle par défaut `ministral-8b-2512` — seule la famille Ministral reçoit du quota sur le plan actuel. |
| `llm_throttle.go` — `throttledProvider` | **Porte globale** devant le fournisseur (#553). Les limiteurs de `middleware` sont posés PAR UTILISATEUR et répondent à l'équité ; ils ne peuvent pas protéger le quota du fournisseur, dix clients chacun dans son droit produisant ensemble bien plus que le débit autorisé. Décorateur plutôt qu'ajout dans `Generate` : chaque fournisseur garde une seule raison de changer, et un fournisseur ajouté demain en hérite. Attente bornée, puis `ErrLLMSurcharge` → **429 + `Retry-After`**, jamais 502. ⚠️ La porte est globale **par instance**. |
| `catalog_context.go` | **Ancrage sur le catalogue** (#554). Les noms de plantes cités sont rapprochés des fiches du catalogue (274 au 2026-11-13), dont les soins, nuisibles et signes d'arrosage sont joints au prompt comme **données de référence** — jamais comme consignes, et assainies par `sanitizeLine`. Pas d'index vectoriel : l'appariement se fait sur les préfixes de mots du nom, sans distance d'édition, car trouver la MAUVAISE fiche injecterait les soins d'une autre plante présentés comme des faits vérifiés. Après coup, l'espèce rendue est réconciliée et la réponse porte `catalogPlantId`. |
| `diagnose_normalize.go` — `normalizeDiagnose` | **Validation du schéma de sortie** du diagnostic : décodage typé, valeurs numériques clampées dans `[0,1]`, tableaux bornés et jamais `null`, maladies sans nom écartées, défauts prudents. Respecte le contrat du décodeur iOS (`diseases[].name` toujours émis, clés camelCase). |

## Modules de support et clients externes

| Fichier / fonction | Rôle |
|---|---|
| `reconcile_guests.go` — `reconcileGuests` | **Job hors serveur** (#393), invoqué par `./main -reconcile-guests` : supprime les données Mongo dont l'`uid` a disparu de Firebase Auth, le nettoyage automatique des comptes anonymes les effaçant environ 30 jours après leur création, même utilisés. Quatre gardes, chacune sortant en erreur **sans rien supprimer** — fail-closed sur toute erreur Firebase, refus d'une énumération vide, grâce de 7 jours lue dans l'horodatage de l'`ObjectId`, simulation par défaut (`-apply` pour supprimer). La purge est `purgeUserData`, partagée avec `deleteUser`. Runbook : [`operations/vps-bootstrap.md`](../operations/vps-bootstrap.md). |
| `storageprovider.go` — `StorageProvider` | Abstraction du stockage des assets 3D (#401 étape 5), sur le modèle de `llmprovider.go` : les handlers manipulent des types neutres (`StorageObject`, `ObjectInfo`) et ignorent le support concret. `STORAGE_PROVIDER` choisit l'implémentation, `filesystem` par défaut — sans configuration, le comportement est celui d'avant l'abstraction. Deux propriétés ont guidé la forme de l'interface : `Open` rend un `io.ReadSeekCloser` pour que `http.ServeContent` honore les en-têtes `Range` (un modèle `heavy` atteint 121 Mo, un téléchargement interrompu doit pouvoir reprendre), et `PresignedURL` permet à un stockage objet de servir ses fichiers lui-même plutôt que de les relayer par le backend. `ErrObjectNotFound` distingue l'absence (404) de la panne du support (500) — les confondre masquerait une indisponibilité derrière un « modèle introuvable ». |
| `config.go` — `getConfig` | Données de référence du wizard et de l'entretien servies à `GET /config` (miroir du `GardenSuggestionEngine` iOS). |
| `crypto.go` — `encrypt` / `decrypt` | Chiffrement **AES-256-GCM** au repos. Clé maître 32 octets (64 hex) résolue par `resolveMasterEncryptionKey` : **fichier `MASTER_ENCRYPTION_KEY_PATH` en priorité**, sinon repli sur la variable `MASTER_ENCRYPTION_KEY`. Le fichier est préféré parce qu'une variable est lisible par `docker inspect` et `/proc/<pid>/environ` — or cette clé déchiffre les refresh tokens Apple, elle était donc moins protégée que ce qu'elle protège (#338 constat 4). Un chemin défini mais illisible est une **erreur**, jamais un repli silencieux. Mise en cache via `sync.Once`, format `nonce \|\| ciphertext`. Seul appelant : le refresh token Apple (#210). |
| `apple_revocation.go` | Révocation **Sign in with Apple** (Guideline 5.1.1(v)) : `generateClientSecret()` (JWT ES256), `exchangeAuthorizationCode()` → refresh token, `revokeRefreshToken()` à la suppression de compte. `revokeAppleBestEffort` n'échoue jamais la suppression. |
| `setdefault.go` — `(*Plant).SetDefaults()` | Remplit des valeurs par défaut défensives (nom, type, image, description, garantit les 4 langues) sans jamais fabriquer de données d'entretien. |
| `client` / `testClient` (`*mongo.Client`, main.go) | Connexions Mongo (`arbore`, et `arbore_test` optionnelle). `getDatabaseForRequest` choisit la base selon le sélecteur posé par la clé API ; fail-safe vers prod. |
| `loadDotEnv` (main.go) | Charge un `.env` local au démarrage (ne surcharge jamais l'environnement déjà défini). |
| CORS (`configureCORS`, main.go) | **Désactivé par défaut** : le middleware n'est installé que si `CORS_ALLOWED_ORIGINS` liste des origines (séparées par des virgules). Sans lui, aucun en-tête CORS n'est émis et le navigateur bloque toute requête cross-origin — comportement voulu, l'app web appelant l'API via son proxy Next.js **côté serveur** où CORS ne s'applique pas. Quand des origines sont configurées : méthodes GET/POST/PUT/PATCH/DELETE/OPTIONS, en-têtes `Authorization` / `Content-Type` / `X-API-Key`, `AllowCredentials: true`. Les routes `/public/` en sont exclues : elles portent leur propre CORS, sans identifiants (`corsInscriptions`). L'ancienne config autorisait `http://localhost:3000` **en dur, y compris en production** (#338 constat 5). |

## Variables d'environnement

| Variable | Rôle | Sensibilité |
|---|---|---|
| `MONGODB_URI` | URI Mongo Atlas (prod). **Fatal si absente** (`log.Fatal`). | 🔒 secret |
| `MONGODB_URI_TEST` | URI Mongo pour `arbore_test` (mode test). Optionnelle. | 🔒 secret |
| `ARBORE_API_KEY` | Clé applicative attendue dans `X-API-Key` (prod). | 🔒 secret |
| `ARBORE_API_KEY_TEST` | Clé alternative routant vers `arbore_test`. Optionnelle. | 🔒 secret |
| `FIREBASE_SERVICE_ACCOUNT_PATH` | Chemin du JSON service account Firebase. | 🔒 secret |
| `MASTER_ENCRYPTION_KEY` | Clé AES-256 (64 hex) pour le chiffrement au repos (#210). | 🔒 secret |
| `APPLE_TEAM_ID` / `APPLE_KEY_ID` | Identifiants Apple Developer (révocation SIWA). | configuration |
| `APPLE_SIWA_CLIENT_ID` | `client_id` OAuth Apple. Flux natif iOS = bundle ID `com.arboreteam.arbore`. | configuration |
| `APPLE_SIWA_KEY_PATH` | Chemin interne vers la clé privée `.p8` SIWA, montée en lecture seule hors du dépôt. | 🔒 secret |
| `AI_PROVIDER` | Fournisseur retenu : **`mistral`, seule valeur acceptée**. Toute autre fait échouer le démarrage, `gemini` avec un message qui dit pourquoi. Le code et `docker-compose.yml` ont le même défaut. Ils ont divergé — `gemini` dans le code, `mistral` au déploiement — et confondre l'un avec l'autre a produit une bascule accidentelle (#555) ; le retrait de Gemini le 2026-11-29 rend ce piège inatteignable, puisqu'il n'existe plus de second destinataire vers qui replier. | configuration |
| `MISTRAL_API_KEY` | Clé Mistral, portée dans l'en-tête `Authorization` — jamais dans l'URL, qui fuirait dans les `*url.Error`. | 🔒 secret |
| `MISTRAL_MODEL` | Modèle Mistral. Défaut code : `ministral-8b-2512`. ⚠️ Seule la famille Ministral reçoit du quota ; `mistral-small` et `medium` répondent 429 avec une limite nulle. | configuration |
| `MISTRAL_RPS` | Débit déclaré par le fournisseur, en requêtes/seconde. Défaut 3, mesuré. Un débit nul vaudrait **aucun étranglement**. | configuration |
| `AI_THROTTLE_MAX_WAIT` | Attente maximale devant la porte d'étranglement. Défaut 5 s : acceptable parce qu'un appel LLM en prend déjà plusieurs. | configuration |
| `MISTRAL_BASE_URL` | Surcharge de l'URL d'API. **Réservée aux tests** : permet de viser un serveur local. | configuration |
| `MONGODB_URI_PATH`, `ARBORE_API_KEY_PATH`, `MISTRAL_API_KEY_PATH`, `MASTER_ENCRYPTION_KEY_PATH` | Variantes **fichier** des secrets (#338 constat 4, #543). Une variable d'environnement est lisible par `docker inspect` et dans `/proc/<pid>/environ`. Vides par défaut : un montage oublié retombe sur la variable plutôt que d'empêcher le démarrage. | configuration |
| `STORAGE_PROVIDER` | `filesystem` (défaut) ou `s3`. **`filesystem` sur les deux piles depuis le 2026-10-21** : les assets sont servis depuis le disque du VPS. Le seau R2 reste un repli configuré — cf. [`../operations/stockage-assets.md`](../operations/stockage-assets.md). | configuration |
| `STORAGE_S3_ENDPOINT`, `_BUCKET`, `_REGION`, `_ACCESS_KEY`, `_SECRET_KEY`, `_USE_SSL` | Configuration du stockage objet. Les deux clés sont des secrets. | 🔒 secret / configuration |
| `CORS_ALLOWED_ORIGINS` | Origines navigateur autorisées. **Vide = CORS désactivé** (#338 constat 5) : le web passe par son proxy Next.js côté serveur. | configuration |
| `INSCRIPTIONS_ALLOWED_ORIGINS` | Origines autorisées sur `POST /public/inscriptions`. **Vide = le site vitrine** (`https://www.arbore.app`, `https://arbore.app`). À remplir seulement pour essayer le formulaire en local. | configuration |
| `SENTRY_DSN` | DSN du projet backend. Source `SENTRY_DSN_BACKEND` dans compose — un nom partagé enverrait les erreurs du web dans le projet du backend (#388). Sans DSN, le SDK ne démarre pas et le comportement est identique. | 🔒 secret |
| `METEOFRANCE_API_KEY` / `_TOKEN`, `METEOFRANCE_CLIMATE_BASE_URL`, `GEOGOUV_API_BASE_URL` | Profil climatique local (`/climate/profile`). | 🔒 secret / configuration |
| `THUMBNAILS_DIR` | Répertoire des thumbnails PNG. | configuration |
| `ARBORE_ADMIN_UIDS` | Liste d'amorçage des UID administrateurs ; préférer ensuite les claims Firebase. | 🔒 secret |
| `GIN_MODE` | `release` en prod, `debug` en local. | configuration |

> **Note `PORT`** : définit le port d'écoute du serveur Go en exécution locale ; en conteneur, c'est la publication de port de `docker-compose.yml` qui décide.

## Points clés

- **Monolithe Go contenu** : `main.go` + `middleware/` + quelques fichiers spécialisés. Le seuil que cette page se donnait — envisager la séparation par packages au-delà de ~2 500 lignes — **est franchi depuis** : `main.go` en compte 3 030. Un seuil qu'on ne mesure pas ne déclenche rien ; celui-ci est à trancher, pas à repousser.
- **Aucun ORM** : driver MongoDB officiel utilisé directement avec `bson.M{...}`. Lisibilité maximale, pas de protection structurelle contre les fautes de frappe sur les champs.
- **Self-only authz omniprésente** : les handlers `users`/`gardens` filtrent par `uid` extrait du token, jamais par l'`uid` du body ou de l'URL (cf. [ADR 0005](../decisions/0005-self-authz-pattern.md)).
- **Défense en profondeur** : clé API (temps constant) **et** token Firebase (vérifié, email-verified, non banni) sur tout le trafic métier.
- **Proxies IA durcis** : les routes `/chat` et `/diagnose` ne relaient jamais la clé au client, sont rate-limitées par `uid`, bornées en taille de corps et en temps, protégées contre le prompt injection, et leur sortie de diagnostic est validée/normalisée avant renvoi (#303, #312).
- **Secrets chiffrés au repos** : le refresh token Apple est chiffré AES-256-GCM (`crypto.go`) avant écriture en base.
- **Configuration uniquement par l'environnement** : `MONGODB_URI` est obligatoire (`log.Fatal` si absente) — aucun credential Mongo n'est codé en dur.
- **HTTPS** : l'accès public se fait en HTTPS via Cloudflare (cf. [`../operations/vps-bootstrap.md`](../operations/vps-bootstrap.md)) ; le durcissement TLS Cloudflare → origine est suivi côté opérations.

## Hors-scope de cette vue

- Les séquences (signup avec rollback, sauvegarde de jardin) sont couvertes dans [`../flows/`](../flows/).
- Le schéma des collections est documenté dans [`04-data-model.md`](04-data-model.md).
- Les décisions architecturales (Firebase, self-authz, qualité AR) sont tracées dans [`../decisions/`](../decisions/).
