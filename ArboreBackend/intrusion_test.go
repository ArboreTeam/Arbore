package main

// intrusion_test.go — tests d'intrusion applicatifs (volet B du périmètre de
// sécurité, 23/12/2026).
//
// Le test d'intrusion se fait ici, et non depuis l'extérieur : aucun scan, aucune
// requête vers la production ni le dev. Chaque test frappe le routeur RÉEL
// (`buildRouter`), avec la vraie chaîne de gardes : clé d'API, vérification du
// jeton par le SDK Firebase, limiteur, plafond de corps, handler.
//
// Deux simulations seulement, et toutes deux hors réseau :
//
//   - **Firebase en mode émulateur** (`FIREBASE_AUTH_EMULATOR_HOST`). Le SDK y
//     vérifie tout le contenu du jeton — projet (`aud`), émetteur (`iss`),
//     sujet, dates d'émission et d'expiration — mais PAS la signature. Il
//     demande aussi à l'émulateur si le compte est désactivé ou ses jetons
//     révoqués : un faux émulateur `httptest`, dans le processus, y répond.
//     Ce que ces tests prouvent : un jeton expiré, d'un autre projet, mal formé,
//     révoqué ou d'un compte désactivé est refusé, et l'uid du jeton est le seul
//     qui compte. Ce qu'ils ne prouvent pas : le refus d'un jeton forgé, qui
//     repose sur la vérification de signature du SDK en production (clés
//     publiques de Google, non joignables ici).
//   - **Mongo simulé** (`mtest`, mode Mock). Une base simulée ne filtre rien : elle
//     rend ce qu'on lui donne. Les tests d'accès croisé vérifient donc la
//     REQUÊTE envoyée à la base — son filtre doit porter l'uid de l'appelant,
//     et lui seul — puis la réponse rendue quand la base ne trouve rien.
//
// Le client Firebase émulé est posé par test et retiré après lui
// (`middleware.RemplacerClientAuthPourTests`) : les autres tests du paquet
// retrouvent le client absent, comme avant.
//
// Règle du périmètre : un test qui révèle une vraie faille n'est PAS accompagné
// de sa correction. Il est marqué `t.Skip` avec la référence du constat, et la
// correction vient dans une PR à part, qui le réactive.

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"sync"
	"testing"
	"time"

	"ArboreBackend/middleware"

	firebase "firebase.google.com/go/v4"
	"firebase.google.com/go/v4/auth"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
	"go.mongodb.org/mongo-driver/bson"
	"go.mongodb.org/mongo-driver/bson/primitive"
	"go.mongodb.org/mongo-driver/mongo/integration/mtest"
	"google.golang.org/api/option"
)

const (
	projetIntrusion   = "arbore-tests-intrusion"
	cleAPIIntrusion   = "cle-api-tests-intrusion"
	cleIntIntrusion   = "cle-interne-tests-intrusion"
	uidA              = "utilisateur-a"
	uidB              = "utilisateur-b"
	uidDesactive      = "utilisateur-desactive"
	uidRevoque        = "utilisateur-revoque"
	espaceNomsJardins = "arbore.gardens"
)

var (
	firebaseEmuleUneFois sync.Once
	clientAuthEmule      *auth.Client
)

// preparerFirebaseEmule pose, pour la durée du test, un vrai client Firebase
// Admin en mode émulateur, et remet le précédent à la fin. Le client est créé
// une fois pour le binaire ; le faux émulateur qu'il interroge vit aussi
// longtemps que lui. Aucun compte de service, aucun appel réseau.
func preparerFirebaseEmule(t *testing.T) {
	t.Helper()
	firebaseEmuleUneFois.Do(func() {
		emulateur := httptest.NewServer(http.HandlerFunc(fauxEmulateurAuth))
		// Le SDK lit cette variable à la création du client seulement : elle
		// est retirée aussitôt, pour ne rien laisser aux autres tests.
		precedent, avait := os.LookupEnv("FIREBASE_AUTH_EMULATOR_HOST")
		require.NoError(t, os.Setenv("FIREBASE_AUTH_EMULATOR_HOST", strings.TrimPrefix(emulateur.URL, "http://")))
		app, err := firebase.NewApp(context.Background(), &firebase.Config{ProjectID: projetIntrusion}, option.WithoutAuthentication())
		require.NoError(t, err)
		clientAuthEmule, err = app.Auth(context.Background())
		require.NoError(t, err)
		if avait {
			_ = os.Setenv("FIREBASE_AUTH_EMULATOR_HOST", precedent)
		} else {
			_ = os.Unsetenv("FIREBASE_AUTH_EMULATOR_HOST")
		}
	})
	t.Cleanup(middleware.RemplacerClientAuthPourTests(clientAuthEmule))
}

// fauxEmulateurAuth répond à la seule requête que le SDK fait à l'émulateur
// lors d'une vérification : `accounts:lookup`, pour savoir si le compte est
// désactivé ou si ses jetons ont été révoqués après leur émission.
func fauxEmulateurAuth(w http.ResponseWriter, r *http.Request) {
	if !strings.HasSuffix(r.URL.Path, "/accounts:lookup") {
		http.NotFound(w, r)
		return
	}
	var demande struct {
		LocalID []string `json:"localId"`
	}
	if err := json.NewDecoder(r.Body).Decode(&demande); err != nil || len(demande.LocalID) != 1 {
		http.Error(w, "requête inattendue", http.StatusBadRequest)
		return
	}
	uid := demande.LocalID[0]
	compte := map[string]any{"localId": uid, "disabled": uid == uidDesactive}
	if uid == uidRevoque {
		// Jetons révoqués « maintenant » : tout jeton émis avant est refusé.
		compte["validSince"] = fmt.Sprint(time.Now().Unix())
	}
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(map[string]any{"users": []any{compte}})
}

