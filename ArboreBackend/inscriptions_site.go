// inscriptions_site.go
//
// Inscriptions déposées depuis le site vitrine (https://www.arbore.app).
//
// Le site est une page statique servie par GitHub Pages : il n'a pas de serveur
// pour recevoir un formulaire. Sans cette route, la landing n'offrait aucun
// moyen de s'inscrire, et son taux de conversion était impossible à mesurer
// (livrables EIP n° 10 et 12).
//
// Ce qu'on garde : l'adresse, la section du site d'où vient l'inscription, la
// version du texte de consentement accepté, et la date. Rien d'autre — ni IP,
// ni navigateur. Une adresse déjà inscrite n'est pas dupliquée, et la réponse
// est la même dans les deux cas : la route ne doit pas permettre de savoir si
// une adresse est déjà connue.
//
// Conservation : un index TTL sur `creeLe` (indexes.go) supprime l'inscription
// au bout de 3 ans, durée annoncée par la politique de confidentialité. Une
// demande de suppression se traite à la main (docs/fr/operations/inscriptions-site.md).
//
// Mesure : chaque inscription acceptée incrémente `inscriptions_stats`, un
// document par jour et par source qui ne porte qu'un nombre. Le pot de miel
// n'y compte pas.
package main

import (
	"context"
	"log"
	"net/http"
	"net/mail"
	"os"
	"strings"
	"time"

	"ArboreBackend/middleware"

	"github.com/gin-gonic/gin"
	"go.mongodb.org/mongo-driver/bson"
	"go.mongodb.org/mongo-driver/mongo"
	"go.mongodb.org/mongo-driver/mongo/options"
)

const (
	collectionInscriptionsSite  = "inscriptions_site"
	collectionInscriptionsStats = "inscriptions_stats"

	// dureeConservationInscription est le délai, en secondes, au bout duquel
	// l'index TTL supprime une inscription : 3 ans, comme l'annonce la
	// politique de confidentialité du site, comme le préconise la CNIL.
	dureeConservationInscription int32 = 3 * 365 * 24 * 60 * 60

	// versionConsentementInscription identifie le texte affiché à côté de la
	// case à cocher sur le site. À changer en même temps que ce texte : c'est
	// ce qui permet de prouver ce qu'une personne a accepté.
	versionConsentementInscription = "site-2026-12-08"

	// Un courriel, une case et une source tiennent en quelques centaines
	// d'octets ; 2 Kio laissent de la marge sans rien accepter d'autre.
	tailleMaxCorpsInscription = 2 << 10

	// Longueur maximale d'une adresse selon la RFC 5321.
	longueurMaxEmail = 254
)

// originesInscriptionParDefaut sont les deux adresses du site vitrine. Elles
// peuvent être remplacées par `INSCRIPTIONS_ALLOWED_ORIGINS` (liste séparée par
// des virgules), par exemple pour essayer le formulaire en local.
var originesInscriptionParDefaut = []string{"https://www.arbore.app", "https://arbore.app"}

// sourcesInscription liste les sections du site qui envoient le formulaire.
// Liste fermée, et non un motif : la source sert de clé au compteur
// journalier, et un robot qui inventerait des sources créerait autant de
// documents. La valeur rendue est la constante de la table, jamais la chaîne
// reçue. Ajouter ici toute nouvelle section du site avant de la publier.
var sourcesInscription = map[string]string{
	"landing-inscription": "landing-inscription",
	"landing-hero":        "landing-hero",
	"landing-fin":         "landing-fin",
}

type demandeInscriptionSite struct {
	Email        string `json:"email"`
	Consentement bool   `json:"consentement"`
	Source       string `json:"source"`
	// SiteWeb est un pot de miel : le champ est caché aux humains sur le site.
	// Un robot qui remplit tous les champs le remplit aussi.
	SiteWeb string `json:"siteWeb"`
}

type inscriptionSite struct {
	Email               string    `bson:"email"`
	Source              string    `bson:"source"`
	VersionConsentement string    `bson:"versionConsentement"`
	CreeLe              time.Time `bson:"creeLe"`
}

// originesInscription rend les origines navigateur autorisées à appeler la
// route d'inscription.
func originesInscription() []string {
	if origines := parseAllowedOrigins(os.Getenv("INSCRIPTIONS_ALLOWED_ORIGINS")); len(origines) > 0 {
		return origines
	}
	return originesInscriptionParDefaut
}

// corsInscriptions ouvre la seule route d'inscription au site vitrine, sans
// cookies ni en-tête d'authentification.
//
// Ce n'est pas le CORS global de `configureCORS` : celui-là autorise les
// identifiants (`AllowCredentials`) sur toutes les routes, ce qui n'a rien à
// faire ici. Une requête sans en-tête Origin (curl, un serveur) passe : elle
// n'est pas soumise au CORS, et la limite de débit la borne.
func corsInscriptions(origines []string) gin.HandlerFunc {
	autorisees := make(map[string]bool, len(origines))
	for _, o := range origines {
		autorisees[o] = true
	}
	return func(c *gin.Context) {
		origine := c.GetHeader("Origin")
		if origine == "" {
			c.Next()
			return
		}
		c.Header("Vary", "Origin")
		if !autorisees[origine] {
			c.AbortWithStatusJSON(http.StatusForbidden, gin.H{
				"error": "Origin not allowed",
				"code":  "ORIGIN_NOT_ALLOWED",
			})
			return
		}
		c.Header("Access-Control-Allow-Origin", origine)
		if c.Request.Method == http.MethodOptions {
			c.Header("Access-Control-Allow-Methods", "POST, OPTIONS")
			c.Header("Access-Control-Allow-Headers", "Content-Type")
			c.Header("Access-Control-Max-Age", "600")
			c.AbortWithStatus(http.StatusNoContent)
			return
		}
		c.Next()
	}
}

