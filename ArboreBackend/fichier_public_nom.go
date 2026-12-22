package main

import (
	"regexp"
	"strings"
)

// motifNomDeFichierPublic borne le nom demandé sur les routes publiques
// GET /photos/:filename et GET /models/thumbnails/:filename : lettres,
// chiffres, point, tiret et soulignement, 128 au plus. Ni barre, ni saut de
// ligne, ni caractère décodé de l'URL n'atteint le stockage ou les journaux
// (alerte CodeQL go/log-injection #331). Les 274 vignettes servies en prod et
// en dev le respectent (relevé du 21/12/2026).
var motifNomDeFichierPublic = regexp.MustCompile(`^[A-Za-z0-9._-]{1,128}$`)

// nomDeFichierPublicValide dit si `nom` peut être servi par ces routes.
func nomDeFichierPublicValide(nom string) bool {
	return motifNomDeFichierPublic.MatchString(nom) && !strings.Contains(nom, "..")
}
