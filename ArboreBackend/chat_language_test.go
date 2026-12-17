package main

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"
)

func TestResolveChatLanguage(t *testing.T) {
	cas := []struct{ nom, corps, entete, attendu string }{
		{"champ du corps", "es", "", "es"},
		{"le corps prime sur l'en-tête", "de", "en-US,en;q=0.9", "de"},
		{"champ en majuscules", "EN", "", "en"},
		{"champ avec région", "es-ES", "", "es"},
		{"en-tête avec q", "", "es-ES,es;q=0.9", "es"},
		{"région de-AT", "", "de-AT", "de"},
		{"q décroissant", "", "ja;q=0.9,en;q=0.5,es;q=0.8", "es"},
		{"première langue gérée", "", "ja-JP,it;q=0.9,de;q=0.8", "de"},
		{"q=0 exclu", "", "en;q=0,es;q=0.1", "es"},
		{"absent", "", "", "fr"},
		{"non prise en charge", "", "ja-JP,ja;q=0.9", "fr"},
		{"champ non pris en charge, en-tête valide", "xx", "en", "en"},
		{"champ et en-tête non pris en charge", "ja", "it", "fr"},
		{"joker", "", "*", "fr"},
	}
	for _, c := range cas {
		if got := resolveChatLanguage(c.corps, c.entete); got != c.attendu {
			t.Errorf("%s : resolveChatLanguage(%q, %q) = %q, attendu %q", c.nom, c.corps, c.entete, got, c.attendu)
		}
	}
}

func TestChatSystemPrompt_ParLangue(t *testing.T) {
	noms := map[string]string{"fr": "français", "en": "English", "es": "español", "de": "Deutsch"}
	for lang, nom := range noms {
		p := chatSystemPrompt(lang)
		if !strings.Contains(p, "TOUJOURS en "+nom) {
			t.Errorf("%s : consigne de langue absente", lang)
		}
		if !strings.Contains(p, chatTexts[lang].refusal) {
			t.Errorf("%s : phrase de refus localisée absente", lang)
		}
		for autre, tx := range chatTexts {
			if autre != lang && strings.Contains(p, tx.refusal) {
				t.Errorf("%s : contient le refus de %s", lang, autre)
			}
		}
		if !strings.Contains(p, "TEXTE BRUT") || !strings.Contains(p, "JAMAIS de syntaxe Markdown") {
			t.Errorf("%s : règles de format perdues", lang)
		}
		if chatBlockedReply(lang) == "" {
			t.Errorf("%s : réponse bloquée vide", lang)
		}
	}
	if chatSystemPrompt("zz") != chatSystemPrompt("fr") {
		t.Error("une langue inconnue doit donner le prompt français")
	}
}

func chatPromptCapture(t *testing.T, body, acceptLanguage string) string {
	t.Helper()
	var captured LLMRequest
	setFakeProvider(t, func(_ context.Context, req LLMRequest) (LLMResult, error) {
		captured = req
		return LLMResult{Text: "ok"}, nil
	})
	gin.SetMode(gin.TestMode)
	r := gin.New()
	r.POST("/chat", handleChat)
	req := httptest.NewRequest(http.MethodPost, "/chat", strings.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	if acceptLanguage != "" {
		req.Header.Set("Accept-Language", acceptLanguage)
	}
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("attendu 200, obtenu %d : %s", w.Code, w.Body.String())
	}
	return captured.SystemPrompt
}

func TestHandleChat_LangueDuCorpsPuisEntetePuisFrancais(t *testing.T) {
	if p := chatPromptCapture(t, `{"newMessage":"hi","language":"de"}`, "en-US"); !strings.Contains(p, "TOUJOURS en Deutsch") {
		t.Error("le champ language doit l'emporter sur l'en-tête")
	}
	if p := chatPromptCapture(t, `{"newMessage":"hi"}`, "es-ES,es;q=0.9"); !strings.Contains(p, "TOUJOURS en español") {
		t.Error("sans champ (build 1.1.0), Accept-Language doit servir")
	}
	if p := chatPromptCapture(t, `{"newMessage":"hi"}`, ""); !strings.Contains(p, "TOUJOURS en français") {
		t.Error("sans champ ni en-tête, repli français")
	}
}

func TestChatErrorText_QuatreLanguesTousRenseignes(t *testing.T) {
	for lang := range chatTexts {
		for k := chatErrEmpty; k <= chatErrUnavailable; k++ {
			if chatErrorText(lang, k) == "" {
				t.Errorf("%s : message %d vide", lang, k)
			}
		}
	}
	if chatErrorText("fr", chatErrBusy) != "Le service est momentanément saturé. Réessaie dans quelques secondes." {
		t.Error("le français doit rester identique")
	}
	if chatErrorText("zz", chatErrBusy) != chatErrorText("fr", chatErrBusy) {
		t.Error("repli français attendu")
	}
}

func TestHandleChat_ErreursDansLaLangueResolue(t *testing.T) {
	setFakeProvider(t, func(context.Context, LLMRequest) (LLMResult, error) {
		return LLMResult{}, ErrLLMSurcharge
	})
	w := doPOSTJSON(handleChat, "/chat", `{"newMessage":"hola","language":"es"}`)
	if w.Code != http.StatusTooManyRequests || !strings.Contains(w.Body.String(), "saturado") || !strings.Contains(w.Body.String(), "AI_BUSY") {
		t.Errorf("429 en espagnol attendu, obtenu %d %s", w.Code, w.Body.String())
	}
	w = doPOSTJSON(handleChat, "/chat", `{"newMessage":"  ","language":"de"}`)
	if w.Code != http.StatusBadRequest || !strings.Contains(w.Body.String(), "Leere Nachricht") {
		t.Errorf("400 en allemand attendu, obtenu %d %s", w.Code, w.Body.String())
	}
	setFakeProvider(t, func(context.Context, LLMRequest) (LLMResult, error) {
		return LLMResult{}, errors.New("panne")
	})
	w = doPOSTJSON(handleChat, "/chat", `{"newMessage":"hi","language":"en"}`)
	if w.Code != http.StatusBadGateway || !strings.Contains(w.Body.String(), "temporarily unavailable") {
		t.Errorf("502 en anglais attendu, obtenu %d %s", w.Code, w.Body.String())
	}
}
