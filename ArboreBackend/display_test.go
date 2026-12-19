package main

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/gin-gonic/gin"
	"go.mongodb.org/mongo-driver/bson"
)

func plantePourDisplay() Plant {
	return Plant{
		Name: "Ficus",
		Display: map[string]map[string]string{
			"waterFrequency": {"fr": "Presque tous les jours", "en": "Almost daily", "de": "Fast täglich"},
			"sunLightType":   {"fr": "Vive mais indirecte"},
			"plantType":      {"fr": "", "en": "Tree"},
		},
	}
}

func jsonDe(t *testing.T, v any) map[string]any {
	t.Helper()
	brut, err := json.Marshal(v)
	if err != nil {
		t.Fatal(err)
	}
	var m map[string]any
	if err := json.Unmarshal(brut, &m); err != nil {
		t.Fatal(err)
	}
	return m
}

func TestDisplay_DecodageBSON(t *testing.T) {
	brut, err := bson.Marshal(bson.M{"name": "X", "display": bson.M{"waterFrequency": bson.M{"fr": "Souvent"}}})
	if err != nil {
		t.Fatal(err)
	}
	var p Plant
	if err := bson.Unmarshal(brut, &p); err != nil {
		t.Fatal(err)
	}
	if p.Display["waterFrequency"]["fr"] != "Souvent" {
		t.Fatalf("display non lu : %v", p.Display)
	}
}

func TestDisplay_SansLangAucuneCle(t *testing.T) {
	rep := composerCatalogue([]Plant{plantePourDisplay()}, nil, false, "")
	m := jsonDe(t, rep[0])
	if _, ok := m["display"]; ok {
		t.Fatalf("display émis sans lang : %v", m["display"])
	}
	// Un Plant seul ne sert jamais la forme brute à 4 langues.
	if _, ok := jsonDe(t, plantePourDisplay())["display"]; ok {
		t.Fatal("la forme brute de display fuit")
	}
}

func TestDisplay_AvecLangUneSeuleLangue(t *testing.T) {
	for _, dispo := range []bool{true, false} {
		rep := composerCatalogue([]Plant{plantePourDisplay()}, nil, dispo, "en")
		d, ok := jsonDe(t, rep[0])["display"].(map[string]any)
		if !ok {
			t.Fatal("display absent avec lang=en")
		}
		if d["waterFrequency"] != "Almost daily" || d["plantType"] != "Tree" {
			t.Fatalf("mauvais contenu : %v", d)
		}
		if len(d) != 2 {
			t.Fatalf("clé en trop (fuite d'une autre langue ?) : %v", d)
		}
	}
}

func TestDisplay_PasDeRepliSurUneAutreLangue(t *testing.T) {
	// sunLightType n'a que le français : en allemand la clé est absente.
	d := courtsPour(plantePourDisplay(), "de")
	if _, ok := d["sunLightType"]; ok {
		t.Fatal("le court français a fuité en allemand")
	}
	if d["waterFrequency"] != "Fast täglich" {
		t.Fatalf("attendu l'allemand, reçu %v", d)
	}
	// Texte vide : non émis.
	if _, ok := courtsPour(plantePourDisplay(), "fr")["plantType"]; ok {
		t.Fatal("un court vide ne doit pas être émis")
	}
	// Aucune clé dans la langue : pas de bloc du tout.
	if got := courtsPour(plantePourDisplay(), "es"); got != nil {
		t.Fatalf("attendu nil, reçu %v", got)
	}
	m := jsonDe(t, composerCatalogue([]Plant{plantePourDisplay()}, nil, false, "es")[0])
	if _, ok := m["display"]; ok {
		t.Fatal("display vide doit être omis")
	}
}

func TestDisplay_PlanteSansBloc(t *testing.T) {
	rep := composerCatalogue([]Plant{{Name: "Nue"}}, nil, true, "fr")
	if _, ok := jsonDe(t, rep[0])["display"]; ok {
		t.Fatal("display émis pour une fiche sans bloc")
	}
}

func TestDisplay_LangueAffichage(t *testing.T) {
	gin.SetMode(gin.TestMode)
	cas := []struct {
		url    string
		lang   string
		ok     bool
		statut int
	}{
		{"/plants", "", true, 200},
		{"/plants?lang=fr", "fr", true, 200},
		{"/plants?lang=de", "de", true, 200},
		{"/plants?lang=it", "", false, 400},
		{"/plants?lang=FR", "", false, 400},
		{"/plants?lang=", "", false, 400},
	}
	for _, tc := range cas {
		w := httptest.NewRecorder()
		c, _ := gin.CreateTestContext(w)
		c.Request = httptest.NewRequest(http.MethodGet, tc.url, nil)
		lang, ok := langueAffichage(c)
		if lang != tc.lang || ok != tc.ok {
			t.Errorf("%s : (%q, %v), attendu (%q, %v)", tc.url, lang, ok, tc.lang, tc.ok)
		}
		if !ok {
			if w.Code != tc.statut {
				t.Errorf("%s : statut %d", tc.url, w.Code)
			}
			if jsonDe(t, json.RawMessage(w.Body.Bytes()))["code"] != "INVALID_LANG" {
				t.Errorf("%s : code attendu INVALID_LANG, corps %s", tc.url, w.Body.String())
			}
		}
	}
}
