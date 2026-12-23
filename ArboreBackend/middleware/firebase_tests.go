package middleware

import "firebase.google.com/go/v4/auth"

// RemplacerClientAuthPourTests installe `client` comme vérificateur des jetons
// Firebase, et rend la fonction qui remet le précédent.
//
// Réservé aux tests du paquet `main` (intrusion_test.go), qui font passer de
// vrais jetons par le vrai middleware : le client vit dans une variable non
// exportée, et sans ce point d'accroche un test ne pourrait ni le poser ni,
// surtout, le retirer après lui — il resterait en place pour tous les tests
// suivants du binaire.
//
// Refusé en mode release : rien en production ne doit pouvoir changer le
// vérificateur des jetons après le démarrage.
func RemplacerClientAuthPourTests(client *auth.Client) (restaurer func()) {
	if isReleaseMode() {
		panic("RemplacerClientAuthPourTests appelé en mode release")
	}
	precedent := firebaseAuth
	firebaseAuth = client
	return func() { firebaseAuth = precedent }
}
