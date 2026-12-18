# Flux — Signup utilisateur

Ce document décrit le **flux complet d'inscription** d'un utilisateur, depuis le formulaire dans `SignUpView` jusqu'à l'écran de vérification d'email. Le contrat critique porté par ce flux : aucun utilisateur Firebase ne doit exister sans son document MongoDB associé. La cohérence est assurée par un **rollback explicite** côté iOS si l'enregistrement backend échoue (issue #137).

## Vue d'ensemble

| Étape | Acteur | Système |
|---|---|---|
| Saisie email / mot de passe / nom | Utilisateur | iOS — `SignUpView` |
| Création compte Firebase | iOS | Firebase Auth |
| Enregistrement document utilisateur | iOS | Backend Go → MongoDB Atlas |
| Enregistrement consentements RGPD initiaux | iOS | Backend Go → MongoDB Atlas |
| Envoi mail de vérification | Firebase | Firebase Auth (asynchrone) |
| Navigation vers `VerifyEmailView` | iOS | — |

## Diagramme de séquence

Le diagramme couvre le chemin nominal **et** le rollback en cas d'échec du `POST /users`. Les libellés des messages reprennent les fonctions Swift et endpoints Go concernés.

```mermaid
sequenceDiagram
    autonumber
    actor U as Utilisateur
    participant V as SignUpView
    participant S as saveAuthDB
    participant N as NetworkManager
    participant FB as Firebase Auth
    participant B as Backend (Go)
    participant M as MongoDB

    U->>V: tap "Sign Up"
    V->>FB: createUser(email, password)
    FB-->>V: result.user (uid)

    Note over V,S: POST /users AVANT sendEmailVerification\npour permettre le rollback (issue #137)

    V->>S: saveUserToBackendThrowing(uid, email, fullName)

    loop ≤ 3 tentatives, backoff exponentiel sur 5xx
        S->>N: request POST /users (Bearer + X-API-Key)
        N->>B: POST /users
        B->>M: insertOne(users)
        alt succès
            M-->>B: ok
            B-->>N: 200 OK
            N-->>S: UserResponse
        else 5xx transitoire
            B-->>N: 5xx
            N-->>S: NetworkError.serverError
            Note over S: sleep 2^(n-1) × 500 ms\npuis retry
        else 4xx définitif
            B-->>N: 401 / 403 / 4xx
            N-->>S: NetworkError.unauthorized
            Note over S: pas de retry, throw immédiat
        end
    end

    alt POST /users succès
        S-->>V: ok
        V->>N: POST /consents × 2 (terms + privacy)
        N->>B: POST /consents
        B->>M: insertOne(consents)
        V->>FB: sendEmailVerification()
        FB--)U: email de vérification
        V->>V: showVerificationScreen = true
        V-->>U: navigate VerifyEmailView
    else POST /users échec après retries
        S-->>V: throw NetworkError
        Note over V,FB: Rollback critique : supprimer le user\nFirebase pour éviter l'orphelin
        V->>FB: user.delete()
        FB-->>V: ok
        V-->>U: affiche signupError\n(SIGNUP_BACKEND_UNAVAILABLE)
    end
```

## Détails par étape

### 1. Création Firebase Auth

`Auth.auth().createUser(withEmail:password:)` crée le compte Firebase. Le `uid` retourné devient l'identifiant fonctionnel utilisé partout dans le backend (jamais l'`_id` Mongo).

**Erreurs gérées spécifiquement** :

- `emailAlreadyInUse` → `resendVerificationForExistingAccount` est appelé. Si le compte existe mais n'est pas vérifié, un nouveau mail de vérification est envoyé. Sinon, message d'erreur « This email is already verified. Please log in. ».
- Toute autre erreur Firebase → `signUpError` est posé avec `error.localizedDescription`, le flux s'arrête.

### 2. `POST /users` avec retry exponentiel et rollback

Implémenté dans `saveUserToBackendThrowing` (fichier `LoginAuth/saveAuthDB.swift`).

