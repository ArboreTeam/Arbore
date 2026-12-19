package main

// inscriptions_site_test.go — la route publique d'inscription du site vitrine.
//
// Les chemins de refus sont vérifiés sans base : ils ne doivent JAMAIS
// atteindre Mongo. Le chemin nominal passe par le client simulé de `mtest`,
// comme les tests RGPD (voir brancherClientSimule).

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"
	"go.mongodb.org/mongo-driver/bson"
	"go.mongodb.org/mongo-driver/mongo/integration/mtest"
)

// routeurInscriptions monte la route comme buildRouter, avec la limite de
// débit en moins (elle a ses propres tests dans middleware).
func routeurInscriptions() *gin.Engine {
	gin.SetMode(gin.TestMode)
	routeur := gin.New()
	cors := corsInscriptions(originesInscriptionParDefaut)
	routeur.OPTIONS("/public/inscriptions", cors)
	routeur.POST("/public/inscriptions", cors, creerInscriptionSite)
	return routeur
}

func posterInscription(t *testing.T, routeur *gin.Engine, corps, origine string) *httptest.ResponseRecorder {
	t.Helper()
	requete := httptest.NewRequest(http.MethodPost, "/public/inscriptions", strings.NewReader(corps))
	requete.Header.Set("Content-Type", "application/json")
	if origine != "" {
		requete.Header.Set("Origin", origine)
	}
	reponse := httptest.NewRecorder()
	routeur.ServeHTTP(reponse, requete)
	return reponse
}

func TestNormaliserEmailInscription(t *testing.T) {
	cas := map[string]string{
		"  Marie.Dupont@Exemple.FR ":             "marie.dupont@exemple.fr",
		"a@b.co":                                 "a@b.co",
		"":                                       "",
		"pas-une-adresse":                        "",
		"sans-domaine@":                          "",
		"sans-point@localhost":                   "",
		"point-final@exemple.":                   "",
		"Marie <marie@exemple.fr>":               "",
		"deux@@exemple.fr":                       "",
		strings.Repeat("a", 250) + "@exemple.fr": "",
	}
	for entree, attendu := range cas {
		require.Equal(t, attendu, normaliserEmailInscription(entree), "entrée %q", entree)
	}
}

func TestNormaliserSourceInscription(t *testing.T) {
	require.Equal(t, "landing-hero", normaliserSourceInscription(" Landing-Hero "))
	require.Equal(t, "inconnue", normaliserSourceInscription(""))
	require.Equal(t, "inconnue", normaliserSourceInscription("<script>"))
	require.Equal(t, "inconnue", normaliserSourceInscription(strings.Repeat("a", 33)))
}

// Les refus ne touchent pas à la base : le client du paquet est mis à nil,
// et la réponse attendue n'est jamais le 503 « base indisponible ».
func TestInscriptionRefusSansToucherALaBase(t *testing.T) {
	precedent := client
	client = nil
	t.Cleanup(func() { client = precedent })
	routeur := routeurInscriptions()

	sansConsentement := posterInscription(t, routeur, `{"email":"a@b.fr","consentement":false}`, "https://www.arbore.app")
	require.Equal(t, http.StatusBadRequest, sansConsentement.Code)
	require.Contains(t, sansConsentement.Body.String(), "CONSENT_REQUIRED")

	mauvaiseAdresse := posterInscription(t, routeur, `{"email":"nimporte quoi","consentement":true}`, "https://www.arbore.app")
	require.Equal(t, http.StatusBadRequest, mauvaiseAdresse.Code)
	require.Contains(t, mauvaiseAdresse.Body.String(), "INVALID_EMAIL")

	corpsCasse := posterInscription(t, routeur, `{"email":`, "https://www.arbore.app")
	require.Equal(t, http.StatusBadRequest, corpsCasse.Code)

	// Le pot de miel rend la même réponse qu'un succès, sans rien écrire.
	robot := posterInscription(t, routeur, `{"email":"a@b.fr","consentement":true,"siteWeb":"http://spam"}`, "https://www.arbore.app")
	require.Equal(t, http.StatusCreated, robot.Code)
}

func TestInscriptionBaseIndisponible(t *testing.T) {
	precedent := client
	client = nil
	t.Cleanup(func() { client = precedent })

	reponse := posterInscription(t, routeurInscriptions(), `{"email":"a@b.fr","consentement":true}`, "")
	require.Equal(t, http.StatusServiceUnavailable, reponse.Code)
}

