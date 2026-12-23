package middleware

import (
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/assert"
)

func TestSecurityHeadersSurToutesLesReponses(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	r.Use(SecurityHeaders())
	r.GET("/ok", func(c *gin.Context) { c.JSON(http.StatusOK, gin.H{}) })
	r.GET("/refus", func(c *gin.Context) { c.AbortWithStatusJSON(http.StatusUnauthorized, gin.H{}) })

	for _, chemin := range []string{"/ok", "/refus", "/inexistant"} {
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, chemin, nil))
		assert.Equal(t, "nosniff", rec.Header().Get("X-Content-Type-Options"), chemin)
		assert.Equal(t, "DENY", rec.Header().Get("X-Frame-Options"), chemin)
		assert.Equal(t, "no-referrer", rec.Header().Get("Referrer-Policy"), chemin)
	}
}

func TestNoStoreLaisseLeHandlerDecider(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	r.Use(NoStore())
	r.GET("/prive", func(c *gin.Context) { c.Status(http.StatusOK) })
	r.GET("/public", func(c *gin.Context) {
		c.Header("Cache-Control", "public, max-age=60")
		c.Status(http.StatusOK)
	})

	rec := httptest.NewRecorder()
	r.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/prive", nil))
	assert.Equal(t, "no-store", rec.Header().Get("Cache-Control"))

	rec = httptest.NewRecorder()
	r.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/public", nil))
	assert.Equal(t, "public, max-age=60", rec.Header().Get("Cache-Control"))
}
