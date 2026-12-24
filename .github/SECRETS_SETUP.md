# 🔐 Configuration des Secrets GitHub pour le CI

Ce document explique comment configurer les secrets GitHub nécessaires pour que le CI fonctionne avec Firebase et le backend.

## 📋 Secrets Requis

### 1. `GOOGLE_SERVICE_INFO_PLIST_BASE64`

**Description**: Fichier de configuration Firebase encodé en base64

**Comment l'obtenir**:

```bash
# Depuis le répertoire ArboreUi
base64 -i ArboreUi/ArboreUi/GoogleService-Info.plist | pbcopy
```

Cela copie le fichier encodé dans votre presse-papier.

**Comment le configurer**:
1. Allez sur GitHub → Repository Settings → Secrets and variables → Actions
2. Cliquez sur "New repository secret"
3. Nom: `GOOGLE_SERVICE_INFO_PLIST_BASE64`
4. Valeur: Collez le contenu encodé
5. Cliquez sur "Add secret"

---

### 2. `ARBORE_API_KEY`

**Description**: Clé API pour authentifier l'application iOS auprès du backend

**Format**: `arbore_ios_v1_<64 alphanumeric chars>`

**⚠️ La clé réelle ne doit jamais apparaître dans le repo.** Demandez-la
à un mainteneur (canal privé).

La source de vérité est **`ops/secrets/prod.enc.env`**, chiffré par sops : les
noms de clés y sont en clair et relisibles en PR, les valeurs non. Pour la lire
ou la changer, il faut la clé age privée de l'environnement
(`~/.config/sops/age/arbore-prod.txt`), qui ne vit jamais dans le dépôt.

> Ne pas aller la chercher dans un `.env` sur la machine : ce fichier est
> **produit** par `deploy.sh` à partir du secret chiffré, donc une valeur
> modifiée là serait écrasée au déploiement suivant, sans avertissement.
> Éditer le secret chiffré en place, jamais déchiffrer-puis-rechiffrer.

**Comment le configurer**:
1. Allez sur GitHub → Repository Settings → Secrets and variables → Actions
2. Cliquez sur "New repository secret"
3. Nom: `ARBORE_API_KEY`
4. Valeur: la clé obtenue par canal sécurisé
5. Cliquez sur "Add secret"

⚠️ **Important**: En production, générez une nouvelle clé API sécurisée

---

### 3. `ARBORE_BACKEND_PROTOCOL`

**Description**: Protocole du backend (http ou https)

**Valeur pour le CI**: `https`

**Comment le configurer**:
1. Allez sur GitHub → Repository Settings → Secrets and variables → Actions
2. Cliquez sur "New repository secret"
3. Nom: `ARBORE_BACKEND_PROTOCOL`
4. Valeur: `https`
5. Cliquez sur "Add secret"

---

### 4. `ARBORE_BACKEND_HOST`

**Description**: Adresse du backend (domaine, et non adresse de machine)

**Valeur pour le CI**: `api.arbore.app`

**Comment le configurer**:
1. Allez sur GitHub → Repository Settings → Secrets and variables → Actions
2. Cliquez sur "New repository secret"
3. Nom: `ARBORE_BACKEND_HOST`
4. Valeur: `api.arbore.app`
5. Cliquez sur "Add secret"