// jeton fabrique un jeton d'identité Firebase valide pour `uid`, que `modifier`
// peut altérer (expiration, projet, émetteur…). Non signé : voir l'en-tête.
func jeton(uid string, modifier func(map[string]any)) string {
	maintenant := time.Now().Unix()
	charge := map[string]any{
		"iss":            "https://securetoken.google.com/" + projetIntrusion,
		"aud":            projetIntrusion,
		"sub":            uid,
		"user_id":        uid,
		"iat":            maintenant - 60,
		"auth_time":      maintenant - 60,
		"exp":            maintenant + 3600,
		"email":          uid + "@exemple.invalid",
		"email_verified": true,
		"firebase":       map[string]any{"sign_in_provider": "password"},
	}
	if modifier != nil {
		modifier(charge)
	}
	entete, _ := json.Marshal(map[string]string{"alg": "none", "typ": "JWT", "kid": "test"})
	corps, _ := json.Marshal(charge)
	return base64.RawURLEncoding.EncodeToString(entete) + "." +
		base64.RawURLEncoding.EncodeToString(corps) + "." +
		base64.RawURLEncoding.EncodeToString([]byte("signature-non-verifiee"))
}

// routeurIntrusion construit le routeur de production, réglé pour les tests.
func routeurIntrusion(t *testing.T) http.Handler {
	t.Helper()
	preparerFirebaseEmule(t)
	t.Setenv("ARBORE_API_KEY", cleAPIIntrusion)
	t.Setenv("ARBORE_API_KEY_TEST", "")
	t.Setenv("ARBORE_INTERNAL_KEY", cleIntIntrusion)
	t.Setenv("ARBORE_ADMIN_UIDS", "")
	t.Setenv("CORS_ALLOWED_ORIGINS", "https://web.arbore.app")
	t.Setenv("GIN_MODE", "test")
	return buildRouter()
}

type requete struct {
	methode, chemin, corps string
	jeton                  string // vide : pas d'en-tête Authorization
	sansCleAPI             bool
	entetes                map[string]string
}