func TestInscriptionEnregistreUneSeuleFoisLAdresseNormalisee(t *testing.T) {
	mt := mtest.New(t, mtest.NewOptions().ClientType(mtest.Mock))
	mt.Run("upsert sur l'adresse normalisée", func(mt *mtest.T) {
		brancherClientSimule(t, mt.Client)
		mt.AddMockResponses(mtest.CreateSuccessResponse(bson.E{Key: "n", Value: 1}, bson.E{Key: "nModified", Value: 0}))

		reponse := posterInscription(t, routeurInscriptions(),
			`{"email":"  Marie@Exemple.FR","consentement":true,"source":"landing-fin"}`,
			"https://www.arbore.app")
		require.Equal(t, http.StatusCreated, reponse.Code)
		require.Equal(t, "https://www.arbore.app", reponse.Header().Get("Access-Control-Allow-Origin"))

		commande := mt.GetStartedEvent()
		require.NotNil(t, commande)
		require.Equal(t, "update", commande.CommandName)
		require.Equal(t, collectionInscriptionsSite, commande.Command.Lookup("update").StringValue())

		maj := commande.Command.Lookup("updates").Array().Index(0).Value().Document()
		require.Equal(t, "marie@exemple.fr", maj.Lookup("q", "email").StringValue())
		require.True(t, maj.Lookup("upsert").Boolean())
		inseree := maj.Lookup("u", "$setOnInsert").Document()
		require.Equal(t, "landing-fin", inseree.Lookup("source").StringValue())
		require.Equal(t, versionConsentementInscription, inseree.Lookup("versionConsentement").StringValue())
		// Rien d'autre n'est gardé que ces quatre champs.
		elements, err := inseree.Elements()
		require.NoError(t, err)
		require.Len(t, elements, 4)
	})
}

func TestCorsInscriptions(t *testing.T) {
	routeur := routeurInscriptions()

	preflight := httptest.NewRecorder()
	requete := httptest.NewRequest(http.MethodOptions, "/public/inscriptions", nil)
	requete.Header.Set("Origin", "https://arbore.app")
	requete.Header.Set("Access-Control-Request-Method", "POST")
	routeur.ServeHTTP(preflight, requete)
	require.Equal(t, http.StatusNoContent, preflight.Code)
	require.Equal(t, "https://arbore.app", preflight.Header().Get("Access-Control-Allow-Origin"))
	require.Equal(t, "Content-Type", preflight.Header().Get("Access-Control-Allow-Headers"))
	// Pas d'identifiants : le site n'en envoie aucun, et la route n'en a pas besoin.
	require.Empty(t, preflight.Header().Get("Access-Control-Allow-Credentials"))

	etrangere := posterInscription(t, routeur, `{"email":"a@b.fr","consentement":true}`, "https://exemple.com")
	require.Equal(t, http.StatusForbidden, etrangere.Code)
	require.Empty(t, etrangere.Header().Get("Access-Control-Allow-Origin"))
}

// Le CORS global, quand il est activé, ne doit pas intercepter les routes
// `/public/` : il rejetterait le site vitrine.
func TestConfigureCORSLaissePasserLesRoutesPubliques(t *testing.T) {
	gin.SetMode(gin.TestMode)
	t.Setenv("CORS_ALLOWED_ORIGINS", "https://web.arbore.app")

	routeur := gin.New()
	configureCORS(routeur)
	routeur.OPTIONS("/public/inscriptions", corsInscriptions(originesInscriptionParDefaut))

	reponse := httptest.NewRecorder()
	requete := httptest.NewRequest(http.MethodOptions, "/public/inscriptions", nil)
	requete.Header.Set("Origin", "https://www.arbore.app")
	requete.Header.Set("Access-Control-Request-Method", "POST")
	routeur.ServeHTTP(reponse, requete)

	require.Equal(t, http.StatusNoContent, reponse.Code)
	require.Equal(t, "https://www.arbore.app", reponse.Header().Get("Access-Control-Allow-Origin"))
}

func TestOriginesInscriptionSurchargeables(t *testing.T) {
	t.Setenv("INSCRIPTIONS_ALLOWED_ORIGINS", "")
	require.Equal(t, originesInscriptionParDefaut, originesInscription())

	t.Setenv("INSCRIPTIONS_ALLOWED_ORIGINS", "http://localhost:8080, https://www.arbore.app")
	require.Equal(t, []string{"http://localhost:8080", "https://www.arbore.app"}, originesInscription())
}