> ⚠️ **Ce document recommandait `<IP de l'ancienne machine>:8080` jusqu'au 2026-10-21.**
> Cette valeur était injoignable : le port 8080 n'est pas ouvert sur
> l'origine, et `:80` comme `:443` n'acceptent que les plages Cloudflare.
> Mesuré depuis une adresse extérieure, `http://<IP de l'ancienne machine>:8080/health`
> ne répond pas — pas davantage depuis les runners GitHub.
>
> Les tests réseau de l'app ne tournaient donc pas contre la production : ils
> sautaient, faute de `/health` accessible. Le domaine, lui, passe par
> Cloudflare et répond de partout.
>
> Le domaine a un second avantage : il ne porte pas d'adresse de machine, donc
> il survit à une migration de VPS (#652). Une adresse en dur demandait de
> penser à ce secret à chaque changement de machine — et personne n'y pensait.

---

---

### 5. Les secrets de l'environnement de DEV, et pourquoi ils comptent

| secret | rôle |
|---|---|
| `ARBORE_DEV_BACKEND_HOST` | `api-dev.arbore.app` |
| `ARBORE_DEV_API_KEY` | clé d'API du backend de dev |
| `ARBORE_API_KEY_TEST` | repli : clé visant la base `arbore_test` de la **production** |

L'étape `🎯 Choisir le backend des tests` donne la **priorité à dev** dès que
les deux premiers existent. Sans eux, le comportement d'avant est conservé à
l'identique : les suites d'intégration iOS visent la production, base
`arbore_test`.

Ce n'est pas une préférence de confort. La route `/internal` de provisionnement
d'un compte de test vérifié **n'existe pas en production**, par construction
(#696) : sans backend de dev, les tests qui ont besoin d'un membre à email
vérifié sautent.

> ⚠️ **À vérifier après une migration de VPS.** `ARBORE_BACKEND_HOST` a porté
> une adresse de machine (`<IP de l'ancienne machine>:8080`) jusqu'au 2026-10-21. Un secret
> ne se relit pas en PR — personne ne voit qu'il a vieilli, et un test qui
> saute ne fait échouer aucune CI. Comparer la date de dernière modification du
> secret à celle de ce document est le réflexe utile.

## ✅ Vérification

Une fois tous les secrets configurés, vous devriez avoir dans vos secrets GitHub Actions:

- ✅ `GOOGLE_SERVICE_INFO_PLIST_BASE64`
- ✅ `ARBORE_API_KEY`
- ✅ `ARBORE_BACKEND_PROTOCOL`
- ✅ `ARBORE_BACKEND_HOST`
- ✅ `ARBORE_DEV_BACKEND_HOST`, `ARBORE_DEV_API_KEY` — pour que les tests
  visent dev et non la production

## 🔒 Sécurité

- ⚠️ **Ne partagez jamais** ces secrets publiquement
- ⚠️ **Ne committez jamais** `Secrets.xcconfig` — il contient le DSN Sentry et
  les clés applicatives.
- ℹ️ **`GoogleService-Info.plist` EST versionné**, délibérément (#456). Son
  contenu — `API_KEY`, `PROJECT_ID`, `BUNDLE_ID` — n'est pas secret : il
  identifie le projet Firebase et se retrouve de toute façon dans le binaire
  distribué. La sécurité repose sur les Security Rules et les domaines
  autorisés, pas sur le masquage de ces valeurs. Même raisonnement que les
  variables `NEXT_PUBLIC_*` du web.

  Le fichier vivant est **`ArboreUi/ArboreUi/GoogleService-Info.plist`** — celui
  que les groupes synchronisés du projet Xcode embarquent. Un second exemplaire
  traînait à `ArboreUi/`, portant l'ancien identifiant `com.ArboreUi` ; il a été
  supprimé.

  L'étape CI qui décodait le secret a été retirée avec lui. **Correction d'une
  affirmation initialement erronée** : elle n'écrivait pas dans deux chemins
  morts. Le job `ios_ui` ayant `working-directory: ./ArboreUi`, sa seconde
  redirection visait bien le fichier vivant et l'écrasait à chaque exécution.

  Le retrait reste justifié — le plist est versionné, donc le secret faisait
  double emploi et pouvait diverger sans que rien ne le signale — mais il
  change le comportement de la CI, contrairement à ce qui avait été annoncé.
  `ios_ui` et `ios_ar` ont été vérifiés verts après le changement.
- ✅ Ces fichiers sont déjà dans `.gitignore`
- ✅ Le CI les recrée automatiquement à partir des secrets

## 🧪 Tester localement

Pour tester que vos secrets sont corrects:

```bash
# Vérifier que GoogleService-Info.plist existe
ls -la ArboreUi/ArboreUi/GoogleService-Info.plist

# Vérifier que Secrets.xcconfig existe
ls -la ArboreUi/Secrets.xcconfig

# Lancer les tests
cd ArboreUi
./ci-ui-local.sh
```

## 🆘 Problèmes courants

### ❌ "GoogleService-Info.plist not found"
→ Vérifiez que `GOOGLE_SERVICE_INFO_PLIST_BASE64` est bien configuré

### ❌ "ARBORE_API_KEY non configurée"
→ Vérifiez que tous les secrets `ARBORE_*` sont configurés

### ❌ Tests d'intégration échouent
→ Vérifiez que le backend est accessible depuis les runners GitHub
→ Vérifiez que l'API Key est correcte

## 📝 Notes pour Firebase

Si vous avez besoin de créer un nouveau projet Firebase pour le CI:

1. Allez sur [Firebase Console](https://console.firebase.google.com/)
2. Créez un nouveau projet "Arbore-CI" ou "Arbore-Test"
3. Téléchargez le nouveau `GoogleService-Info.plist`
4. Encodez-le en base64 et mettez à jour le secret GitHub
5. Activez **Authentication** → **Email/Password**
6. Activez **Firestore Database**

---

**Dernière mise à jour**: 4 novembre 2026 — après la bascule de VPS (#652).
