package main

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

// La classification décide de la réaction : un refus de droits demande une
// action humaine sur le compte du fournisseur, une panne demande un réessai.
// Les confondre a rendu invisible quatre jours d'indisponibilité en novembre
// 2026 (cf. ErrLLMSansDroits).
func TestErreurHTTPFournisseur_Classification(t *testing.T) {
	cas := []struct {
		statut     int
		sansDroits bool
		pourquoi   string
	}{
		{http.StatusUnauthorized, true, "clé absente ou révoquée"},
		{http.StatusPaymentRequired, true, "plus de budget API sur le compte"},
		{http.StatusForbidden, true, "modèle absent du catalogue de l'organisation"},
		{http.StatusTooManyRequests, false, "débit dépassé : réessayable"},
		{http.StatusInternalServerError, false, "panne du fournisseur : réessayable"},
		{http.StatusBadRequest, false, "requête fautive : notre bug, pas un droit"},
	}
	for _, c := range cas {
		err := erreurHTTPFournisseur("fake", c.statut, []byte(`{"message":"peu importe"}`))
		if got := errors.Is(err, ErrLLMSansDroits); got != c.sansDroits {
			t.Errorf("HTTP %d (%s) : sansDroits=%v, attendu %v",
				c.statut, c.pourquoi, got, c.sansDroits)
		}
	}
}

// Le corps de la réponse doit survivre dans l'erreur : c'est lui que Sentry
// recevra, et c'est le seul endroit où la cause est écrite en clair.
func TestErreurHTTPFournisseur_ConserveLaCause(t *testing.T) {
	corps := `{"type":"billing_no_api_budget_configured","code":"2314"}`
	err := erreurHTTPFournisseur("mistral", http.StatusPaymentRequired, []byte(corps))
	if !strings.Contains(err.Error(), "billing_no_api_budget_configured") {
		t.Errorf("la cause réelle a disparu de l'erreur: %v", err)
	}
	if !strings.Contains(err.Error(), "mistral") {
		t.Errorf("le fournisseur n'est pas nommé: %v", err)
	}
}

// Bout en bout, à travers le vrai client HTTP du fournisseur : la réponse que
// Mistral a réellement renvoyée à partir du 2026-11-25, telle quelle.
func TestMistralGenerate_Le402DeFacturationEstUnRefusDeDroits(t *testing.T) {
	const reponseReelle = `{"object":"error","message":"You need a subscription to access this API.",` +
		`"type":"billing_no_api_budget_configured","param":null,"code":"2314","raw_status_code":402}`

	appels := 0
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		appels++
		w.WriteHeader(http.StatusPaymentRequired)
		_, _ = w.Write([]byte(reponseReelle))
	}))
	defer srv.Close()
	t.Setenv("MISTRAL_BASE_URL", srv.URL)

	p := &MistralProvider{apiKey: "k", model: "ministral-8b-2512", client: srv.Client()}
	_, err := p.Generate(context.Background(), LLMRequest{UserText: "x"})
	if err == nil {
		t.Fatal("erreur attendue sur un 402")
	}
	if !errors.Is(err, ErrLLMSansDroits) {
		t.Errorf("un 402 de facturation doit être un refus de droits, obtenu %v", err)
	}
	// Un refus de droits ne se réessaie pas : quatre tentatives ne feraient
	// qu'allonger l'attente de l'utilisateur sans aucune chance de succès.
	if appels != 1 {
		t.Errorf("1 seul appel attendu, obtenu %d", appels)
	}
}

// Pas d'équivalent bout en bout pour Gemini : son implémentation ne permet pas
// de viser un serveur local, contrairement à MISTRAL_BASE_URL. Lui en ajouter
// un reviendrait à créer une variable d'environnement capable de détourner le
// trafic en production — un risque hors de proportion avec ce test. Le 403 est
// couvert par TestErreurHTTPFournisseur_Classification, et les deux
// fournisseurs appellent désormais le même constructeur d'erreur.