| Code HTTP | Comportement |
|---|---|
| `200` | Succès, on continue le flux. |
| `5xx` | Retry avec backoff exponentiel : 500 ms, 1 s, 2 s. Maximum 3 tentatives. |
| `401` / `403` | Échec définitif, throw immédiat (probablement clé API invalide ou token corrompu — un retry n'aiderait pas). |
| Autre `4xx` | Échec définitif, throw immédiat. |

**Heuristique de classification transitoire** : `isTransient(error)` retourne `true` si le message d'erreur contient `"Status code: 5"`. Cette logique est fragile et sera revue lorsque le backend renverra des codes d'erreur structurés (issue à créer si besoin).

### 3. Rollback Firebase en cas d'échec définitif

C'est le **point critique** introduit par l'issue #137. Sans ce rollback, le compte `apple-review@arbore.app` créé pendant la rotation de la clé API était resté orphelin (Firebase OK, Mongo KO). Désormais :

```swift
do {
    try await user.delete()
    print("🧹 Firebase user supprimé (rollback)")
} catch {
    print("⚠️ Rollback Firebase échoué — l'utilisateur devra réessayer plus tard")
}
```

L'utilisateur voit alors un message localisé (`SIGNUP_BACKEND_UNAVAILABLE`, `SIGNUP_BACKEND_UNAUTHORIZED` ou `SIGNUP_BACKEND_AUTH_ISSUE` selon le type d'erreur) et peut retenter sa signup avec le même email — le compte Firebase ayant été supprimé, il n'y a plus de collision.

### 4. Consentements initiaux (RGPD)

`recordInitialConsents(uid:acceptedTerms:acceptedPrivacy:)` envoie deux `POST /consents` (un par type). C'est **best-effort** : un échec n'annule pas la signup, mais est loggé. La traçabilité RGPD repose sur la garantie que ces appels sont émis ; un mécanisme de réconciliation pourra être ajouté si les logs montrent des échecs récurrents.

### 5. Vérification email asynchrone

