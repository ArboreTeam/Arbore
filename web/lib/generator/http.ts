// Garde commune aux routes de l'atelier.
//
// Le middleware exige une session valide et refuse tout ce qui ne vient pas de
// l'hôte de l'atelier. Les contrôles d'ici sont une ceinture de plus, et pas
// seulement pour l'hôte : une route qui écrit ou supprime vérifie elle-même la
// session (`sessionValide`). Une route qui échapperait un jour au matcher du
// middleware ne serait donc pas ouverte pour autant. C'est arrivé : le matcher
// excluait les chemins finissant par une extension d'image, et le dépôt comme
// la suppression d'une image source passaient sans session.
import { NextRequest, NextResponse } from 'next/server';

import { hoteAtelier } from './config';
import { COOKIE_SESSION, verifier } from './session';

export function bonHote(req: NextRequest): boolean {
  return (req.headers.get('host') || '').toLowerCase().split(':')[0] === hoteAtelier();
}

/**
 * Vrai si la requête porte une session d'atelier valide.
 *
 * Même vérification que le middleware, refaite dans la route : signature et
 * expiration du cookie. Sans secret configuré, aucune session n'est valide.
 */
export async function sessionValide(req: NextRequest): Promise<boolean> {
  const secret = process.env.GENERATOR_SESSION_SECRET || '';
  if (!secret) return false;
  return verifier(req.cookies.get(COOKIE_SESSION)?.value, secret);
}

/** Même réponse que le middleware pour une API sans session. */
export function nonAuthentifie() {
  return NextResponse.json({ error: 'Non authentifié' }, { status: 401 });
}

export function introuvable() {
  return NextResponse.json({ error: 'Not found' }, { status: 404 });
}

/** Lit un corps JSON sans jamais laisser une exception remonter en 500. */
export async function corps<T = Record<string, unknown>>(req: NextRequest): Promise<T | null> {
  try {
    return (await req.json()) as T;
  } catch {
    return null;
  }
}
