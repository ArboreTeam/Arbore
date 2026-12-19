# Flow — User signup

This document describes the **complete signup flow** for a user, from the form in `SignUpView` through to the email verification screen. The critical contract carried by this flow: no Firebase user must exist without its associated MongoDB document. Consistency is ensured by an **explicit rollback** on the iOS side if the backend registration fails (issue #137).

## Overview

| Step | Actor | System |
|---|---|---|
| Enter email / password / name | User | iOS — `SignUpView` |
| Create Firebase account | iOS | Firebase Auth |
| Register user document | iOS | Go Backend → MongoDB Atlas |
| Register initial GDPR consents | iOS | Go Backend → MongoDB Atlas |
| Send verification email | Firebase | Firebase Auth (asynchronous) |
| Navigate to `VerifyEmailView` | iOS | — |

## Sequence diagram

The diagram covers both the nominal path **and** the rollback if `POST /users` fails. The message labels reflect the relevant Swift functions and Go endpoints.

```mermaid
sequenceDiagram
    autonumber
    actor U as User
    participant V as SignUpView
    participant S as saveAuthDB
    participant N as NetworkManager
    participant FB as Firebase Auth
    participant B as Backend (Go)
    participant M as MongoDB

    U->>V: tap "Sign Up"
    V->>FB: createUser(email, password)
    FB-->>V: result.user (uid)

    Note over V,S: POST /users BEFORE sendEmailVerification\nto allow rollback (issue #137)

    V->>S: saveUserToBackendThrowing(uid, email, fullName)

    loop ≤ 3 attempts, exponential backoff on 5xx
        S->>N: request POST /users (Bearer + X-API-Key)
        N->>B: POST /users
        B->>M: insertOne(users)
        alt success
            M-->>B: ok
            B-->>N: 200 OK
            N-->>S: UserResponse
        else transient 5xx
            B-->>N: 5xx
            N-->>S: NetworkError.serverError
            Note over S: sleep 2^(n-1) × 500 ms\nthen retry
        else definitive 4xx
            B-->>N: 401 / 403 / 4xx
            N-->>S: NetworkError.unauthorized
            Note over S: no retry, throw immediately
        end
    end

    alt POST /users success
        S-->>V: ok
        V->>N: POST /consents × 2 (terms + privacy)
        N->>B: POST /consents
        B->>M: insertOne(consents)
        V->>FB: sendEmailVerification()
        FB--)U: verification email
        V->>V: showVerificationScreen = true
        V-->>U: navigate VerifyEmailView
    else POST /users fails after retries
        S-->>V: throw NetworkError
        Note over V,FB: Critical rollback: delete the Firebase\nuser to avoid an orphan
        V->>FB: user.delete()
        FB-->>V: ok
        V-->>U: shows signupError\n(SIGNUP_BACKEND_UNAVAILABLE)
    end
```

## Step-by-step details

### 1. Firebase Auth account creation

`Auth.auth().createUser(withEmail:password:)` creates the Firebase account. The returned `uid` becomes the functional identifier used everywhere in the backend (never the Mongo `_id`).

**Errors handled specifically**:

- `emailAlreadyInUse` → `resendVerificationForExistingAccount` is called. If the account exists but is not verified, a new verification email is sent. Otherwise, the error message "This email is already verified. Please log in." is shown.
- Any other Firebase error → `signUpError` is set with `error.localizedDescription`, and the flow stops.

### 2. `POST /users` with exponential retry and rollback

Implemented in `saveUserToBackendThrowing` (file `LoginAuth/saveAuthDB.swift`).

| HTTP code | Behavior |
|---|---|
| `200` | Success, the flow continues. |
| `5xx` | Retry with exponential backoff: 500 ms, 1 s, 2 s. Maximum 3 attempts. |
| `401` / `403` | Definitive failure, throw immediately (likely an invalid API key or corrupted token — a retry would not help). |
| Other `4xx` | Definitive failure, throw immediately. |

**Transient classification heuristic**: `isTransient(error)` returns `true` if the error message contains `"Status code: 5"`. This logic is fragile and will be revisited once the backend returns structured error codes (issue to be created if needed).

### 3. Firebase rollback on definitive failure

This is the **critical point** introduced by issue #137. Without this rollback, the `apple-review@arbore.app` account created during the API key rotation had remained orphaned (Firebase OK, Mongo KO). From now on:

```swift
do {
    try await user.delete()
    print("🧹 Firebase user deleted (rollback)")
} catch {
    print("⚠️ Firebase rollback failed — the user will need to try again later")
}
```

The user then sees a localized message (`SIGNUP_BACKEND_UNAVAILABLE`, `SIGNUP_BACKEND_UNAUTHORIZED` or `SIGNUP_BACKEND_AUTH_ISSUE` depending on the error type) and can retry their signup with the same email — since the Firebase account has been deleted, there is no longer any collision.

### 4. Initial consents (GDPR)

`recordInitialConsents(uid:acceptedTerms:acceptedPrivacy:)` sends two `POST /consents` (one per type). This is **best-effort**: a failure does not cancel the signup, but is logged. GDPR traceability relies on the guarantee that these calls are made; a reconciliation mechanism may be added if logs show recurring failures.

### 5. Asynchronous email verification

`user.sendEmailVerification` is called after the successful `POST /users` (and not before — this is intentional). This guarantees that the user is never prompted to verify their email before their Mongo document exists.

The verification email is asynchronous on the Firebase side. The user lands on `VerifyEmailView`, which offers a **"Resend"** button wired directly to `sendEmailVerification()`.

## Edge cases and errors

| Situation | Behavior |
|---|---|
| Backend fully down (network timeout) | 3 retries with backoff, then Firebase rollback. The user sees `SIGNUP_BACKEND_UNAVAILABLE`. |
| API key stale after a server-side rotation | Backend returns `401 INVALID_API_KEY`. Immediate Firebase rollback, message `SIGNUP_BACKEND_UNAUTHORIZED`. |
| Invalid Firebase email (`tooManyRequests`) | The verification email is not sent, but the account is properly created in the database. The user sees an inline message and can retry via the "Resend" button on `VerifyEmailView`. |
| Network connection dropped during the call | Retry once (see `performWithRetry` in `NetworkManager`) then failure → rollback. |

## Signing up from a guest session (F17)

When `Auth.auth().currentUser?.isAnonymous == true`, all three paths (email, Sign in with Apple, Google) **link** the new credential to the session instead of creating another one:

1. `GuestLinking.attempt` calls `User.link(with:)` (`EmailAuthProvider.credential`, `OAuthProvider.appleCredential`, `GoogleAuthProvider.credential`). The uid does not change.
2. The ID token is **force-refreshed** (`getIDTokenResult(forcingRefresh: true)`) before any backend call: the token issued before the link still carries the `anonymous` provider, which `RequireAccount` rejects (`403 ACCOUNT_REQUIRED`). `NetworkManager` reads `currentUser.getIDToken()`, so it then serves the refreshed token.
3. Everything else is unchanged for Apple and Google: `POST /users`, consents, `apple-link` exchange. For email, the profile and consents are deferred until verification (see below).

Gardens follow without migration: on the backend they are keyed by uid, on the device the `scene_*.json` / WorldMap files and the `LocalDataOwnership` claims stay valid. No local data is purged at link time; only a guest's explicit log out (`exitToAuthentication`) keeps its behaviour.

After an email link, the usual rollback (`user.delete()`) is never used: it would delete the guest's uid and gardens.

### Account already exists

`credentialAlreadyInUse` or `emailAlreadyInUse`: **no merge**. An alert (`GUEST_LINK_CONFLICT_*`) warns that the guest's gardens will not be transferred to the existing account. On confirmation, the pre-F17 behaviour applies: the guest session is closed (local consents cleared, files kept but hidden from the next account), then the user signs in to the existing account. For Apple and Google, the updated credential provided by Firebase is used.

### Entry points

- the "Create an account" alert (`AccountRequiredAlert`, e.g. from AR placement) opens sign-up without closing the session;
- a guest's profile offers "Create an account". It observes `GuestSessionState`, so the button disappears as soon as the link succeeds. `addStateDidChangeListener` does not fire on `link(with:)`, since the uid does not change; `GuestLinking.attempt` therefore signals the link (`markLinked()`), and the Firebase listeners (user and token) cover sign-in and sign-out.
- the name, the initials and the camera greeting follow `AccountIdentityState` (`AccountIdentity.swift`), re-read on link and after the name is saved: Firebase does not signal a `displayName` change.

**Account name.** The provider's name wins (`AccountIdentity.resolvedName`): Apple only gives it on the first authorization. Right after a Google `link(with:)`, the Firebase `displayName` is still empty, so the name comes from the Google profile. It is written to Firebase if missing, then sent to the backend profile.

**Name typed at email sign-up.** The Profile only reads the Firebase `displayName`. The typed name (first and last name, `AccountIdentity.signUpFullName`) is therefore written there, never over an existing name (`commitDisplayNameIfMissing`):
- regular sign-up: after `POST /users`, before the verification email;
- guest session linking: right at linking (a Firebase call, which the verification gate does not block), then again after the deferred profile is created (`LinkedProfileCompletion`), in case the app was closed in between.

Up to 1.1.1 (2), neither path wrote the name, and the Profile showed "User". For those accounts, `DisplayNameRepair.repairIfNeeded()` copies the backend profile name (`GET /users/:uid`) into Firebase when the Profile loads, only if Firebase has none and never for a guest session.

That screen shows neither "Log in" nor "Continue without an account".

Code: `ArboreUi/ArboreUi/LoginAuth/GuestLinking.swift`. Tests: `GuestLinkingTests`, `LiaisonInviteUITests`.

### Known limitation: unverified email after a link

A linked email is not verified. The backend only exempts `POST /users` and `DELETE /users` from the `EMAIL_NOT_VERIFIED` check (`requiresVerifiedEmail`, `ArboreBackend/middleware/firebase_auth.go:256`), and `NetworkManager` answers that code by signing out. During the verification screen the client therefore makes **no** authenticated call: `EmailVerificationGate` makes `NetworkManager` refuse every request while the linked account is unverified, and the profile (`POST /users`) then the consents are deferred. They are sent, in that order, when the user taps "I've verified" (`LinkedProfileCompletion`). Cancelling the screen closes the session; the uid and gardens are kept.

The gate lives only in memory, while the pending profile is stored on the device (`PendingLinkedProfileStore`). If the app is relaunched before verification, `EmailVerificationResume.rearmIfNeeded()` re-arms the gate at launch (`AppDelegate`, right after `FirebaseApp.configure()`), and `LoginView` reopens the verification screen instead of Home. The three conditions: email provider (`password`), unverified email, and a pending profile for that same uid. Without this, the first authenticated call would get `EMAIL_NOT_VERIFIED` and the app would sign out. On this reopened screen, "Cancel" also closes the session; signing in by email completes the profile once the address is verified.

### Technical debt: `restartMainInterface`

After signing in to an existing account from a guest session (Apple, Google), the already-mounted home screen would show the previous account's gardens. `GuestSession.restartMainInterface()` therefore flips `isLoggedIn` to false then back to true 0.3 s later to rebuild `MainView`. This workaround is accepted. Lead: a session identifier (for example the current uid) observed by the home screen, which reloads when it changes.

## Backend-side checks

The `createUser` handler in `main.go` enforces strict discipline:

1. The `uid` from the body is **ignored** and overwritten by `tokenUID` extracted from the Firebase middleware. Prevents a user from registering a document with another user's uid.
2. No application-level uniqueness check — the iOS side already handles this case upstream via Firebase.

The `uid_1` index on the `users` collection **is unique**, created at startup by `ensureIndexesAtStartup` (`ArboreBackend/indexes.go`) and asserted by a test. Two concurrent signups therefore cannot produce two documents for the same `uid`. This page claimed the opposite — "no unique index as of today, to be added" — until 2026-11-13.

## Metrics and observability

No structured metrics are emitted from the iOS client for this flow: the only local traces are the `print` statements in `saveAuthDB.swift`, readable in the debugger and in Console.app. **Crashes**, however, have reached Sentry since build 29, anonymously by default — see [`../operations/observability.md`](../operations/observability.md). The Firebase Crashlytics instrumentation this page announced "in Sprint 4" was never done and will not be: Sentry fills that role.

## Out of scope for this flow

- The existing **login** (returning user) does not go through this flow. See `LoginView` → `Auth.auth().signIn(...)`.
- **Google Sign-In** also creates an account if the user is new, via `saveUserToBackendIfNeeded`, which checks for the existence of the Mongo document before insertion. The rollback is not implemented there because the cost of an orphan is lower (no password to forget). A review of this flow is tracked in the subtasks of issue #137.
- The post-signup **name editing flow** is documented in the per-screen spec of `PersonalDetailsView` (Phase 4) and goes through `PATCH /users/me` introduced in #138.