// normaliserEmailInscription rend l'adresse en minuscules et sans espaces, ou
// une chaîne vide si elle n'est pas une adresse simple et valide. Les formes
// « Nom <adresse> » sont refusées : on ne stocke que l'adresse.
func normaliserEmailInscription(brut string) string {
	email := strings.ToLower(strings.TrimSpace(brut))
	if email == "" || len(email) > longueurMaxEmail {
		return ""
	}
	adresse, err := mail.ParseAddress(email)
	if err != nil || adresse.Address != email || adresse.Name != "" {
		return ""
	}
	arobase := strings.LastIndex(email, "@")
	domaine := email[arobase+1:]
	if !strings.Contains(domaine, ".") || strings.HasPrefix(domaine, ".") || strings.HasSuffix(domaine, ".") {
		return ""
	}
	return email
}

// normaliserSourceInscription rend la section connue du site d'où vient
// l'inscription (`landing-inscription`, `landing-hero`…), et `inconnue` pour
// toute autre valeur.
func normaliserSourceInscription(brut string) string {
	if source, connue := sourcesInscription[strings.ToLower(strings.TrimSpace(brut))]; connue {
		return source
	}
	return "inconnue"
}

// monterRouteInscriptions branche POST et OPTIONS /public/inscriptions avec
// toute leur chaîne : CORS du site, limite de débit, taille de corps. Les tests
// passent par ici pour vérifier la chaîne réelle, pas une copie.
func monterRouteInscriptions(routeur gin.IRoutes, limiteur gin.HandlerFunc, origines []string) {
	corsDuSite := corsInscriptions(origines)
	routeur.OPTIONS("/public/inscriptions", corsDuSite)
	routeur.POST("/public/inscriptions",
		corsDuSite,
		limiteur,
		middleware.MaxBodyBytes(tailleMaxCorpsInscription),
		creerInscriptionSite)
}

// compterInscription ajoute 1 au compteur du jour (UTC) pour cette source.
// Le document ne porte que `jour`, `source` et `n` : aucune adresse, IP ni
// navigateur. Un échec est journalisé sans faire échouer l'inscription, qui
// est déjà enregistrée.
func compterInscription(ctx context.Context, db *mongo.Database, source string, maintenant time.Time) {
	_, err := db.Collection(collectionInscriptionsStats).UpdateOne(
		ctx,
		bson.M{"jour": maintenant.UTC().Format("2006-01-02"), "source": source},
		bson.M{"$inc": bson.M{"n": 1}},
		options.Update().SetUpsert(true),
	)
	if err != nil {
		log.Printf("⚠️  inscription site : compteur non incrémenté : %v", err)
	}
}

// creerInscriptionSite répond à POST /public/inscriptions.
func creerInscriptionSite(c *gin.Context) {
	var demande demandeInscriptionSite
	if err := c.ShouldBindJSON(&demande); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid request body", "code": "INVALID_BODY"})
		return
	}

	// Un robot reçoit la même réponse qu'un humain, pour ne rien lui apprendre.
	// Il n'est pas compté non plus.
	if strings.TrimSpace(demande.SiteWeb) != "" {
		c.JSON(http.StatusCreated, gin.H{"ok": true})
		return
	}

	if !demande.Consentement {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Consent is required", "code": "CONSENT_REQUIRED"})
		return
	}

	email := normaliserEmailInscription(demande.Email)
	if email == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid email address", "code": "INVALID_EMAIL"})
		return
	}

	// Aucune clé d'API sur cette route : getDatabaseForRequest rend toujours
	// la base de production.
	db := getDatabaseForRequest(c)
	if db == nil {
		c.JSON(http.StatusServiceUnavailable, gin.H{"error": "Database unavailable", "code": "DB_UNAVAILABLE"})
		return
	}

	ctx, annuler := context.WithTimeout(c.Request.Context(), 5*time.Second)
	defer annuler()

	maintenant := time.Now().UTC()
	inscription := inscriptionSite{
		Email:               email,
		Source:              normaliserSourceInscription(demande.Source),
		VersionConsentement: versionConsentementInscription,
		CreeLe:              maintenant,
	}
	// $setOnInsert : une seconde inscription de la même adresse ne change rien,
	// pas même la date de la première.
	_, err := db.Collection(collectionInscriptionsSite).UpdateOne(
		ctx,
		bson.M{"email": bson.M{"$eq": email}},
		bson.M{"$setOnInsert": inscription},
		options.Update().SetUpsert(true),
	)
	if err != nil {
		log.Printf("❌ inscription site : écriture impossible : %v", err)
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Could not save", "code": "SAVE_FAILED"})
		return
	}

	// Compte toute inscription acceptée, adresse nouvelle ou déjà connue : le
	// numérateur du taux de conversion est le nombre d'envois réussis.
	compterInscription(ctx, db, inscription.Source, maintenant)

	c.JSON(http.StatusCreated, gin.H{"ok": true})
}
