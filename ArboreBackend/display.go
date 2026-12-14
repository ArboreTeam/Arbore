package main

import (
	"net/http"

	"github.com/gin-gonic/gin"
)

// Bloc `display` : textes courts pour l'affichage, écrits en base sous
// `display.<cle>.<langue>`. Les textes longs (`translations`) restent la source
// de l'assistant, des recommandations et des pages détaillées.

// languesAffichage : les valeurs acceptées par `?lang=`.
var languesAffichage = map[string]bool{"fr": true, "en": true, "es": true, "de": true}

// langueAffichage lit `?lang=`. Absent : ("", true), aucune clé `display` ne sera
// émise. Hors des quatre valeurs : réponse 400 déjà écrite et ok=false, plutôt
// qu'une langue devinée.
func langueAffichage(c *gin.Context) (lang string, ok bool) {
	lang, present := c.GetQuery("lang")
	if !present {
		return "", true
	}
	if !languesAffichage[lang] {
		c.JSON(http.StatusBadRequest, gin.H{
			"error": "Langue invalide : fr, en, es ou de attendu.",
			"code":  "INVALID_LANG",
		})
		return "", false
	}
	return lang, true
}

// courtsPour extrait les textes courts d'une seule langue. Une clé dont le
// court manque (ou est vide) dans cette langue n'est pas émise : jamais le court
// d'une autre langue. Renvoie nil sans langue ou sans texte, ce que `omitempty`
// retire de la réponse.
func courtsPour(p Plant, lang string) map[string]string {
	if lang == "" || len(p.Display) == 0 {
		return nil
	}
	var sortie map[string]string
	for cle, parLangue := range p.Display {
		texte := parLangue[lang]
		if texte == "" {
			continue
		}
		if sortie == nil {
			sortie = make(map[string]string, len(p.Display))
		}
		sortie[cle] = texte
	}
	return sortie
}

// avecCourts pose le bloc `display` de la langue sur une réponse.
func avecCourts(rep plantResponse, lang string) plantResponse {
	rep.Courts = courtsPour(rep.Plant, lang)
	return rep
}

// composerCatalogue assemble la liste. Les deux chemins (pots disponibles ou
// non) passent par la même composition, donc par les mêmes courts : le
// catalogue servi sans pots ne perd pas `display`.
func composerCatalogue(plants []Plant, pots []Pot, potsDispo bool, lang string) []plantResponse {
	reponses := make([]plantResponse, 0, len(plants))
	for _, p := range plants {
		var rep plantResponse
		if potsDispo {
			rep = composerPlante(p, pots, "")
		} else {
			rep = plantResponse{Plant: p}
		}
		reponses = append(reponses, avecCourts(rep, lang))
	}
	return reponses
}
