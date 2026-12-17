package main

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"os"
	"strings"
)

// Abstraction du fournisseur d'IA conversationnelle/vision (issue #319).
//
// Objectif : couplage faible / cohésion forte. Les handlers (/chat, /diagnose)
// manipulent des types NEUTRES (prompt système, historique, message, image) et
// une interface stable `LLMProvider` ; ils ignorent tout du fournisseur concret.
// Ajouter un fournisseur = ajouter une implémentation de `LLMProvider`, sans
// toucher aux handlers. L'abstraction a fait sa preuve dans les deux sens : la
// bascule de Gemini vers Mistral n'a demandé qu'une implémentation de plus, et
// le retrait de Gemini n'a touché aucun handler.
//
// Un seul fournisseur est en service, et ce n'est pas un provisoire : la
// politique de confidentialité nomme Mistral AI et promet l'absence de
// transfert hors UE (cf. initLLMProvider).

// LLMMessage est un tour de conversation, indépendant du fournisseur.
type LLMMessage struct {
	FromUser bool // true = utilisateur, false = assistant/modèle
	Text     string
}

// LLMRequest est une requête de génération indépendante du fournisseur.
type LLMRequest struct {
	SystemPrompt    string       // consignes (séparées du contenu utilisateur)
	History         []LLMMessage // tours précédents
	UserText        string       // message courant de l'utilisateur
	ImageJPEGBase64 string       // image jointe (JPEG base64), "" si aucune
	// Reminder : rappel court placé après le message de l'utilisateur, dernier
	// élément envoyé au modèle. Jamais stocké dans l'historique. "" si aucun.
	Reminder string
}

// LLMResult est la réponse, indépendante du fournisseur.
type LLMResult struct {
	Text    string // texte produit par le modèle
	Blocked bool   // true si le fournisseur a bloqué la réponse (sécurité/politique)
}

// LLMLimits décrit ce que le fournisseur accepte en régime nominal.
//
// Seul le débit en requêtes est retenu : chez Mistral, une requête /diagnose
// complète pèse environ 2 000 tokens (image comprise), donc 60 requêtes par
// minute en consomment ~120 000 pour un plafond de 500 000. On sature les
// requêtes bien avant les tokens, et compter ces derniers reviendrait à
// surveiller une limite qu'on n'atteint jamais — avec l'inconvénient qu'ils ne
// sont pas connaissables avant l'appel.
type LLMLimits struct {
	// RequestsPerSecond est le débit soutenable. Zéro signifie « aucune limite
	// connue » : le fournisseur n'est alors pas étranglé du tout.
	RequestsPerSecond float64
}

// LLMProvider abstrait un modèle de chat/vision derrière une interface stable.
type LLMProvider interface {
	// Name identifie le fournisseur (télémétrie, logs).
	Name() string
	// Limits déclare le débit soutenable, pour que l'étranglement se configure
	// sans rien savoir du fournisseur concret.
	Limits() LLMLimits
	// Generate produit une réponse à partir d'une requête neutre.
	Generate(ctx context.Context, req LLMRequest) (LLMResult, error)
}

// ErrLLMSansDroits signale que le fournisseur REFUSE de servir, et non qu'il
// est tombé : plus de budget API, clé révoquée, modèle absent du catalogue de
// l'organisation. Aucun réessai n'y change rien — il faut une action humaine
// sur le compte du fournisseur.
//
// La distinction a coûté quatre jours. Le 2026-11-25, Mistral a retiré l'accès
// API de son palier gratuit et s'est mis à répondre 402
// `billing_no_api_budget_configured`. Le handler a traduit ça en 502 « service
// temporairement indisponible », le middleware d'observabilité n'a vu qu'un
// « HTTP 502 sur POST /chat » synthétique faute d'erreur déclarée, et il a
// fallu lire les logs du conteneur en SSH pour retrouver un message que l'API
// disait en clair dès le premier appel.
//
// Cf. docs/fr/operations/fournisseurs-llm.md, section « Les trois refus ».
var ErrLLMSansDroits = errors.New("le fournisseur d'IA refuse l'accès (droits ou facturation)")

// erreurHTTPFournisseur construit l'erreur d'un appel fournisseur non-200,
// commune à toutes les implémentations.
//
// Elle conserve le corps de la réponse : c'est lui qui porte la cause réelle,
// et c'est lui que Sentry doit recevoir. Ce corps ne doit en revanche JAMAIS
// atteindre le client — il peut nommer l'URL sortante ou le plan du compte. Les
// handlers répondent donc un message neutre, et déclarent l'erreur à Gin pour
// que seule l'observabilité la voie.
//
// 401, 402 et 403 sont des refus de droits ; tout le reste reste traité comme
// une panne, donc comme réessayable.
func erreurHTTPFournisseur(fournisseur string, statut int, corps []byte) error {
	brute := fmt.Errorf("HTTP %d: %s", statut, string(corps))
	switch statut {
	case http.StatusUnauthorized, http.StatusPaymentRequired, http.StatusForbidden:
		return fmt.Errorf("%w (%s): %w", ErrLLMSansDroits, fournisseur, brute)
	default:
		return brute
	}
}