`user.sendEmailVerification` est appelé après le `POST /users` réussi (et non avant — c'est volontaire). Cela garantit que l'utilisateur n'est jamais invité à vérifier son email avant que son document Mongo n'existe.

Le mail de vérification est asynchrone côté Firebase. L'utilisateur arrive sur `VerifyEmailView`, qui propose un bouton **« Renvoyer »** câblé sur `sendEmailVerification()` directement.

## Cas particuliers et erreurs

| Situation | Comportement |
|---|---|
| Backend down complet (timeout réseau) | 3 retries avec backoff, puis rollback Firebase. L'utilisateur voit `SIGNUP_BACKEND_UNAVAILABLE`. |
| Clé API obsolète après rotation côté serveur | Backend renvoie `401 INVALID_API_KEY`. Rollback Firebase immédiat, message `SIGNUP_BACKEND_UNAUTHORIZED`. |
| Mail Firebase invalide (`tooManyRequests`) | Le mail de vérification n'est pas envoyé, mais le compte est bien créé en base. L'utilisateur voit un message inline et peut retenter via le bouton « Renvoyer » sur `VerifyEmailView`. |
| Connexion réseau coupée pendant l'appel | Retry une fois (cf. `performWithRetry` dans `NetworkManager`) puis échec → rollback. |

## Inscription depuis une session invité (F17)

Quand `Auth.auth().currentUser?.isAnonymous == true`, les trois chemins (e-mail, Sign in with Apple, Google) **rattachent** le nouvel identifiant à la session au lieu d'en créer une :

1. `GuestLinking.attempt` appelle `User.link(with:)` (`EmailAuthProvider.credential`, `OAuthProvider.appleCredential`, `GoogleAuthProvider.credential`). L'uid ne change pas.
2. L'ID token est **renouvelé de force** (`getIDTokenResult(forcingRefresh: true)`) avant tout appel backend : le jeton émis avant le lien porte encore le fournisseur `anonymous`, que `RequireAccount` refuse (`403 ACCOUNT_REQUIRED`). `NetworkManager` lit `currentUser.getIDToken()`, donc il sert ensuite le jeton renouvelé.
3. Le reste est inchangé pour Apple et Google : `POST /users`, consentements, échange `apple-link`. Pour l'e-mail, le profil et les consentements sont différés jusqu'à la vérification (voir plus bas).

Les jardins suivent sans migration : côté backend ils sont indexés par l'uid, côté appareil les fichiers `scene_*.json` / WorldMap et les attributions de `LocalDataOwnership` restent valides. Aucune donnée locale n'est purgée au lien ; seule la déconnexion explicite d'un invité (`exitToAuthentication`) garde son comportement.

Après un lien e-mail, le rollback habituel (`user.delete()`) n'est jamais utilisé : il supprimerait l'uid de l'invité et ses jardins.

### Compte déjà existant

`credentialAlreadyInUse` ou `emailAlreadyInUse` : **aucune fusion**. Une alerte (`GUEST_LINK_CONFLICT_*`) prévient que les jardins de l'invité ne seront pas transférés au compte existant. Sur confirmation, repli sur le comportement d'avant F17 : session invité fermée (consentements locaux effacés, fichiers conservés mais masqués au compte suivant), puis connexion au compte existant. Pour Apple et Google, le credential mis à jour fourni par Firebase est utilisé.

### Points d'entrée

- l'alerte « Créer un compte » (`AccountRequiredAlert`, ex. depuis le placement AR) ouvre l'inscription sans fermer la session ;
- le profil d'un invité propose « Créer un compte ». Il observe `GuestSessionState` : le bouton disparaît dès le lien acquis. `addStateDidChangeListener` ne se déclenche pas sur un `link(with:)`, puisque l'uid ne change pas ; c'est donc `GuestLinking.attempt` qui signale le lien (`markLinked()`), et les écouteurs Firebase (utilisateur et jeton) couvrent la connexion et la déconnexion.
- le nom, les initiales et le message d'accueil de la caméra suivent `AccountIdentityState` (`AccountIdentity.swift`), relu au lien et après l'enregistrement du nom : Firebase ne signale pas un changement de `displayName`.

**Nom du compte.** Le nom du fournisseur prime (`AccountIdentity.resolvedName`) : Apple ne le donne qu'à la première autorisation. Juste après un `link(with:)` Google, le `displayName` Firebase est encore vide : le nom vient du profil Google. Il est écrit dans Firebase s'il y manque, puis envoyé au profil backend.

**Nom saisi à l'inscription par e-mail.** Le Profil ne lit que le `displayName` Firebase. Le nom saisi (prénom et nom, `AccountIdentity.signUpFullName`) y est donc écrit, toujours sans écraser un nom existant (`commitDisplayNameIfMissing`) :
- inscription classique : après le `POST /users`, avant l'e-mail de vérification ;
- liaison d'une session invité : dès la liaison (c'est un appel Firebase, que le verrou de vérification ne bloque pas), puis de nouveau après la création du profil différé (`LinkedProfileCompletion`), au cas où l'app aurait été fermée entre les deux.

Jusqu'à la 1.1.1 (2), aucun de ces deux chemins n'écrivait le nom, et le Profil affichait « User ». Pour ces comptes, `DisplayNameRepair.repairIfNeeded()` recopie au chargement du Profil le nom du profil backend (`GET /users/:uid`) dans Firebase, seulement si Firebase n'en a pas et jamais pour une session invité.

Dans cet écran, ni « Se connecter » ni « Continuer sans compte » ne sont affichés.

Code : `ArboreUi/ArboreUi/LoginAuth/GuestLinking.swift`. Tests : `GuestLinkingTests`, `LiaisonInviteUITests`.

### Limite connue : e-mail non vérifié après un lien

