// @vitest-environment node
//
// La session est vérifiée DANS les routes de l'atelier, pas seulement dans le
// middleware. Un chemin finissant par une extension d'image échappait au
// matcher du middleware : sans session, on pouvait lire, déposer et supprimer
// une image source. Ces tests appellent les routes directement, comme si le
// middleware n'existait pas : sans session, rien n'est lu, déposé ni supprimé ;
// avec une session, tout marche comme avant.
import { describe, it, expect, beforeAll, beforeEach, afterAll } from 'vitest';
import { mkdtempSync, mkdirSync, writeFileSync, existsSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const BAC = mkdtempSync(join(tmpdir(), 'session-routes-'));
const SECRET = 'secret-de-test-session-routes';
process.env.GENERATOR_DATA_DIR = BAC;
process.env.GENERATOR_HOST = 'generator.arbore.app';
process.env.GENERATOR_SESSION_SECRET = SECRET;

import { NextRequest } from 'next/server';

import { COOKIE_SESSION, emettre } from '@/lib/generator/session';
import { reinitialiser } from '@/lib/generator/depot';
import * as sources from './sources/[fichier]/route';
import * as artefacts from './artefacts/[plante]/[fichier]/route';
import * as pots from './pots/[fichier]/route';
import * as taches from './taches/route';
import * as tailles from './tailles/route';

afterAll(() => rmSync(BAC, { recursive: true, force: true }));

const HOTE = 'generator.arbore.app';
const IMG = Buffer.from('89504e470d0a1a0a', 'hex');
const source = (fichier: string) => ({ params: Promise.resolve({ fichier }) });
const artefact = (plante: string, fichier: string) => ({ params: Promise.resolve({ plante, fichier }) });

let valide = '';
let usurpee = '';
let expiree = '';
beforeAll(async () => {
  valide = await emettre(SECRET);
  usurpee = await emettre('un-autre-secret');
  expiree = await emettre(SECRET, Date.now() - 48 * 60 * 60 * 1000);
});

function req(methode: string, chemin: string, jeton?: string, corps?: BodyInit) {
  const headers: Record<string, string> = { host: HOTE };
  if (jeton) headers.cookie = `${COOKIE_SESSION}=${jeton}`;
  return new NextRequest(`https://${HOTE}${chemin}`, {
    method: methode, headers, body: corps, ...(corps ? { duplex: 'half' } : {}),
  } as ConstructorParameters<typeof NextRequest>[1]);
}

function poserSource(nom: string) {
  mkdirSync(join(BAC, 'sources'), { recursive: true });
  writeFileSync(join(BAC, 'sources', nom), IMG);
}

describe('routes de l atelier : la session est vérifiée dans la route', () => {
  beforeEach(() => {
    reinitialiser();
    rmSync(join(BAC, 'sources'), { recursive: true, force: true });
  });

  describe('sans session, un chemin en .png', () => {
    it('ne lit rien', async () => {
      poserSource('rosier.png');
      const r = await sources.GET(req('GET', '/api/generator/sources/rosier.png'), source('rosier.png'));
      expect(r.status).toBe(401);
      expect(r.headers.get('content-type')).toContain('application/json');
      expect(Buffer.from(await r.arrayBuffer()).includes(IMG)).toBe(false);
    });

    it('ne dépose rien', async () => {
      const r = await sources.PUT(
        req('PUT', '/api/generator/sources/intrus.png?position=0&final=1', undefined, IMG),
        source('intrus.png'),
      );
      expect(r.status).toBe(401);
      expect(existsSync(join(BAC, 'sources', 'intrus.png'))).toBe(false);
    });

    it('ne supprime rien', async () => {
      poserSource('rosier.png');
      const r = await sources.DELETE(req('DELETE', '/api/generator/sources/rosier.png'), source('rosier.png'));
      expect(r.status).toBe(401);
      expect(existsSync(join(BAC, 'sources', 'rosier.png'))).toBe(true);
      expect(readFileSync(join(BAC, 'sources', 'rosier.png')).equals(IMG)).toBe(true);
    });

    it('ne renomme rien', async () => {
      poserSource('rosier.png');
      const r = await sources.PATCH(req('PATCH', '/api/generator/sources/rosier.png'), source('rosier.png'));
      expect(r.status).toBe(401);
      expect(existsSync(join(BAC, 'sources', 'rosier.png'))).toBe(true);
    });

    it('ne lit ni ne dépose un artefact', async () => {
      const lu = await artefacts.GET(
        req('GET', '/api/generator/artefacts/rosier/apercu.png'), artefact('rosier', 'apercu.png'));
      expect(lu.status).toBe(401);
      const depose = await artefacts.PUT(
        req('PUT', '/api/generator/artefacts/rosier/apercu.png?position=0&final=1', undefined, IMG),
        artefact('rosier', 'apercu.png'),
      );
      expect(depose.status).toBe(401);
      expect(existsSync(join(BAC, 'artefacts', 'rosier', 'apercu.png'))).toBe(false);
    });

    it('vaut pour les autres extensions d image et pour les pots', async () => {
      for (const nom of ['a.jpg', 'a.jpeg', 'a.webp']) {
        const r = await sources.PUT(
          req('PUT', `/api/generator/sources/${nom}?position=0&final=1`, undefined, IMG), source(nom));
        expect(r.status, nom).toBe(401);
        expect(existsSync(join(BAC, 'sources', nom)), nom).toBe(false);
      }
      const pot = await pots.DELETE(req('DELETE', '/api/generator/pots/pot.glb'), source('pot.glb'));
      expect(pot.status).toBe(401);
    });
  });

  it('une session usurpée ou expirée ne vaut pas mieux qu aucune', async () => {
    for (const jeton of [usurpee, expiree, 'nimporte.quoi']) {
      const r = await sources.PUT(
        req('PUT', '/api/generator/sources/intrus.png?position=0&final=1', jeton, IMG), source('intrus.png'));
      expect(r.status).toBe(401);
      expect(existsSync(join(BAC, 'sources', 'intrus.png'))).toBe(false);
    }
  });

  it('sans secret configuré, aucune session n est valide', async () => {
    const garde = process.env.GENERATOR_SESSION_SECRET;
    process.env.GENERATOR_SESSION_SECRET = '';
    try {
      const r = await sources.DELETE(req('DELETE', '/api/generator/sources/rosier.png', valide), source('rosier.png'));
      expect(r.status).toBe(401);
    } finally {
      process.env.GENERATOR_SESSION_SECRET = garde;
    }
  });

  it('les autres routes qui écrivent refusent aussi sans session', async () => {
    const tache = await taches.POST(req('POST', '/api/generator/taches', undefined, JSON.stringify({ plante: 'rosier' })));
    expect(tache.status).toBe(401);
    const taille = await tailles.POST(req('POST', '/api/generator/tailles', undefined, JSON.stringify({})));
    expect(taille.status).toBe(401);
  });

  describe('avec une session, tout marche comme avant', () => {
    it('dépose, lit puis supprime une image source', async () => {
      const depose = await sources.PUT(
        req('PUT', '/api/generator/sources/rosier.png?position=0&final=1', valide, IMG), source('rosier.png'));
      expect(depose.status).toBeLessThan(300);
      expect(existsSync(join(BAC, 'sources', 'rosier.png'))).toBe(true);

      const lu = await sources.GET(req('GET', '/api/generator/sources/rosier.png', valide), source('rosier.png'));
      expect(lu.status).toBe(200);
      expect(lu.headers.get('content-type')).toBe('image/png');
      expect(Buffer.from(await lu.arrayBuffer()).equals(IMG)).toBe(true);

      const efface = await sources.DELETE(req('DELETE', '/api/generator/sources/rosier.png', valide), source('rosier.png'));
      expect(efface.status).toBeLessThan(300);
      expect(existsSync(join(BAC, 'sources', 'rosier.png'))).toBe(false);
    });
  });
});