// activeLLMProvider est le fournisseur en service. Posé par initLLMProvider() au
// démarrage ; les tests l'injectent directement.
var activeLLMProvider LLMProvider

// initLLMProvider sélectionne le fournisseur selon AI_PROVIDER (défaut : mistral)
// et le pose dans activeLLMProvider. Appelé une fois au démarrage.
//
// Mistral est désormais le SEUL fournisseur. Le défaut du code et celui du
// déploiement valent tous deux `mistral` ; ils divergeaient autrefois — `gemini`
// ici, `mistral` dans docker-compose.yml — et cet écart était un piège, une
// variable perdue suffisant à envoyer les photos des utilisateurs hors UE sans
// qu'aucune erreur ne le signale.
//
// Le retrait de Gemini rend ce piège inatteignable : il n'existe plus de valeur,
// absente ou fautive, qui déplace le destinataire de données personnelles. Un
// repli silencieux ne pouvait jamais être la bonne réponse ; ne plus avoir de
// second destinataire est mieux que de bien choisir entre deux.
func initLLMProvider() error {
	switch strings.ToLower(strings.TrimSpace(os.Getenv("AI_PROVIDER"))) {
	case "gemini":
		// Gemini a été RETIRÉ le 2026-11-29, et ce n'est pas une régression à
		// réparer : c'est la seule façon de rendre structurelle une promesse qui
		// n'était jusque-là que disciplinaire.
		//
		// La politique de confidentialité publiée (version 2.5) dit aux
		// utilisateurs, en quatre langues, que l'assistant et le diagnostic
		// « ne passent plus par Google (Gemini) mais par Mistral AI, hébergé
		// dans l'Union européenne », et qu'ils « ne font l'objet d'aucun
		// transfert hors UE ». Tant qu'une valeur d'environnement suffisait à
		// contredire ces phrases, le respect de la politique reposait sur la
		// vigilance de qui déploie.
		//
		// S'y ajoutait le régime des données : le palier gratuit de Gemini
		// prévoit la relecture humaine et demande explicitement de ne PAS lui
		// soumettre d'informations personnelles. Or ces routes transportent des
		// photos prises par les gens chez eux.
		//
		// Échouer ici est donc le comportement voulu. Rétablir Gemini
		// demanderait de republier la politique et d'en notifier les
		// utilisateurs, pas de décommenter une ligne.
		return errors.New(
			"AI_PROVIDER=gemini a été retiré : la politique de confidentialité " +
				"publiée promet un traitement par Mistral AI dans l'UE, sans transfert " +
				"hors UE. Cf. docs/fr/operations/fournisseurs-llm.md")
	case "", "mistral":
		// ⚠️ DEUX réglages à vérifier sur https://admin.mistral.ai/plateforme/privacy
		// AVANT d'envoyer la moindre photo d'utilisateur ici (#555) :
		//
		//   1. « Data usage for improving our services » → DÉSACTIVÉ.
		//      Le palier gratuit est opté-IN par défaut.
		//
		//   2. « Enable Labs models » → DÉSACTIVÉ. Son propre texte dit que les
		//      données servent à l'entraînement « regardless of my subscription
		//      plan or opt-out settings ». Activer Labs ANNULE donc le point 1.
		//
		// Corollaire pour MISTRAL_MODEL : ne jamais y poser un modèle Labs. Le
		// nom du modèle vient de l'environnement, donc rien dans ce code ne peut
		// empêcher cette bascule — seule la discipline de configuration le peut.
		//
		// Cf. docs/fr/operations/fournisseurs-llm.md.
		activeLLMProvider = newMistralProvider()
	default:
		return fmt.Errorf("AI_PROVIDER inconnu: %q (attendu: mistral)", os.Getenv("AI_PROVIDER"))
	}
	// L'étranglement est posé ici, une fois, plutôt que dans chaque
	// implémentation : un fournisseur ajouté demain en hérite sans rien écrire.
	activeLLMProvider = throttled(activeLLMProvider)
	return nil
}

// generateLLM appelle le fournisseur actif. Filet de sécurité si initLLMProvider
// n'a pas été appelé (ne devrait pas arriver en prod : main() l'initialise).
func generateLLM(ctx context.Context, req LLMRequest) (LLMResult, error) {
	if activeLLMProvider == nil {
		return LLMResult{}, errors.New("aucun fournisseur d'IA configuré")
	}
	return activeLLMProvider.Generate(ctx, req)
}

// providerName renvoie le nom du fournisseur actif (pour les logs).
func providerName() string {
	if activeLLMProvider == nil {
		return "none"
	}
	return activeLLMProvider.Name()
}
