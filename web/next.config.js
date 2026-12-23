const { withSentryConfig } = require('@sentry/nextjs');
const pkg = require('./package.json');
const { enTetesSecurite } = require('./lib/enTetesSecurite');

/** @type {import('next').NextConfig} */
const nextConfig = {
  // Version de l'app exposée au bundle (affichée dans les paramètres). #23
  env: {
    NEXT_PUBLIC_APP_VERSION: pkg.version,
  },
  // Sortie autonome (server.js + node_modules minimal) → image Docker légère.
  output: 'standalone',
  images: { unoptimized: true },
  poweredByHeader: false,
  // En-têtes de sécurité appliqués à toutes les routes : voir
  // lib/enTetesSecurite.js (testés, CSP en rapport seulement).
  async headers() {
    return [{ source: '/:path*', headers: enTetesSecurite }];
  },
};

// withSentryConfig n'échoue pas le build si DSN/authToken sont absents :
// l'upload des source maps est simplement ignoré (utile en local).
module.exports = withSentryConfig(nextConfig, {
  silent: !process.env.CI,
  org: process.env.SENTRY_ORG,
  project: process.env.SENTRY_PROJECT,
  authToken: process.env.SENTRY_AUTH_TOKEN,
});