func envoyer(h http.Handler, r requete) *httptest.ResponseRecorder {
	var corps *strings.Reader
	if r.corps != "" {
		corps = strings.NewReader(r.corps)
	} else {
		corps = strings.NewReader("")
	}
	req := httptest.NewRequest(r.methode, r.chemin, corps)
	if r.corps != "" {
		req.Header.Set("Content-Type", "application/json")
	}
	if !r.sansCleAPI {
		req.Header.Set("X-API-Key", cleAPIIntrusion)
	}
	if r.jeton != "" {
		req.Header.Set("Authorization", "Bearer "+r.jeton)
	}
	for k, v := range r.entetes {
		req.Header.Set(k, v)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

// commandes rend toutes les commandes parties vers la base simulée.
func commandes(mt *mtest.T) []bson.Raw {
	var sorties []bson.Raw
	for _, e := range mt.GetAllStartedEvents() {
		sorties = append(sorties, e.Command)
	}
	return sorties
}

// uidDuFiltre lit le critère `uid` d'un filtre Mongo. Il accepte les deux
// formes sûres — `"uid": "x"` et `"uid": {"$eq": "x"}` — et échoue sur tout
// le reste : un opérateur comme `$ne` ou `$in` élargirait la requête.
func uidDuFiltre(t *testing.T, filtre bson.Raw) string {
	t.Helper()
	valeur, err := filtre.LookupErr("uid")
	require.NoError(t, err, "le filtre doit porter l'uid de l'appelant : %s", filtre)
	if s, ok := valeur.StringValueOK(); ok {
		return s
	}
	doc, ok := valeur.DocumentOK()
	require.True(t, ok, "uid de type inattendu dans le filtre : %s", filtre)
	elements, err := doc.Elements()
	require.NoError(t, err)
	require.Len(t, elements, 1, "uid ne doit porter qu'un seul critère : %s", filtre)
	require.Equal(t, "$eq", elements[0].Key(), "seul $eq est sûr sur uid : %s", filtre)
	s, ok := elements[0].Value().StringValueOK()
	require.True(t, ok)
	return s
}

func filtreDe(t *testing.T, commande bson.Raw) bson.Raw {
	t.Helper()
	if f, err := commande.LookupErr("filter"); err == nil {
		return f.Document()
	}
	for _, tableau := range []string{"updates", "deletes"} {
		if v, err := commande.LookupErr(tableau); err == nil {
			premier, err := v.Array().IndexErr(0)
			require.NoError(t, err)
			return premier.Value().Document().Lookup("q").Document()
		}
	}
	t.Fatalf("commande sans filtre : %s", commande)
	return nil
}

func vide() bson.D { return mtest.CreateCursorResponse(0, espaceNomsJardins, mtest.FirstBatch) }

// =============================================================================
// 0. Témoin : un jeton valide passe bien toute la chaîne
// =============================================================================

// Sans ce témoin, tous les refus ci-dessous pourraient venir d'une chaîne qui
// refuse TOUT (Firebase mal initialisé, clé d'API mal lue) et passer pour une
// protection.
func TestIntrusion_Temoin_JetonValideAtteintLeHandler(t *testing.T) {
	mt := mtest.New(t, mtest.NewOptions().ClientType(mtest.Mock))
	mt.Run("GET /gardens", func(mt *mtest.T) {
		brancherClientSimule(mt.T, mt.Client)
		h := routeurIntrusion(mt.T)
		mt.AddMockResponses(vide())

		rec := envoyer(h, requete{methode: http.MethodGet, chemin: "/gardens", jeton: jeton(uidA, nil)})

		require.Equal(mt, http.StatusOK, rec.Code, rec.Body.String())
		cmds := commandes(mt)
		require.Len(mt, cmds, 1)
		assert.Equal(mt, uidA, uidDuFiltre(mt.T, filtreDe(mt.T, cmds[0])))
	})
}

// =============================================================================
// 1. Authentification : jeton absent, expiré, mal formé, d'un autre projet
// =============================================================================

func TestIntrusion_JetonsRefuses(t *testing.T) {
	maintenant := time.Now().Unix()
	cas := []struct {
		nom           string
		autorisation  string // valeur brute de l'en-tête Authorization ; "" = absent
		sansCleAPI    bool
		cleAPI        string
		codeAttendu   int
		erreurAttendu string
	}{
		{nom: "sans en-tête Authorization", codeAttendu: 401, erreurAttendu: "MISSING_AUTH_HEADER"},
		{nom: "schéma Basic", autorisation: "Basic dXNlcjpwYXNz", codeAttendu: 401, erreurAttendu: "INVALID_AUTH_FORMAT"},
		{nom: "Bearer sans jeton", autorisation: "Bearer", codeAttendu: 401, erreurAttendu: "INVALID_AUTH_FORMAT"},
		{nom: "Bearer avec deux jetons", autorisation: "Bearer a b", codeAttendu: 401, erreurAttendu: "INVALID_AUTH_FORMAT"},
		{nom: "jeton à deux segments", autorisation: "Bearer abc.def", codeAttendu: 401, erreurAttendu: "INVALID_TOKEN"},
		{nom: "jeton illisible", autorisation: "Bearer !!!.@@@.###", codeAttendu: 401, erreurAttendu: "INVALID_TOKEN"},
		{nom: "jeton vide en base64", autorisation: "Bearer ..", codeAttendu: 401, erreurAttendu: "INVALID_TOKEN"},
		{nom: "jeton expiré", autorisation: "Bearer " + jeton(uidA, func(c map[string]any) {
			c["iat"], c["auth_time"], c["exp"] = maintenant-7200, maintenant-7200, maintenant-3600
		}), codeAttendu: 401, erreurAttendu: "INVALID_TOKEN"},
		{nom: "jeton émis dans le futur", autorisation: "Bearer " + jeton(uidA, func(c map[string]any) {
			c["iat"] = maintenant + 3600
		}), codeAttendu: 401, erreurAttendu: "INVALID_TOKEN"},
		{nom: "jeton d'un autre projet Firebase", autorisation: "Bearer " + jeton(uidA, func(c map[string]any) {
			c["aud"], c["iss"] = "un-autre-projet", "https://securetoken.google.com/un-autre-projet"
		}), codeAttendu: 401, erreurAttendu: "INVALID_TOKEN"},
		{nom: "bon projet mais émetteur étranger", autorisation: "Bearer " + jeton(uidA, func(c map[string]any) {
			c["iss"] = "https://emetteur.invalid/" + projetIntrusion
		}), codeAttendu: 401, erreurAttendu: "INVALID_TOKEN"},
		{nom: "jeton personnalisé présenté comme jeton d'identité", autorisation: "Bearer " + jeton(uidA, func(c map[string]any) {
			c["aud"] = "https://identitytoolkit.googleapis.com/google.identity.identitytoolkit.v1.IdentityToolkit"
		}), codeAttendu: 401, erreurAttendu: "INVALID_TOKEN"},
		{nom: "sujet vide", autorisation: "Bearer " + jeton("", nil), codeAttendu: 401, erreurAttendu: "INVALID_TOKEN"},
		{nom: "sujet de plus de 128 caractères", autorisation: "Bearer " + jeton(strings.Repeat("a", 129), nil), codeAttendu: 401, erreurAttendu: "INVALID_TOKEN"},
		{nom: "compte désactivé", autorisation: "Bearer " + jeton(uidDesactive, nil), codeAttendu: 401, erreurAttendu: "INVALID_TOKEN"},
		{nom: "jeton révoqué", autorisation: "Bearer " + jeton(uidRevoque, nil), codeAttendu: 401, erreurAttendu: "INVALID_TOKEN"},
		{nom: "jeton valide sans clé d'API", autorisation: "Bearer " + jeton(uidA, nil), sansCleAPI: true, codeAttendu: 401, erreurAttendu: "MISSING_API_KEY"},
		{nom: "jeton valide avec une mauvaise clé d'API", autorisation: "Bearer " + jeton(uidA, nil), cleAPI: "mauvaise-cle", codeAttendu: 401, erreurAttendu: "INVALID_API_KEY"},
	}

	routes := []struct{ methode, chemin, corps string }{
		{http.MethodGet, "/gardens", ""},
		{http.MethodGet, "/gardens/" + primitive.NewObjectID().Hex(), ""},
		{http.MethodPut, "/gardens/" + primitive.NewObjectID().Hex(), `{"name":"x"}`},
		{http.MethodDelete, "/gardens/" + primitive.NewObjectID().Hex(), ""},
		{http.MethodGet, "/users/" + uidA, ""},
		{http.MethodPatch, "/users/me", `{"name":"x"}`},
		{http.MethodGet, "/users/export", ""},
		{http.MethodDelete, "/users", ""},
		{http.MethodGet, "/consents", ""},
		{http.MethodPost, "/plants", `{"name":"x"}`},
	}

	mt := mtest.New(t, mtest.NewOptions().ClientType(mtest.Mock))
	for _, c := range cas {
		for _, r := range routes {
			mt.Run(c.nom+" — "+r.methode+" "+r.chemin, func(mt *mtest.T) {
				brancherClientSimule(mt.T, mt.Client)
				h := routeurIntrusion(mt.T)
				entetes := map[string]string{}
				if c.autorisation != "" {
					entetes["Authorization"] = c.autorisation
				}
				if c.cleAPI != "" {
					entetes["X-API-Key"] = c.cleAPI
				}
				rec := envoyer(h, requete{methode: r.methode, chemin: r.chemin, corps: r.corps,
					sansCleAPI: c.sansCleAPI, entetes: entetes})

				require.Equal(mt, c.codeAttendu, rec.Code, rec.Body.String())
				assert.Equal(mt, c.erreurAttendu, codeErreur(mt.T, rec))
				assert.Empty(mt, commandes(mt), "aucune requête en base avant l'authentification")
				assertSansDonnees(mt.T, rec)
			})
		}
	}
}

// assertSansDonnees : une réponse de refus ne porte qu'un message et un code.
func assertSansDonnees(t *testing.T, rec *httptest.ResponseRecorder) {
	t.Helper()
	var corps map[string]any
	require.NoError(t, json.Unmarshal(rec.Body.Bytes(), &corps), rec.Body.String())
	for cle := range corps {
		assert.Contains(t, []string{"error", "code", "message"}, cle,
			"champ inattendu dans une réponse de refus : %q", cle)
	}
	assert.NotContains(t, rec.Body.String(), uidB)
}

// Un compte invité (connexion anonyme) n'atteint pas les routes de compte.
func TestIntrusion_InviteRefuseSurLesRoutesDeCompte(t *testing.T) {
	invite := jeton("invite-1", func(c map[string]any) {
		c["firebase"] = map[string]any{"sign_in_provider": "anonymous"}
		delete(c, "email")
		delete(c, "email_verified")
	})
	mt := mtest.New(t, mtest.NewOptions().ClientType(mtest.Mock))
	for _, r := range []struct{ methode, chemin, corps string }{
		{http.MethodGet, "/users/invite-1", ""},
		{http.MethodPatch, "/users/me", `{"name":"x"}`},
		{http.MethodGet, "/consents", ""},
		{http.MethodPost, "/consents", `{"type":"privacy","accepted":true}`},
	} {
		mt.Run(r.methode+" "+r.chemin, func(mt *mtest.T) {
			brancherClientSimule(mt.T, mt.Client)
			h := routeurIntrusion(mt.T)
			rec := envoyer(h, requete{methode: r.methode, chemin: r.chemin, corps: r.corps, jeton: invite})
			require.Equal(mt, http.StatusForbidden, rec.Code, rec.Body.String())
			assert.Empty(mt, commandes(mt))
		})
	}
}

// Un utilisateur ordinaire n'atteint ni l'administration ni les routes internes.
func TestIntrusion_RoutesAdministrationEtInternes(t *testing.T) {
	mt := mtest.New(t, mtest.NewOptions().ClientType(mtest.Mock))
	for _, r := range []struct {
		methode, chemin, corps string
		entetes                map[string]string
		code                   int
	}{
		{http.MethodPost, "/plants", `{"name":"x"}`, nil, http.StatusForbidden},
		// Un rôle réclamé dans un en-tête ou le corps ne vaut rien.
		{http.MethodPost, "/plants", `{"name":"x","role":"admin"}`, map[string]string{"X-Role": "admin", "X-Admin": "true"}, http.StatusForbidden},
		{http.MethodPost, "/models/thumbnails/" + primitive.NewObjectID().Hex(), "", nil, http.StatusForbidden},
		// Routes internes : le jeton d'utilisateur ne remplace pas la clé interne.
		{http.MethodGet, "/internal/plants", "", nil, http.StatusUnauthorized},
		{http.MethodPost, "/internal/test-accounts/verify", `{}`, nil, http.StatusUnauthorized},
		{http.MethodGet, "/internal/plants", "", map[string]string{middleware.HeaderInternalKey: "devinee"}, http.StatusUnauthorized},
	} {
		mt.Run(r.methode+" "+r.chemin, func(mt *mtest.T) {
			brancherClientSimule(mt.T, mt.Client)
			h := routeurIntrusion(mt.T)
			rec := envoyer(h, requete{methode: r.methode, chemin: r.chemin, corps: r.corps,
				jeton: jeton(uidA, nil), entetes: r.entetes})
			require.Equal(mt, r.code, rec.Code, rec.Body.String())
			assert.Empty(mt, commandes(mt))
		})
	}
}

// =============================================================================
// 2. Accès aux ressources d'un autre utilisateur
// =============================================================================

func TestIntrusion_AccesCroise_Jardins(t *testing.T) {
	jardinDeB := primitive.NewObjectID()
	chemin := "/gardens/" + jardinDeB.Hex()

	mt := mtest.New(t, mtest.NewOptions().ClientType(mtest.Mock))

	mt.Run("lire le jardin de B", func(mt *mtest.T) {
		brancherClientSimule(mt.T, mt.Client)
		h := routeurIntrusion(mt.T)
		mt.AddMockResponses(vide()) // la base ne trouve rien : le filtre exige uid = A

		rec := envoyer(h, requete{methode: http.MethodGet, chemin: chemin, jeton: jeton(uidA, nil)})

		require.Equal(mt, http.StatusNotFound, rec.Code, rec.Body.String())
		assertSansDonnees(mt.T, rec)
		cmds := commandes(mt)
		require.Len(mt, cmds, 1)
		filtre := filtreDe(mt.T, cmds[0])
		assert.Equal(mt, uidA, uidDuFiltre(mt.T, filtre))
		assert.Equal(mt, jardinDeB, filtre.Lookup("_id").ObjectID())
	})

	mt.Run("modifier le jardin de B, et tenter de se l'attribuer", func(mt *mtest.T) {
		brancherClientSimule(mt.T, mt.Client)
		h := routeurIntrusion(mt.T)
		mt.AddMockResponses(mtest.CreateSuccessResponse(bson.E{Key: "n", Value: 0}, bson.E{Key: "nModified", Value: 0}))

		corps := fmt.Sprintf(`{"name":"pris","uid":%q,"plants":[],"_id":"%s"}`, uidA, jardinDeB.Hex())
		rec := envoyer(h, requete{methode: http.MethodPut, chemin: chemin, corps: corps, jeton: jeton(uidA, nil)})

		require.Equal(mt, http.StatusNotFound, rec.Code, rec.Body.String())
		cmds := commandes(mt)
		require.Len(mt, cmds, 1)
		assert.Equal(mt, uidA, uidDuFiltre(mt.T, filtreDe(mt.T, cmds[0])))
		maj := cmds[0].Lookup("updates").Array().Index(0).Value().Document().Lookup("u").Document()
		champs, err := maj.Lookup("$set").Document().Elements()
		require.NoError(mt, err)
		for _, e := range champs {
			assert.NotContains(mt, []string{"uid", "_id", "createdAt"}, e.Key(),
				"le corps ne doit pas pouvoir réécrire %q", e.Key())
		}
	})

	mt.Run("supprimer le jardin de B", func(mt *mtest.T) {
		brancherClientSimule(mt.T, mt.Client)
		h := routeurIntrusion(mt.T)
		mt.AddMockResponses(mtest.CreateSuccessResponse(bson.E{Key: "n", Value: 0}))

		rec := envoyer(h, requete{methode: http.MethodDelete, chemin: chemin, jeton: jeton(uidA, nil)})

		require.Equal(mt, http.StatusNotFound, rec.Code, rec.Body.String())
		cmds := commandes(mt)
		require.Len(mt, cmds, 1)
		assert.Equal(mt, uidA, uidDuFiltre(mt.T, filtreDe(mt.T, cmds[0])))
	})

	mt.Run("lister : seulement les jardins de l'appelant, même avec ?uid=B", func(mt *mtest.T) {
		brancherClientSimule(mt.T, mt.Client)
		h := routeurIntrusion(mt.T)
		mt.AddMockResponses(vide())

		rec := envoyer(h, requete{methode: http.MethodGet, chemin: "/gardens?uid=" + uidB + "&uid[$ne]=x",
			jeton: jeton(uidA, nil)})

		require.Equal(mt, http.StatusOK, rec.Code, rec.Body.String())
		cmds := commandes(mt)
		require.Len(mt, cmds, 1)
		assert.Equal(mt, uidA, uidDuFiltre(mt.T, filtreDe(mt.T, cmds[0])))
	})

	mt.Run("créer un jardin au nom de B", func(mt *mtest.T) {
		brancherClientSimule(mt.T, mt.Client)
		h := routeurIntrusion(mt.T)
		mt.AddMockResponses(mtest.CreateSuccessResponse())

		corps := fmt.Sprintf(`{"name":"cadeau","uid":%q}`, uidB)
		rec := envoyer(h, requete{methode: http.MethodPost, chemin: "/gardens", corps: corps, jeton: jeton(uidA, nil)})

		require.Equal(mt, http.StatusOK, rec.Code, rec.Body.String())
		cmds := commandes(mt)
		require.Len(mt, cmds, 1)
		doc := cmds[0].Lookup("documents").Array().Index(0).Value().Document()
		assert.Equal(mt, uidA, doc.Lookup("uid").StringValue(), "l'uid du corps est ignoré")
	})
}

func TestIntrusion_AccesCroise_Profil(t *testing.T) {
	mt := mtest.New(t, mtest.NewOptions().ClientType(mtest.Mock))

	for _, r := range []struct{ methode, chemin, corps string }{
		{http.MethodGet, "/users/" + uidB, ""},
		{http.MethodGet, "/users/" + uidB + "/photo", ""},
		{http.MethodPost, "/users/" + uidB + "/photo", ""},
	} {
		mt.Run(r.methode+" "+r.chemin+" avec le jeton de A", func(mt *mtest.T) {
			brancherClientSimule(mt.T, mt.Client)
			h := routeurIntrusion(mt.T)
			rec := envoyer(h, requete{methode: r.methode, chemin: r.chemin, corps: r.corps, jeton: jeton(uidA, nil)})
			require.Equal(mt, http.StatusForbidden, rec.Code, rec.Body.String())
			assert.Empty(mt, commandes(mt), "refus avant toute lecture en base")
			assertSansDonnees(mt.T, rec)
		})
	}

	mt.Run("PATCH /users/me ne touche que l'appelant, et ignore rôle, abonnement et bannissement", func(mt *mtest.T) {
		brancherClientSimule(mt.T, mt.Client)
		h := routeurIntrusion(mt.T)
		mt.AddMockResponses(
			mtest.CreateSuccessResponse(bson.E{Key: "n", Value: 1}, bson.E{Key: "nModified", Value: 1}),
			mtest.CreateCursorResponse(0, "arbore.users", mtest.FirstBatch, bson.D{{Key: "uid", Value: uidA}, {Key: "name", Value: "A"}}),
		)
		corps := fmt.Sprintf(`{"name":"A","uid":%q,"role":"admin","tier":"premium","banned":false,"email":"b@exemple.invalid"}`, uidB)

		rec := envoyer(h, requete{methode: http.MethodPatch, chemin: "/users/me", corps: corps, jeton: jeton(uidA, nil)})

		require.Equal(mt, http.StatusOK, rec.Code, rec.Body.String())
		cmds := commandes(mt)
		require.NotEmpty(mt, cmds)
		for _, cmd := range cmds {
			assert.Equal(mt, uidA, uidDuFiltre(mt.T, filtreDe(mt.T, cmd)))
		}
		maj := cmds[0].Lookup("updates").Array().Index(0).Value().Document().Lookup("u").Document()
		champs, err := maj.Lookup("$set").Document().Elements()
		require.NoError(mt, err)
		for _, e := range champs {
			assert.Contains(mt, []string{"name", "householdSafety", "updatedAt"}, e.Key(),
				"champ réécrit par le corps : %q", e.Key())
		}
	})

	mt.Run("GET /consents ne lit que ceux de l'appelant", func(mt *mtest.T) {
		brancherClientSimule(mt.T, mt.Client)
		h := routeurIntrusion(mt.T)
		mt.AddMockResponses(mtest.CreateCursorResponse(0, "arbore.consents", mtest.FirstBatch))

		rec := envoyer(h, requete{methode: http.MethodGet, chemin: "/consents?uid=" + uidB, jeton: jeton(uidA, nil)})

		require.Equal(mt, http.StatusOK, rec.Code, rec.Body.String())
		cmds := commandes(mt)
		require.Len(mt, cmds, 1)
		assert.Equal(mt, uidA, uidDuFiltre(mt.T, filtreDe(mt.T, cmds[0])))
	})
}

// =============================================================================
// 3. Injections dans les paramètres et le corps
// =============================================================================

func TestIntrusion_Injections(t *testing.T) {
	jardin := "/gardens/" + primitive.NewObjectID().Hex()
	tresLong := strings.Repeat("A", 200_000)

	cas := []struct {
		nom                    string
		methode, chemin, corps string
		codes                  []int // codes acceptables ; jamais 2xx ni 5xx
	}{
		// Opérateurs Mongo dans les paramètres d'URL.
		{"$ne dans l'identifiant du jardin", http.MethodGet, "/gardens/%7B%22%24ne%22%3A1%7D", "", []int{400}},
		{"$gt dans l'identifiant du jardin", http.MethodDelete, "/gardens/%24gt", "", []int{400}},
		{"$ne dans l'identifiant d'une plante", http.MethodGet, "/plants/%7B%22%24ne%22%3Anull%7D?lang=fr", "", []int{400}},
		{"$where dans la langue", http.MethodGet, "/plants?lang=%7B%22%24where%22%3A%22sleep(1000)%22%7D", "", []int{400}},
		// Opérateurs Mongo dans le corps, à la place d'une chaîne.
		{"$ne dans le nom (profil)", http.MethodPatch, "/users/me", `{"name":{"$ne":""}}`, []int{400}},
		{"$gt dans le nom (jardin)", http.MethodPut, jardin, `{"name":{"$gt":""}}`, []int{400}},
		{"$where dans le nom (création)", http.MethodPost, "/gardens", `{"name":{"$where":"sleep(1000)"}}`, []int{400}},
		{"$regex dans le nom (création)", http.MethodPost, "/gardens", `{"name":{"$regex":".*"}}`, []int{400}},
		{"opérateur à la racine du corps", http.MethodPatch, "/users/me", `{"$set":{"role":"admin"}}`, []int{400}},
		// Chaînes très longues.
		{"nom de profil de 200 000 caractères", http.MethodPatch, "/users/me", `{"name":"` + tresLong + `"}`, []int{422}},
		{"identifiant de jardin de 200 000 caractères", http.MethodGet, "/gardens/" + tresLong, "", []int{400, 404, 414, 431}},
		// JSON malformé.
		{"JSON tronqué", http.MethodPatch, "/users/me", `{"name":`, []int{400}},
		{"JSON avec virgule finale", http.MethodPost, "/gardens", `{"name":"x",}`, []int{400}},
		{"tableau à la place d'un objet", http.MethodPatch, "/users/me", `["name","x"]`, []int{400}},
		{"pas du JSON", http.MethodPut, jardin, `name=x&uid=` + uidB, []int{400}},
		{"nombre à la place du nom", http.MethodPatch, "/users/me", `{"name":12}`, []int{400}},
	}

	mt := mtest.New(t, mtest.NewOptions().ClientType(mtest.Mock))
	for _, c := range cas {
		mt.Run(c.nom, func(mt *mtest.T) {
			brancherClientSimule(mt.T, mt.Client)
			h := routeurIntrusion(mt.T)
			rec := envoyer(h, requete{methode: c.methode, chemin: c.chemin, corps: c.corps, jeton: jeton(uidA, nil)})

			assert.Contains(mt, c.codes, rec.Code, "%s → %d : %s", c.nom, rec.Code, abreger(rec.Body.String()))
			assert.Less(mt, rec.Code, 500, "jamais d'erreur serveur")
			assert.Empty(mt, commandes(mt), "aucune requête ne part en base avec une entrée rejetée")
		})
	}

	mt.Run("un opérateur écrit comme texte reste du texte", func(mt *mtest.T) {
		brancherClientSimule(mt.T, mt.Client)
		h := routeurIntrusion(mt.T)
		mt.AddMockResponses(mtest.CreateSuccessResponse())

		rec := envoyer(h, requete{methode: http.MethodPost, chemin: "/gardens", corps: `{"name":"$ne"}`, jeton: jeton(uidA, nil)})

		require.Equal(mt, http.StatusOK, rec.Code, rec.Body.String())
		doc := commandes(mt)[0].Lookup("documents").Array().Index(0).Value().Document()
		assert.Equal(mt, "$ne", doc.Lookup("name").StringValue())
	})

	mt.Run("corps au-delà du plafond : 413", func(mt *mtest.T) {
		brancherClientSimule(mt.T, mt.Client)
		h := routeurIntrusion(mt.T)
		enorme := `{"name":"` + strings.Repeat("x", int(maxJSONBodyBytes)+1) + `"}`

		rec := envoyer(h, requete{methode: http.MethodPost, chemin: "/gardens", corps: enorme, jeton: jeton(uidA, nil)})

		require.Equal(mt, http.StatusRequestEntityTooLarge, rec.Code)
		assert.Equal(mt, "REQUEST_TOO_LARGE", codeErreur(mt.T, rec))
		assert.Empty(mt, commandes(mt))
	})
}

// Le seul filtre construit avec une regex à partir d'une saisie (création de
// plante, réservée à l'administration) échappe les métacaractères : un motif
// à retours arrière catastrophiques ne peut pas atteindre le moteur de Mongo.
func TestIntrusion_FiltreParNomEchappeLaRegex(t *testing.T) {
	for _, saisie := range []string{"(a+)+!", ".*", "^admin$", "a|b", `\`} {
		filtre := plantNameFilter(saisie)
		brut, err := bson.Marshal(filtre)
		require.NoError(t, err)
		assert.NotContains(t, string(brut), "(a+)+!", "motif passé tel quel pour %q", saisie)
		if saisie == ".*" {
			assert.Contains(t, string(brut), `\.\*`)
		}
	}
}

func abreger(s string) string {
	if len(s) > 200 {
		return s[:200] + "…"
	}
	return s
}

// =============================================================================
// 4. Limitation de débit
// =============================================================================

// 120 requêtes par minute et par utilisateur sur l'API. Le test utilise un
// identifiant invalide : le handler répond 400 sans toucher à la base, ce qui
// isole le limiteur.
func TestIntrusion_LimiteDeDebit(t *testing.T) {
	mt := mtest.New(t, mtest.NewOptions().ClientType(mtest.Mock))
	mt.Run("121e requête du même utilisateur : 429", func(mt *mtest.T) {
		brancherClientSimule(mt.T, mt.Client)
		h := routeurIntrusion(mt.T)
		jA := jeton(uidA, nil)

		for i := 1; i <= 120; i++ {
			rec := envoyer(h, requete{methode: http.MethodGet, chemin: "/gardens/pas-un-id", jeton: jA})
			require.Equal(mt, http.StatusBadRequest, rec.Code, "requête %d refusée trop tôt", i)
		}
		rec := envoyer(h, requete{methode: http.MethodGet, chemin: "/gardens/pas-un-id", jeton: jA})
		require.Equal(mt, http.StatusTooManyRequests, rec.Code)
		assert.Equal(mt, "RATE_LIMITED", codeErreur(mt.T, rec))
		assert.NotEmpty(mt, rec.Header().Get("Retry-After"))

		// Changer d'adresse IP ne remet pas le compteur à zéro : la clé est l'uid.
		rec = envoyer(h, requete{methode: http.MethodGet, chemin: "/gardens/pas-un-id", jeton: jA,
			entetes: map[string]string{"CF-Connecting-IP": "198.51.100.7", "X-Forwarded-For": "198.51.100.8"}})
		assert.Equal(mt, http.StatusTooManyRequests, rec.Code)

		// Un autre utilisateur n'est pas touché.
		rec = envoyer(h, requete{methode: http.MethodGet, chemin: "/gardens/pas-un-id", jeton: jeton(uidB, nil)})
		assert.Equal(mt, http.StatusBadRequest, rec.Code)
		assert.Empty(mt, commandes(mt))
	})
}

// =============================================================================
// 5. En-têtes de sécurité
// =============================================================================

func TestIntrusion_CORSNeRenvoiePasUneOrigineEtrangere(t *testing.T) {
	mt := mtest.New(t, mtest.NewOptions().ClientType(mtest.Mock))
	mt.Run("origine étrangère", func(mt *mtest.T) {
		brancherClientSimule(mt.T, mt.Client)
		h := routeurIntrusion(mt.T)
		mt.AddMockResponses(vide())

		rec := envoyer(h, requete{methode: http.MethodGet, chemin: "/gardens", jeton: jeton(uidA, nil),
			entetes: map[string]string{"Origin": "https://pirate.invalid"}})

		assert.NotEqual(mt, "https://pirate.invalid", rec.Header().Get("Access-Control-Allow-Origin"))
		assert.NotEqual(mt, "*", rec.Header().Get("Access-Control-Allow-Origin"))
	})
	mt.Run("pré-requête d'une origine étrangère", func(mt *mtest.T) {
		brancherClientSimule(mt.T, mt.Client)
		h := routeurIntrusion(mt.T)
		rec := envoyer(h, requete{methode: http.MethodOptions, chemin: "/gardens", sansCleAPI: true,
			entetes: map[string]string{"Origin": "https://pirate.invalid", "Access-Control-Request-Method": "DELETE"}})
		assert.Empty(mt, rec.Header().Get("Access-Control-Allow-Origin"))
		assert.Empty(mt, commandes(mt))
	})
}

func TestIntrusion_ReponsesSansFuiteTechnique(t *testing.T) {
	mt := mtest.New(t, mtest.NewOptions().ClientType(mtest.Mock))
	mt.Run("erreur de base : message générique", func(mt *mtest.T) {
		brancherClientSimule(mt.T, mt.Client)
		h := routeurIntrusion(mt.T)
		mt.AddMockResponses(mtest.CreateCommandErrorResponse(mtest.CommandError{
			Code: 13, Name: "Unauthorized", Message: "not authorized on arbore to execute command { find: \"gardens\" } cluster0.secret.mongodb.net",
		}))

		rec := envoyer(h, requete{methode: http.MethodGet, chemin: "/gardens/" + primitive.NewObjectID().Hex(), jeton: jeton(uidA, nil)})

		require.Equal(mt, http.StatusInternalServerError, rec.Code)
		for _, fuite := range []string{"mongodb.net", "not authorized", "gardens\"", "Unauthorized"} {
			assert.NotContains(mt, rec.Body.String(), fuite)
		}
	})
	mt.Run("aucun en-tête qui annonce la pile", func(mt *mtest.T) {
		brancherClientSimule(mt.T, mt.Client)
		h := routeurIntrusion(mt.T)
		rec := envoyer(h, requete{methode: http.MethodGet, chemin: "/health"})
		assert.Empty(mt, rec.Header().Get("X-Powered-By"))
		assert.Empty(mt, rec.Header().Get("Server"))
	})
}

// Constat S1 du 23/12/2026 : le back ne pose AUCUN en-tête de sécurité, et
// nginx non plus sur api.arbore.app (constat 7 de l'audit BC06). Pour une API
// JSON, le manque qui compte est `X-Content-Type-Options: nosniff` : sans lui,
// un navigateur peut interpréter une réponse comme autre chose que du JSON.
// Le test est écrit et passera dès que la correction, dans une PR à part,
// posera ces en-têtes. Il est neutralisé d'ici là, conformément au périmètre.
func TestIntrusion_EnTetesDeSecurite(t *testing.T) {
	if os.Getenv("ARBORE_INTRUSION_STRICT") != "1" {
		t.Skip("constat S1 (23/12/2026) : en-têtes de sécurité absents des réponses de l'API — correction attendue dans une PR séparée")
	}
	mt := mtest.New(t, mtest.NewOptions().ClientType(mtest.Mock))
	for _, r := range []requete{
		{methode: http.MethodGet, chemin: "/health"},
		{methode: http.MethodGet, chemin: "/gardens"},           // refus : 401
		{methode: http.MethodGet, chemin: "/gardens/pas-un-id"}, // erreur : 400
	} {
		r := r
		mt.Run(r.chemin, func(mt *mtest.T) {
			brancherClientSimule(mt.T, mt.Client)
			h := routeurIntrusion(mt.T)
			if r.chemin == "/gardens/pas-un-id" {
				r.jeton = jeton(uidA, nil)
			}
			rec := envoyer(h, r)
			assert.Equal(mt, "nosniff", rec.Header().Get("X-Content-Type-Options"))
			assert.Equal(mt, "DENY", rec.Header().Get("X-Frame-Options"))
			assert.NotEmpty(mt, rec.Header().Get("Referrer-Policy"))
			if r.jeton != "" {
				assert.Contains(mt, rec.Header().Get("Cache-Control"), "no-store",
					"une réponse authentifiée ne doit pas être gardée en cache")
			}
		})
	}
}
