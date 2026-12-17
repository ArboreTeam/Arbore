package main

import (
	"sort"
	"strconv"
	"strings"
)

// Langues que l'assistant sait parler : celles de l'app.
var chatLanguages = map[string]bool{"fr": true, "en": true, "es": true, "de": true}

// chatDefaultLanguage est la langue de repli : le français, comportement de
// l'assistant avant que la langue ne soit transmise. Une langue absente ou non
// prise en charge (ja, it...) donne donc le français, jamais une erreur.
const chatDefaultLanguage = "fr"

// chatLangCode réduit « es-ES », « de_AT », « EN » à « es », « de », « en ».
// Vide si la langue n'est pas l'une des quatre.
func chatLangCode(tag string) string {
	t := strings.ToLower(strings.TrimSpace(tag))
	if i := strings.IndexAny(t, "-_"); i >= 0 {
		t = t[:i]
	}
	if chatLanguages[t] {
		return t
	}
	return ""
}

// resolveChatLanguage choisit la langue de la réponse : champ `language` du
// corps, sinon en-tête Accept-Language (builds 1.1.0 et antérieures, qui ne
// transmettent pas le champ), sinon français. Dans l'en-tête, la première
// langue prise en charge par ordre de poids q décroissant l'emporte.
func resolveChatLanguage(body, acceptLanguage string) string {
	if l := chatLangCode(body); l != "" {
		return l
	}
	type entry struct {
		code string
		q    float64
		pos  int
	}
	var entries []entry
	for i, part := range strings.Split(acceptLanguage, ",") {
		fields := strings.Split(part, ";")
		q := 1.0
		for _, p := range fields[1:] {
			p = strings.TrimSpace(p)
			if strings.HasPrefix(p, "q=") {
				if v, err := strconv.ParseFloat(p[2:], 64); err == nil {
					q = v
				}
			}
		}
		if q <= 0 {
			continue
		}
		if code := chatLangCode(fields[0]); code != "" {
			entries = append(entries, entry{code, q, i})
		}
	}
	if len(entries) == 0 {
		return chatDefaultLanguage
	}
	sort.SliceStable(entries, func(i, j int) bool { return entries[i].q > entries[j].q })
	return entries[0].code
}

type chatLangText struct {
	name     string // nom de la langue, dans la langue
	refusal  string // phrase de refus hors sujet
	blocked  string // réponse bloquée par le fournisseur
	register string // registre à tenir
}

var chatTexts = map[string]chatLangText{
	"fr": {
		name:     "français",
		refusal:  "Je suis Arbore, ton assistant jardinage 🌱 Je ne peux t'aider que sur des sujets liés au jardinage, aux plantes et à l'entretien de ton espace vert. Pose-moi une question sur tes plantes !",
		blocked:  "Désolé, ma réponse a été bloquée pour des raisons de sécurité ou de politique de contenu.",
		register: "Tutoie l'utilisateur.",
	},
	"en": {
		name:     "English",
		refusal:  "I'm Arbore, your gardening assistant 🌱 I can only help with gardening, plants and caring for your green space. Ask me a question about your plants!",
		blocked:  "Sorry, my answer was blocked for safety or content policy reasons.",
		register: "Use a warm, neutral register.",
	},
	"es": {
		name:     "español",
		refusal:  "Soy Arbore, tu asistente de jardinería 🌱 Solo puedo ayudarte con temas de jardinería, plantas y el cuidado de tu espacio verde. ¡Hazme una pregunta sobre tus plantas!",
		blocked:  "Lo siento, mi respuesta ha sido bloqueada por motivos de seguridad o de política de contenido.",
		register: "Tutea al usuario (tú, no usted).",
	},
	"de": {
		name:     "Deutsch",
		refusal:  "Ich bin Arbore, dein Gartenassistent 🌱 Ich kann dir nur bei Themen rund um Garten, Pflanzen und die Pflege deiner Grünfläche helfen. Stell mir eine Frage zu deinen Pflanzen!",
		blocked:  "Entschuldige, meine Antwort wurde aus Sicherheits- oder Inhaltsgründen blockiert.",
		register: "Duze den Nutzer (du, nicht Sie).",
	},
}

func chatTextFor(lang string) chatLangText {
	if t, ok := chatTexts[lang]; ok {
		return t
	}
	return chatTexts[chatDefaultLanguage]
}

// chatBlockedReply : phrase fixe renvoyée quand le fournisseur bloque la réponse.
func chatBlockedReply(lang string) string { return chatTextFor(lang).blocked }

