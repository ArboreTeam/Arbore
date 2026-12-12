// Tests de scripts/import-icons.mjs. Lancer : node --test scripts/
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { run, apply, parsePreset, parseCsv, deriveName, imagesetContents, ImportError } from './import-icons.mjs';

const SVG = '<svg xmlns="http://www.w3.org/2000/svg"><circle r="1"/></svg>';
const SWIFT = `import SwiftUI

enum ArboreIcons {
    private static let organic = "p2b-sticker-organic"
    private static let bold = "p2-sticker-bold"

    // MARK: Nature
    static let semis = "\\(bold)__seedling__idea-1-soil-sprout__v4-expressive"
}
`;
const ICON_A = { set: 'p2-sticker-bold', c: 'seedling', i: 'idea-1-soil-sprout', v: 'v4-expressive' };
const ICON_B = { set: 'p2b-sticker-organic', c: 'sun', i: 'idea-3-sunbeam-badge', v: 'v4-expressive' };
const id = (e) => `${e.set}__${e.c}__${e.i}__${e.v}`;

function preset(extra = {}) {
  return {
    format: 'arbore-icon-preset',
    version: 2,
    name: 'test',
    preset: { a: 'p2b-sticker-organic', ai: 4, av: 'v4-expressive', keep: false, ov: { name: { sun: ICON_B }, inst: { semis: ICON_A } } },
    ...extra,
  };
}

function fixture() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'import-icons-'));
  const root = path.join(dir, 'root');
  const kit = path.join(dir, 'kit');
  fs.mkdirSync(path.join(root, 'cat'), { recursive: true });
  fs.mkdirSync(path.join(kit, 'test'), { recursive: true });
  fs.writeFileSync(path.join(root, 'ArboreIcon.swift'), SWIFT);
  for (const e of [ICON_A, ICON_B]) fs.writeFileSync(path.join(kit, 'test', `${id(e)}.svg`), SVG);
  fs.writeFileSync(path.join(kit, 'test.json'), JSON.stringify(preset()));
  const opts = { preset: path.join(kit, 'test.json'), root, catalog: 'cat', swift: 'ArboreIcon.swift' };
  return { dir, root, kit, opts };
}

test('refuse un preset de mauvaise version ou de mauvais format', () => {
  assert.throws(() => parsePreset(preset({ version: 1 })), /Version de preset non prise en charge : 1/);
  assert.throws(() => parsePreset(preset({ format: 'autre' })), /Format de preset inconnu/);
  assert.throws(() => parsePreset(preset({ preset: {} })), ImportError);
});

test('le premier passage écrit, le second ne change rien', () => {
  const f = fixture();
  const r1 = run(f.opts);
  assert.ok(r1.ops.length > 0);
  apply(r1.ops);
  const contents = fs.readFileSync(path.join(f.root, 'cat', `${id(ICON_B)}.imageset`, 'Contents.json'), 'utf8');
  assert.equal(contents, imagesetContents(id(ICON_B), false));
  assert.deepEqual(run(f.opts).ops, []);
  const swift = fs.readFileSync(path.join(f.root, 'ArboreIcon.swift'), 'utf8');
  // L'icône déjà nommée à la main n'est pas dupliquée ; l'autre entre dans le bloc.
  assert.equal((swift.match(/seedling__idea-1-soil-sprout/g) ?? []).length, 1);
  assert.match(swift, /MARK: Importées du kit[\s\S]*static let sunSunbeamBadge = "\\\(organic\)__sun__idea-3-sunbeam-badge__v4-expressive"/);
});

test('un SVG manquant est une erreur claire, sans rien écrire', () => {
  const f = fixture();
  fs.rmSync(path.join(f.kit, 'test', `${id(ICON_B)}.svg`));
  assert.throws(() => run(f.opts), (e) => e instanceof ImportError && e.message.includes('SVG manquant') && e.message.includes(`- ${id(ICON_B)}.svg`));
  assert.deepEqual(fs.readdirSync(path.join(f.root, 'cat')), []);
});

test('un SVG absent du kit est repris dans le dossier du pipeline', () => {
  const f = fixture();
  fs.rmSync(path.join(f.kit, 'test', `${id(ICON_B)}.svg`));
  const out = path.join(f.dir, 'pipe', 'svg', 'sun');
  fs.mkdirSync(out, { recursive: true });
  fs.writeFileSync(path.join(out, `${ICON_B.c}__${ICON_B.set}__${ICON_B.i}__${ICON_B.v}.svg`), SVG);
  const r = run({ ...f.opts, pipeline: [path.join(f.dir, 'pipe')] });
  assert.ok(r.ops.some((o) => o.file.endsWith(`${id(ICON_B)}.svg`)));
});