Un e-mail lié n'est pas vérifié. Le backend n'exempte que `POST /users` et `DELETE /users` du contrôle `EMAIL_NOT_VERIFIED` (`requiresVerifiedEmail`, `ArboreBackend/middleware/firebase_auth.go:256`), et `NetworkManager` répond à ce code en déconnectant. Pendant l'écran de vérification, le client n'émet donc **aucun** appel authentifié : `EmailVerificationGate` fait refuser toute requête par `NetworkManager` tant que le compte lié n'est pas vérifié, et le profil (`POST /users`) puis les consentements sont différés. Ils sont envoyés, dans cet ordre, au clic sur « J'ai vérifié » (`LinkedProfileCompletion`). Annuler l'écran ferme la session ; l'uid et les jardins sont conservés.

Le verrou ne vit qu'en mémoire, alors que le profil en attente est enregistré sur l'appareil (`PendingLinkedProfileStore`). Si l'app est relancée avant la vérification, `EmailVerificationResume.rearmIfNeeded()` réarme le verrou dès le lancement (`AppDelegate`, juste après `FirebaseApp.configure()`), et `LoginView` rouvre l'écran de vérification à la place de l'accueil. Les trois conditions : fournisseur e-mail (`password`), e-mail non vérifié, profil en attente pour ce même uid. Sans ce réarmement, le premier appel authentifié recevrait `EMAIL_NOT_VERIFIED` et l'app se déconnecterait. Sur cet écran rouvert, « Annuler » ferme aussi la session ; la connexion par e-mail termine le profil une fois l'adresse vérifiée.

### Dette technique : `restartMainInterface`

Après une connexion à un compte existant faite depuis une session invité (Apple, Google), l'accueil déjà monté afficherait les jardins du compte précédent. `GuestSession.restartMainInterface()` bascule donc `isLoggedIn` à faux puis à vrai 0,3 s plus tard pour reconstruire `MainView`. C'est un contournement accepté. Piste : un identifiant de session (par exemple l'uid courant) observé par l'accueil, qui relance ses chargements quand il change.

## Vérifications côté backend

Le handler `createUser` dans `main.go` applique une discipline stricte :

1. Le `uid` du body est **ignoré** et écrasé par `tokenUID` extrait du middleware Firebase. Empêche un utilisateur d'enregistrer un document avec l'uid d'un autre.
2. Aucune vérification d'unicité applicative — le côté iOS contrôle déjà ce cas en amont via Firebase.

L'index `uid_1` de la collection `users` est **unique**, posé au démarrage par `ensureIndexesAtStartup` (`ArboreBackend/indexes.go`) et vérifié par un test. Deux signups concurrents ne peuvent donc pas produire deux documents pour le même `uid`. Cette page a annoncé le contraire — « pas d'index unique à ce jour, à ajouter » — jusqu'au 2026-11-13.

## Métriques et observabilité

Aucune métrique structurée n'est émise depuis le client iOS pour ce flux : les seules traces locales sont les `print` de `saveAuthDB.swift`, lisibles au débogueur et dans Console.app. Les **plantages**, eux, remontent à Sentry depuis le build 29, en régime anonyme par défaut — cf. [`../operations/observability.md`](../operations/observability.md). L'instrumentation Firebase Crashlytics que cette page annonçait « en Sprint 4 » n'a pas été faite et ne le sera pas : c'est Sentry qui tient ce rôle.

## Hors-scope de ce flux

- Le **login** existant (utilisateur qui revient) ne passe pas par ce flux. Voir `LoginView` → `Auth.auth().signIn(...)`.
- Le **Google Sign-In** crée également un compte si l'utilisateur est nouveau, via `saveUserToBackendIfNeeded` qui vérifie l'existence du document Mongo avant insertion. Le rollback n'y est pas implémenté car le coût d'un orphelin est moindre (pas de mot de passe à oublier). Une revue de ce flux est tracée dans les sous-tâches de l'issue #137.
- Le **flow d'edition du nom** post-signup est documenté dans la per-screen spec de `PersonalDetailsView` (Phase 4) et passe par `PATCH /users/me` introduit en #138.