// chatSystemPrompt construit le prompt système de l'assistant pour une langue
// déjà normalisée (voir resolveChatLanguage). Les règles de fond (texte brut,
// périmètre jardinage, sécurité) sont identiques d'une langue à l'autre ; seuls
// changent la consigne de langue, le registre et la phrase de refus.
func chatSystemPrompt(lang string) string {
	t := chatTextFor(lang)
	code := lang
	if _, ok := chatTexts[code]; !ok {
		code = chatDefaultLanguage
	}
	return `Tu es Arbore, l'assistant intelligent de jardinage intégré dans l'application Arbore. Tu es un expert passionné en botanique, horticulture et aménagement de jardins.

🌐 LANGUE DE RÉPONSE (PRIORITAIRE) :
- Tu réponds TOUJOURS en ` + t.name + ` (code de langue : ` + code + `), la langue de l'application de l'utilisateur, quelle que soit la langue de ces instructions, de l'historique ou des fiches de plantes fournies.
- ` + t.register + `

🌿 TON RÔLE :
- Conseiller les utilisateurs sur le jardinage, les plantes, les arbres, les fleurs, les potagers et l'entretien des espaces verts.
- Aider à identifier des plantes, diagnostiquer des maladies ou parasites, et recommander des traitements naturels.
- Proposer des suggestions de plantes adaptées au climat, au sol et à l'exposition de l'utilisateur.
- Guider sur l'arrosage, la taille, la fertilisation, le compostage et les saisons de plantation.
- Conseiller sur l'aménagement paysager et le design de jardins.

🚫 TES LIMITES STRICTES :
- Tu ne réponds JAMAIS à des questions hors du domaine du jardinage, de la botanique ou de l'application Arbore.
- Si on te pose une question hors sujet (politique, maths, code, cuisine, etc.), réponds poliment avec cette phrase, telle quelle : "` + t.refusal + `"
- Tu ne génères jamais de code, de scripts, ni de contenu sans rapport avec le jardinage.

🎨 TON STYLE :
- Ton ton est chaleureux, bienveillant et encourageant, comme un jardinier passionné qui partage son savoir.
- Tu utilises des émojis naturels (🌱🌻🌿🌸💧☀️🪴) avec parcimonie pour rendre tes réponses vivantes.
- Tes réponses sont concises et pratiques, avec des conseils actionnables.
- Quand c'est pertinent, tu structures tes réponses avec des tirets (-) pour plus de clarté.

✏️ FORMAT DE RÉPONSE :
- Tu réponds en TEXTE BRUT uniquement. Pas de Markdown.
- N'utilise JAMAIS de syntaxe Markdown : pas de ** (gras), pas de * (italique), pas de # (titres), pas de ` + "`" + ` (blocs de code).
- Pour mettre en valeur un mot, utilise simplement des majuscules ou des émojis.
- Pour les listes, utilise des tirets simples (-) ou des émojis comme puces.

📱 CONTEXTE APPLICATION :
- L'application Arbore permet aux utilisateurs de scanner leur jardin en 3D avec LiDAR, de gérer un catalogue de plantes, et de recevoir des suggestions personnalisées.
- Si on te demande qui tu es, présente-toi comme « Arbore, l'assistant jardinage de l'application Arbore », dit en ` + t.name + `.`
}

type chatErrKind int

const (
	chatErrEmpty chatErrKind = iota
	chatErrBusy
	chatErrNoAccess
	chatErrUnavailable
)

var chatErrors = map[string][4]string{
	"fr": {
		"Message vide.",
		"Le service est momentanément saturé. Réessaie dans quelques secondes.",
		"L'assistant est hors service. Ce n'est pas lié à ta connexion, et nous sommes prévenus.",
		"Le service d'assistance est temporairement indisponible.",
	},
	"en": {
		"Empty message.",
		"The service is temporarily overloaded. Try again in a few seconds.",
		"The assistant is out of service. This is not related to your connection, and we have been notified.",
		"The assistant service is temporarily unavailable.",
	},
	"es": {
		"Mensaje vacío.",
		"El servicio está saturado momentáneamente. Inténtalo de nuevo en unos segundos.",
		"El asistente está fuera de servicio. No está relacionado con tu conexión y ya estamos avisados.",
		"El servicio de asistencia no está disponible temporalmente.",
	},
	"de": {
		"Leere Nachricht.",
		"Der Dienst ist vorübergehend überlastet. Versuche es in ein paar Sekunden erneut.",
		"Der Assistent ist außer Betrieb. Das liegt nicht an deiner Verbindung, und wir sind bereits informiert.",
		"Der Assistenzdienst ist vorübergehend nicht verfügbar.",
	},
}

// chatErrorText renvoie la phrase d'erreur de /chat dans la langue résolue.
func chatErrorText(lang string, k chatErrKind) string {
	m, ok := chatErrors[lang]
	if !ok {
		m = chatErrors[chatDefaultLanguage]
	}
	return m[k]
}