test('la variante sombre est posée, avec ses apparences', () => {
  const f = fixture();
  fs.writeFileSync(path.join(f.kit, 'test', `${id(ICON_B)}__dark.svg`), SVG);
  apply(run(f.opts).ops);
  const dir = path.join(f.root, 'cat', `${id(ICON_B)}.imageset`);
  const c = JSON.parse(fs.readFileSync(path.join(dir, 'Contents.json'), 'utf8'));
  assert.deepEqual(c.images[1].appearances, [{ appearance: 'luminosity', value: 'dark' }]);
  assert.equal(c.images[1].filename, `${id(ICON_B)}__dark.svg`);
  assert.ok(fs.existsSync(path.join(dir, `${id(ICON_B)}__dark.svg`)));
  assert.deepEqual(run(f.opts).ops, []);
});

test('ne supprime rien : imageset hors preset et variante sombre orpheline restent', () => {
  const f = fixture();
  fs.writeFileSync(path.join(f.kit, 'test', `${id(ICON_B)}__dark.svg`), SVG);
  apply(run(f.opts).ops);
  const stray = path.join(f.root, 'cat', 'autre.imageset');
  fs.mkdirSync(stray);
  fs.writeFileSync(path.join(stray, 'Contents.json'), '{}');
  fs.rmSync(path.join(f.kit, 'test', `${id(ICON_B)}__dark.svg`));
  apply(run(f.opts).ops);
  assert.ok(fs.existsSync(stray));
  assert.ok(fs.existsSync(path.join(f.root, 'cat', `${id(ICON_B)}.imageset`, `${id(ICON_B)}__dark.svg`)));
});

test('--existing-only n\'ajoute rien', () => {
  const f = fixture();
  assert.deepEqual(run({ ...f.opts, existingOnly: true }).ops, []);
});

test('petits utilitaires', () => {
  assert.deepEqual(parseCsv('a,b\n1,"x,y"\n'), [{ a: '1', b: 'x,y' }]);
  assert.equal(deriveName(ICON_B, new Set()), 'sunSunbeamBadge');
  assert.equal(deriveName(ICON_A, new Set()), 'seedlingSoilSproutBold');
  assert.equal(deriveName(ICON_B, new Set(['sunSunbeamBadge'])), 'sunSunbeamBadge2');
});

test('--prefer-pipeline fait gagner le SVG du pipeline, --refresh-catalog rafraîchit le hors-preset', () => {
  const f = fixture();
  apply(run(f.opts).ops);
  const HORS = { set: 'p2b-sticker-organic', c: 'cloud', i: 'idea-1-soft-cloud', v: 'v4-expressive' };
  const horsDir = path.join(f.root, 'cat', `${id(HORS)}.imageset`);
  fs.mkdirSync(horsDir);
  fs.writeFileSync(path.join(horsDir, `${id(HORS)}.svg`), SVG);
  fs.writeFileSync(path.join(horsDir, 'Contents.json'), imagesetContents(id(HORS), false));

  const pipe = path.join(f.dir, 'pipe', 'svg');
  const RECADRE = SVG.replace('r="1"', 'r="2"');
  for (const e of [ICON_B, HORS]) {
    fs.mkdirSync(path.join(pipe, e.c), { recursive: true });
    const stem = `${e.c}__${e.set}__${e.i}__${e.v}`;
    fs.writeFileSync(path.join(pipe, e.c, `${stem}.svg`), RECADRE);
    fs.writeFileSync(path.join(pipe, e.c, `${stem}__dark.svg`), SVG);
  }
  const lire = (e) => fs.readFileSync(path.join(f.root, 'cat', `${id(e)}.imageset`, `${id(e)}.svg`), 'utf8');

  // Sans l'option, le SVG du kit gagne : rien ne bouge.
  assert.deepEqual(run({ ...f.opts, pipeline: [path.dirname(pipe)] }).ops, []);

  apply(run({ ...f.opts, pipeline: [path.dirname(pipe)], preferPipeline: true, refreshCatalog: true, existingOnly: true }).ops);
  assert.equal(lire(ICON_B), RECADRE);
  assert.equal(lire(HORS), RECADRE);
  assert.equal(fs.readFileSync(path.join(horsDir, 'Contents.json'), 'utf8'), imagesetContents(id(HORS), true));
  assert.ok(fs.existsSync(path.join(horsDir, `${id(HORS)}__dark.svg`)));
  // Le hors-preset ne reçoit pas de constante.
  assert.ok(!fs.readFileSync(path.join(f.root, 'ArboreIcon.swift'), 'utf8').includes('cloud'));
});
