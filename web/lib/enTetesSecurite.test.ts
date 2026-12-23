import { describe, expect, it } from 'vitest';
const { enTetesSecurite, directivesCsp } = require('./enTetesSecurite');

type EnTete = { key: string; value: string };
const valeur = (nom: string) =>
  (enTetesSecurite as EnTete[]).find((h) => h.key.toLowerCase() === nom.toLowerCase())?.value;

describe('en-têtes de sécurité du web', () => {
  it('garde les six en-têtes déjà en service, à l’identique', () => {
    expect(valeur('X-Frame-Options')).toBe('DENY');
    expect(valeur('X-Content-Type-Options')).toBe('nosniff');
    expect(valeur('Referrer-Policy')).toBe('strict-origin-when-cross-origin');
    expect(valeur('Strict-Transport-Security')).toBe('max-age=31536000');
    expect(valeur('Cross-Origin-Opener-Policy')).toBe('same-origin-allow-popups');
    expect(valeur('Permissions-Policy')).toBe(
      'camera=(), microphone=(), geolocation=(), browsing-topics=()',
    );
  });

  it('pose la CSP en RAPPORT SEULEMENT, jamais appliquée à ce stade', () => {
    expect(valeur('Content-Security-Policy-Report-Only')).toBeTruthy();
    // La bascule en CSP appliquée se fera dans une PR à part, après observation.
    expect(valeur('Content-Security-Policy')).toBeUndefined();
  });

  it('n’envoie les rapports à aucun service tiers', () => {
    const csp = valeur('Content-Security-Policy-Report-Only') ?? '';
    expect(csp).not.toMatch(/report-uri|report-to/);
  });

  it('couvre les sources dont l’app a besoin pour la connexion et les images', () => {
    const csp = (directivesCsp as string[]).join('; ');
    expect(csp).toContain("default-src 'self'");
    expect(csp).toContain('https://apis.google.com'); // popup Google
    expect(csp).toContain('https://*.googleapis.com'); // jetons Firebase Auth
    expect(csp).toContain('https://*.firebaseapp.com'); // gestionnaire d'auth
    expect(csp).toMatch(/img-src [^;]*https:/); // vignettes servies par le back
    expect(csp).toContain("frame-ancestors 'none'");
    expect(csp).toContain("object-src 'none'");
  });

  it('n’a pas d’en-tête en double', () => {
    const noms = (enTetesSecurite as EnTete[]).map((h) => h.key.toLowerCase());
    expect(new Set(noms).size).toBe(noms.length);
  });
});
