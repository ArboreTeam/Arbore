package main

import (
	"bytes"
	"context"
	"errors"
	"log"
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
		if !strings.Contains(p, "la langue de l'application") || !strings.Contains(p, "tu réponds en "+nom+" (code de langue : "+lang+")") {
			t.Errorf("%s : langue de repli absente", lang)
		}
		for autre, tx := range chatTexts {
			if !strings.Contains(p, tx.refusal) {
				t.Errorf("%s : refus %s absent", lang, autre)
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

func TestChatSystemPrompt_RegistreFamilierSeulement(t *testing.T) {
	p := chatSystemPrompt("en")
	for _, attendu := range []string{"tu tutoies", "tú, jamais usted", "du, jamais Sie", "jamais « vous »"} {
		if !strings.Contains(p, attendu) {
			t.Errorf("registre manquant : %q", attendu)
		}
	}
	// Aucune consigne ne doit demander le registre soutenu.
	for _, interdit := range []string{"vouvoie l'utilisateur", "utilise usted", "utilise Sie", "Siezen", "votre assistant", "Posez-moi"} {
		if strings.Contains(p, interdit) {
			t.Errorf("consigne formelle présente : %q", interdit)
		}
	}
}

func TestChatSystemPrompt_PresentationConditionnelle(t *testing.T) {
	p := chatSystemPrompt("fr")
	if !strings.Contains(p, "Uniquement si l'utilisateur te demande qui tu es") {
		t.Error("la présentation doit être conditionnée à la question")
	}
	if !strings.Contains(p, "Ne commence jamais une réponse par une présentation") {
		t.Error("l'interdiction d'ouvrir par une présentation est absente")
	}
}

func TestChatReminder(t *testing.T) {
	for lang, en := range map[string]string{"fr": "French", "en": "English", "es": "Spanish", "de": "German"} {
		r := chatReminder(lang)
		if !strings.Contains(r, "answer in "+en) {
			t.Errorf("%s : langue de repli absente du rappel : %s", lang, r)
		}
		for _, m := range []string{"tu in French", "tú in Spanish", "du in German", "Never vous, usted or Sie", "unless asked who you are"} {
			if !strings.Contains(r, m) {
				t.Errorf("%s : %q absent du rappel", lang, m)
			}
		}
		if strings.ContainsAny(r, "—–") {
			t.Errorf("%s : tiret long dans le rappel", lang)
		}
	}
}

func TestBuildMistralPayload_RappelDernierElement(t *testing.T) {
	rappel := chatReminder("es")
	p := buildMistralPayload("m", LLMRequest{
		SystemPrompt: "sys",
		History:      []LLMMessage{{FromUser: true, Text: "avant"}},
		UserText:     "pothos",
		Reminder:     rappel,
	})
	msgs := p["messages"].([]map[string]interface{})
	last := msgs[len(msgs)-1]
	if last["role"] != "user" {
		t.Fatalf("le dernier tour doit être user, obtenu %v", last["role"])
	}
	txt := last["content"].(string)
	if !strings.HasPrefix(txt, "pothos") || !strings.HasSuffix(txt, "["+rappel+"]") {
		t.Errorf("le rappel doit suivre le message et clore le tour : %q", txt)
	}
	if strings.Contains(msgs[1]["content"].(string), "Reminder") {
		t.Error("le rappel ne doit pas toucher l'historique")
	}
	// Avec image : le rappel est dans la partie texte, l'image reste en dernier.
	p = buildMistralPayload("m", LLMRequest{UserText: "photo", ImageJPEGBase64: "AAAA", Reminder: rappel})
	msgs = p["messages"].([]map[string]interface{})
	parts := msgs[len(msgs)-1]["content"].([]map[string]interface{})
	if !strings.HasSuffix(parts[0]["text"].(string), "["+rappel+"]") {
		t.Error("rappel absent de la partie texte")
	}
	// Sans rappel : comportement inchangé.
	p = buildMistralPayload("m", LLMRequest{UserText: "x"})
	msgs = p["messages"].([]map[string]interface{})
	if msgs[len(msgs)-1]["content"] != "x" {
		t.Error("sans rappel, le texte doit rester intact")
	}
}

func TestHandleChat_RappelEnvoyeEtJournalSansContenu(t *testing.T) {
	var captured LLMRequest
	setFakeProvider(t, func(_ context.Context, req LLMRequest) (LLMResult, error) {
		captured = req
		return LLMResult{Text: "ok"}, nil
	})
	var buf bytes.Buffer
	prev := log.Writer()
	log.SetOutput(&buf)
	defer log.SetOutput(prev)

	doPOSTJSON(handleChat, "/chat", `{"newMessage":"SECRET-CONTENU-42","language":"es"}`)
	if captured.Reminder != chatReminder("es") {
		t.Errorf("rappel attendu pour es, obtenu %q", captured.Reminder)
	}
	if captured.UserText != "SECRET-CONTENU-42" {
		t.Error("le message ne doit pas être modifié")
	}
	logs := buf.String()
	if !strings.Contains(logs, "langue de repli=es source=body") {
		t.Errorf("langue et source attendues dans le journal : %s", logs)
	}
	if strings.Contains(logs, "SECRET-CONTENU-42") {
		t.Error("le contenu du message ne doit jamais être journalisé")
	}
}

func TestResolveChatLanguageSource(t *testing.T) {
	for _, c := range []struct{ corps, entete, lang, src string }{
		{"de", "en", "de", "body"},
		{"", "es-ES,es;q=0.9", "es", "accept-language"},
		{"", "", "fr", "default"},
		{"", "ja", "fr", "default"},
	} {
		l, s := resolveChatLanguageSource(c.corps, c.entete)
		if l != c.lang || s != c.src {
			t.Errorf("(%q,%q) = %s/%s, attendu %s/%s", c.corps, c.entete, l, s, c.lang, c.src)
		}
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
	if p := chatPromptCapture(t, `{"newMessage":"hi","language":"de"}`, "en-US"); !strings.Contains(p, "tu réponds en Deutsch") {
		t.Error("le champ language doit l'emporter sur l'en-tête")
	}
	if p := chatPromptCapture(t, `{"newMessage":"hi"}`, "es-ES,es;q=0.9"); !strings.Contains(p, "tu réponds en español") {
		t.Error("sans champ (build 1.1.0), Accept-Language doit servir")
	}
	if p := chatPromptCapture(t, `{"newMessage":"hi"}`, ""); !strings.Contains(p, "tu réponds en français") {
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

func TestEpurerEnseignes(t *testing.T) {
	got := epurerEnseignes("Mix de cactus Botanic® en pot, BOTANIC™ aussi. Botanique reste.")
	for _, interdit := range []string{"®", "™", "otanic®", "BOTANIC"} {
		if strings.Contains(got, interdit) {
			t.Errorf("%q encore présent : %s", interdit, got)
		}
	}
	if !strings.Contains(got, "Botanique reste") {
		t.Errorf("un mot voisin ne doit pas être touché : %s", got)
	}
	if epurerEnseignes("Arroser une fois par semaine.") != "Arroser une fois par semaine." {
		t.Error("un texte sans enseigne doit rester intact")
	}
}

func TestFichesDansLeBlocDelimiteEtPasDansLeTourUtilisateur(t *testing.T) {
	p := fichePourTest("Cactus", nil)
	d := p.Translations["fr"]
	d.Water.Frequency = "Mix de cactus Botanic® tous les mois"
	p.Translations["fr"] = d
	bloc := formaterFiches([]Plant{p}, "fr", false)
	if !strings.HasPrefix(strings.TrimSpace(bloc), marqueurFichesDebut) || !strings.HasSuffix(strings.TrimSpace(bloc), marqueurFichesFin) {
		t.Fatalf("marqueurs d'ouverture et de fermeture attendus : %q", bloc)
	}
	if !strings.Contains(bloc, "à ne jamais attribuer à l'utilisateur") {
		t.Error("l'en-tête de données de référence est absent")
	}
	if strings.Contains(bloc, "®") || strings.Contains(strings.ToLower(bloc), "botanic") {
		t.Errorf("enseigne non retirée : %s", bloc)
	}

	var captured LLMRequest
	setFakeProvider(t, func(_ context.Context, req LLMRequest) (LLMResult, error) {
		captured = req
		return LLMResult{Text: "ok"}, nil
	})
	doPOSTJSON(handleChat, "/chat", `{"newMessage":"question","language":"es"}`)
	if strings.Contains(captured.UserText, "FICHES_CATALOGUE") || strings.Contains(captured.UserText, "®") {
		t.Error("les fiches ne doivent jamais être dans le tour utilisateur")
	}
	if !strings.HasPrefix(captured.Reminder, "Reminder:") {
		t.Error("le rappel doit rester le dernier élément")
	}
	p2 := buildMistralPayload("m", LLMRequest{SystemPrompt: "sys" + bloc, UserText: "q", Reminder: "R"})
	msgs := p2["messages"].([]map[string]interface{})
	if !strings.Contains(msgs[0]["content"].(string), marqueurFichesDebut) || strings.Contains(msgs[len(msgs)-1]["content"].(string), marqueurFichesDebut) {
		t.Error("les fiches vont dans le message système, pas dans le dernier tour")
	}
	if !strings.HasSuffix(msgs[len(msgs)-1]["content"].(string), "[R]") {
		t.Error("le rappel doit clore le dernier tour")
	}
	// Sans fiche : rien n'est injecté.
	if formaterFiches(nil, "fr", false) != "" {
		t.Error("sans fiche, le bloc doit rester vide")
	}
}

func TestChatSystemPrompt_RegleFichesEtEnseignes(t *testing.T) {
	p := chatSystemPrompt("es")
	for _, m := range []string{marqueurFichesDebut, marqueurFichesFin, "ne l'a jamais écrit ni mentionné", "Ne cite jamais de nom d'enseigne"} {
		if !strings.Contains(p, m) {
			t.Errorf("règle absente : %q", m)
		}
	}
}

func TestChatLogLabelsNeRendQueDesConstantes(t *testing.T) {
	cas := []struct{ lang, source, wantLang, wantSource string }{
		{"es", chatSourceBody, "es", chatSourceBody},
		{"de", chatSourceHeader, "de", chatSourceHeader},
		{"en", chatSourceDefault, "en", chatSourceDefault},
		{"fr\nFAUSSE LIGNE", "x\ny", chatDefaultLanguage, chatSourceDefault},
	}
	for _, c := range cas {
		l, s := chatLogLabels(c.lang, c.source)
		if l != c.wantLang || s != c.wantSource {
			t.Errorf("chatLogLabels(%q, %q) = %q, %q ; attendu %q, %q", c.lang, c.source, l, s, c.wantLang, c.wantSource)
		}
	}
}
