// En-têtes de sécurité du web, appliqués à toutes les routes par next.config.js.
//
// Sortis de next.config.js pour être TESTÉS : une faute de frappe dans un nom
// d'en-tête ne casse aucun build, elle retire juste la protection en silence.
// (CommonJS, parce que next.config.js est chargé par Node sans transpilation.)

// Politique de sécurité du contenu (CSP) — en RAPPORT SEULEMENT.
//
// Constat 7 de l'audit RNCP BC06 (2026-12). Elle part en
// `Content-Security-Policy-Report-Only` : le navigateur N'APPLIQUE rien, il
// signale dans sa console chaque ressource qu'une CSP appliquée aurait
// bloquée. On l'observe une à deux semaines, on complète la liste avec ce qui
// remonte, et une PR à part la bascule en `Content-Security-Policy`.
//
// Sources recensées dans le code au 2026-12-23 :
// - l'API passe par le proxy de même origine `/api/backend` (lib/api.ts) ;
// - Firebase Auth : `getAuth` seul (pas de Firestore) — jetons sur
//   identitytoolkit et securetoken (*.googleapis.com), popup Google via
//   apis.google.com, et le gestionnaire `/__/auth/` servi en même origine par
//   nginx (authDomain personnalisé), avec repli sur *.firebaseapp.com ;
// - Sentry : *.ingest.sentry.io et *.ingest.de.sentry.io ;
// - images : URL absolues venues du back (vignettes, photos) — `https:`.
// 'unsafe-inline' sur les scripts : Next.js injecte des scripts en ligne pour
// l'hydratation. Le retirer demanderait des nonces, donc un rendu dynamique de
// chaque page : hors de portée de cette première étape.
//
// Aucun `report-uri` : les rapports restent dans la console du navigateur.
// En envoyer à un service (Sentry sait les recevoir) ferait partir l'adresse
// des pages visitées et l'IP du visiteur vers un tiers : à décider à part, et à
// refléter dans la politique de confidentialité si on le fait.
const directivesCsp = [
  "default-src 'self'",
  "script-src 'self' 'unsafe-inline' https://apis.google.com",
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data: blob: https:",
  "font-src 'self' data:",
  "connect-src 'self' https://*.googleapis.com https://*.ingest.sentry.io https://*.ingest.de.sentry.io",
  "frame-src 'self' https://*.firebaseapp.com https://accounts.google.com https://appleid.apple.com",
  "worker-src 'self' blob:",
  "object-src 'none'",
  "base-uri 'self'",
  "form-action 'self'",
  "frame-ancestors 'none'",
];

const enTetesSecurite = [
  { key: 'X-Frame-Options', value: 'DENY' },
  { key: 'X-Content-Type-Options', value: 'nosniff' },
  { key: 'Referrer-Policy', value: 'strict-origin-when-cross-origin' },
  { key: 'Strict-Transport-Security', value: 'max-age=31536000' },
  // OAuth via signInWithPopup (Google/Apple) : la valeur par défaut du
  // navigateur isole la popup et fait échouer window.close/closed
  // (warnings COOP en console). `same-origin-allow-popups` garde
  // l'isolation cross-origin tout en autorisant le dialogue avec la popup.
  { key: 'Cross-Origin-Opener-Policy', value: 'same-origin-allow-popups' },
  {
    key: 'Permissions-Policy',
    value: 'camera=(), microphone=(), geolocation=(), browsing-topics=()',
  },
  { key: 'Content-Security-Policy-Report-Only', value: directivesCsp.join('; ') },
];

module.exports = { enTetesSecurite, directivesCsp };
