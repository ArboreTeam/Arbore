package main

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestNomDeFichierPublicValide(t *testing.T) {
	for _, nom := range []string{"abc.jpg", "A-b_c.1.png", strings.Repeat("a", 124) + ".jpg"} {
		if !nomDeFichierPublicValide(nom) {
			t.Errorf("%q devrait être accepté", nom)
		}
	}
	for _, nom := range []string{
		"", "../secret.jpg", "a..jpg", "dossier/a.jpg", `a\b.jpg`,
		"a\nfausse ligne.jpg", "a\r.jpg", "a%0A.jpg", "a b.jpg", "é.jpg",
		strings.Repeat("a", 125) + ".jpg",
	} {
		if nomDeFichierPublicValide(nom) {
			t.Errorf("%q devrait être refusé", nom)
		}
	}
}

// Les deux routes publiques refusent un nom hors motif avant tout accès au
// stockage : un saut de ligne encodé dans l'URL rend 400.
func TestRoutesPubliquesRefusentUnNomHorsMotif(t *testing.T) {
	routeur := routeurReel(t, "cle-interne-de-test")
	for _, chemin := range []string{
		"/photos/a%0Afausse-ligne.jpg",
		"/photos/" + strings.Repeat("a", 200) + ".jpg",
		"/models/thumbnails/a%0D.png",
		"/models/thumbnails/a%20b.png",
	} {
		rec := httptest.NewRecorder()
		routeur.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, chemin, nil))
		if rec.Code != http.StatusBadRequest {
			t.Errorf("%s : %d, 400 attendu", chemin, rec.Code)
		}
	}
}
