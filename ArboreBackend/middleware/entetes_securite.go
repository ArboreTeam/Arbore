package middleware

import "github.com/gin-gonic/gin"

// En-têtes de sécurité de l'API — constat S1 des tests d'intrusion
// (intrusion_test.go, 23/12/2026) : ni le back ni nginx n'en posaient aucun.
//
// Ils sont posés AVANT le handler, donc présents aussi sur les refus (401,
// 403, 429) et les erreurs. Un handler peut encore en remplacer un après coup :
// c'est voulu pour `Cache-Control`, que les vignettes et photos publiques
// règlent elles-mêmes (`cacheDesActifsPublics`).

// SecurityHeaders pose les en-têtes valables pour toute réponse de l'API.
//
//   - `X-Content-Type-Options: nosniff` : le navigateur s'en tient au
//     Content-Type annoncé, et n'interprète jamais une réponse JSON comme du
//     HTML ou du script. C'est le manque qui comptait.
//   - `X-Frame-Options: DENY` : aucune réponse ne s'affiche dans un cadre.
//   - `Referrer-Policy: no-referrer` : une API n'a aucune raison de transmettre
//     l'adresse d'où l'on vient si une réponse est ouverte dans un navigateur.
func SecurityHeaders() gin.HandlerFunc {
	return func(c *gin.Context) {
		h := c.Writer.Header()
		h.Set("X-Content-Type-Options", "nosniff")
		h.Set("X-Frame-Options", "DENY")
		h.Set("Referrer-Policy", "no-referrer")
		c.Next()
	}
}

// NoStore interdit toute mise en cache : à monter sur les routes
// authentifiées, dont les réponses sont propres à un utilisateur. Sans lui, un
// cache intermédiaire ou partagé (proxy d'entreprise, cache du navigateur sur
// un poste commun) pourrait garder et resservir les données d'un compte.
//
// L'app iOS n'en dépend pas : les modèles 3D sont gardés dans ses propres
// fichiers (ModelCacheManager), pas dans le cache HTTP.
func NoStore() gin.HandlerFunc {
	return func(c *gin.Context) {
		c.Writer.Header().Set("Cache-Control", "no-store")
		c.Next()
	}
}
