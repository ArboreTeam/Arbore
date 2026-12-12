#!/usr/bin/env node
// Importe les icônes d'un preset exporté du UI Kit dans l'app iOS.
//
//   node scripts/import-icons.mjs docs/design-system/presets/DA-icones-v2.json
//   node scripts/import-icons.mjs <preset.json> --pipeline assets-pipeline/output-v4-full
//   node scripts/import-icons.mjs <preset.json> --check
//
// Ce que le script écrit, et rien d'autre :
//   - un imageset par icône dans `Assets.xcassets/Icons` (SVG, « Preserve
//     Vector Data », rendu « original »), nommé `patte__concept__idée__variante` ;
//   - la variante sombre de l'imageset quand `<nom>__dark.svg` existe à côté
//     du SVG source ;
//   - les constantes manquantes de `ArboreIcons`, dans le bloc
//     « Importées du kit » en fin d'énumération.
//
// Il ne supprime jamais rien : une icône sortie du preset reste dans le
// catalogue tant que quelqu'un ne la retire pas à la main.
//
// Zéro dépendance : Node 18 ou plus.

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

export const FORMAT = 'arbore-icon-preset';
export const VERSION = 2;
export const BLOCK_MARK = '// MARK: Importées du kit';

const SCRIPT_DIR = path.dirname(fileURLToPath(import.meta.url));
const DEFAULT_ROOT = path.resolve(SCRIPT_DIR, '..');
const REL_CATALOG = 'ArboreUi/ArboreUi/Assets/Assets.xcassets/Icons';
const REL_SWIFT = 'ArboreUi/ArboreUi/DesignSystem/ArboreIcon.swift';

export class ImportError extends Error {}

// ---------------------------------------------------------------------------
// Lecture du preset
// ---------------------------------------------------------------------------

export function iconId({ set, c, i, v }) {
  return `${set}__${c}__${i}__${v}`;
}

/** Valide le preset et renvoie { name, icons: Map<id, {set,c,i,v}> }. */
export function parsePreset(json, { name } = {}) {
  if (!json || typeof json !== 'object') {
    throw new ImportError('Le preset n\'est pas un objet JSON.');
  }
  if (json.format !== FORMAT) {
    throw new ImportError(
      `Format de preset inconnu : « ${json.format ?? 'absent'} » (attendu : « ${FORMAT} »).`,
    );
  }
  if (json.version !== VERSION) {
    throw new ImportError(
      `Version de preset non prise en charge : ${json.version ?? 'absente'} (attendu : ${VERSION}). ` +
        'Réexporte le preset depuis la dernière version du UI Kit.',
    );
  }
  let preset = json.preset;
  let presetName = json.name;
  if (name) {
    preset = json.presets?.[name];
    presetName = name;
    if (!preset) {
      const known = Object.keys(json.presets ?? {}).join(', ') || 'aucun';
      throw new ImportError(`Preset « ${name} » introuvable dans le fichier (disponibles : ${known}).`);
    }
  }
  if (!preset || typeof preset !== 'object' || typeof preset.ov !== 'object' || preset.ov === null) {
    throw new ImportError('Le preset ne contient pas de section « ov » (surcharges par concept et par emplacement).');
  }
  const icons = new Map();
  for (const [group, entries] of Object.entries(preset.ov)) {
    for (const [key, e] of Object.entries(entries ?? {})) {
      for (const f of ['set', 'c', 'i', 'v']) {
        if (typeof e?.[f] !== 'string' || e[f] === '') {
          throw new ImportError(`Entrée « ${group}.${key} » invalide : champ « ${f} » manquant.`);
        }
      }
      icons.set(iconId(e), { set: e.set, c: e.c, i: e.i, v: e.v });
    }
  }
  return { name: presetName, icons };
}

/** CSV minimal (guillemets, virgules et retours à la ligne dans les champs). */
export function parseCsv(text) {
  const rows = [];
  let row = [];
  let field = '';
  let quoted = false;
  const src = text.replace(/^﻿/, '');
  for (let k = 0; k < src.length; k++) {
    const ch = src[k];
    if (quoted) {
      if (ch === '"' && src[k + 1] === '"') { field += '"'; k++; }
      else if (ch === '"') quoted = false;
      else field += ch;
    } else if (ch === '"') quoted = true;
    else if (ch === ',') { row.push(field); field = ''; }
    else if (ch === '\n' || ch === '\r') {
      if (ch === '\r' && src[k + 1] === '\n') k++;
      row.push(field); field = '';
      if (row.some((x) => x !== '')) rows.push(row);
      row = [];
    } else field += ch;
  }
  if (field !== '' || row.length) { row.push(field); if (row.some((x) => x !== '')) rows.push(row); }
  if (!rows.length) return [];
  const [head, ...body] = rows;
  return body.map((r) => Object.fromEntries(head.map((h, n) => [h.trim(), r[n] ?? ''])));
}

/** Icônes listées dans `liste-icones.csv` (colonnes patte, concept, idée, variante). */
export function iconsFromCsv(text) {
  const out = new Map();
  for (const r of parseCsv(text)) {
    const e = { set: r['patte'], c: r['concept'], i: r['idée'], v: r['variante'] };
    if (!e.set || !e.c || !e.i || !e.v) continue;
    out.set(iconId(e), e);
  }
  return out;
}

// ---------------------------------------------------------------------------
// Recherche des SVG sources
// ---------------------------------------------------------------------------

function walkSvg(dir, acc = []) {
  let entries;
  try { entries = fs.readdirSync(dir, { withFileTypes: true }); } catch { return acc; }
  for (const e of entries.sort((a, b) => a.name.localeCompare(b.name))) {
    if (e.name === 'node_modules' || e.name.startsWith('.')) continue;
    const p = path.join(dir, e.name);
    if (e.isDirectory()) walkSvg(p, acc);
    else if (e.name.endsWith('.svg')) acc.push(p);
  }
  return acc;
}

/**
 * Index des SVG d'un dossier, par identifiant `patte__concept__idée__variante`.
 * Accepte le nommage du catalogue et celui du générateur
 * (`concept__patte__idée__variante`).
 */
export function indexSvgDir(dir) {
  const index = new Map();
  for (const file of walkSvg(dir)) {
    const stem = path.basename(file, '.svg');
    if (stem.endsWith('__dark')) continue;
    const parts = stem.split('__');
    if (parts.length !== 4) continue;
    const [a, b, i, v] = parts;
    // La patte commence par `p<chiffre>` ; le concept jamais.
    const isPatte = (s) => /^p\d/.test(s);
    const id = isPatte(a) ? stem : isPatte(b) ? `${b}__${a}__${i}__${v}` : null;
    if (!id) continue;
    if (!index.has(id)) index.set(id, []);
    index.get(id).push(file);
  }
  return index;
}

/**
 * Résout chaque icône vers un SVG. Plusieurs candidats de contenu différent
 * dans un même dossier : erreur, plutôt que de deviner.
 */
export function resolveSources(icons, sources) {
  const found = new Map();
  const missing = [];
  const ambiguous = [];
  for (const [id] of icons) {
    let hit = null;
    for (const src of sources) {
      const files = src.index.get(id);
      if (!files) continue;
      const distinct = new Set(files.map((f) => fs.readFileSync(f).toString('base64')));
      if (distinct.size > 1) { ambiguous.push({ id, files }); hit = 'ambiguous'; break; }
      hit = files[0];
      break;
    }
    if (hit === null) missing.push(id);
    else if (hit !== 'ambiguous') found.set(id, hit);
  }
  return { found, missing, ambiguous };
}

// ---------------------------------------------------------------------------
// Catalogue d'assets
// ---------------------------------------------------------------------------

export function imagesetContents(id, hasDark) {
  const images = [{ filename: `${id}.svg`, idiom: 'universal' }];
  if (hasDark) {
    images.push({
      appearances: [{ appearance: 'luminosity', value: 'dark' }],
      filename: `${id}__dark.svg`,
      idiom: 'universal',
    });
  }
  const doc = {
    images,
    info: { author: 'xcode', version: 1 },
    properties: { 'preserves-vector-representation': true, 'template-rendering-intent': 'original' },
  };
  // Même présentation que les imagesets existants : indentation de 2, pas de
  // retour à la ligne final.
  return JSON.stringify(doc, null, 2);
}

const FOLDER_CONTENTS = JSON.stringify({ info: { author: 'xcode', version: 1 } }, null, 2);

function readIfExists(file) {
  try { return fs.readFileSync(file); } catch { return null; }
}

/** Calcule les écritures nécessaires au catalogue (sans les faire). */
export function planCatalog({ catalogDir, icons, sources, existingOnly }) {
  const ops = [];
  const notes = [];
  const want = (file, data, label) => {
    const cur = readIfExists(file);
    const buf = Buffer.isBuffer(data) ? data : Buffer.from(data, 'utf8');
    if (!cur) ops.push({ file, data: buf, label: `+ ${label}` });
    else if (!cur.equals(buf)) ops.push({ file, data: buf, label: `~ ${label}` });
  };

  if (!fs.existsSync(catalogDir)) want(path.join(catalogDir, 'Contents.json'), FOLDER_CONTENTS, 'Icons/Contents.json');

  const touched = [];
  for (const [id] of icons) {
    const dir = path.join(catalogDir, `${id}.imageset`);
    if (existingOnly && !fs.existsSync(dir)) { notes.push(`ignorée (absente du catalogue) : ${id}`); continue; }
    touched.push(id);
    const src = sources.get(id);
    const darkSrc = src.replace(/\.svg$/, '__dark.svg');
    const hasDarkSrc = fs.existsSync(darkSrc);
    const darkKept = !hasDarkSrc && fs.existsSync(path.join(dir, `${id}__dark.svg`));
    if (darkKept) notes.push(`variante sombre conservée (plus de source à côté du SVG) : ${id}`);
    const hasDark = hasDarkSrc || darkKept;
    want(path.join(dir, 'Contents.json'), imagesetContents(id, hasDark), `${id}.imageset/Contents.json`);
    want(path.join(dir, `${id}.svg`), fs.readFileSync(src), `${id}.imageset/${id}.svg`);
    if (hasDarkSrc) want(path.join(dir, `${id}__dark.svg`), fs.readFileSync(darkSrc), `${id}.imageset/${id}__dark.svg`);
  }
  return { ops, notes, touched };
}

// ---------------------------------------------------------------------------
// ArboreIcons
// ---------------------------------------------------------------------------

/** Table `private static let organic = "…"` → valeur, pour résoudre les `\(organic)`. */
function swiftAliases(src) {
  const out = {};
  for (const m of src.matchAll(/private static let (\w+)\s*=\s*"([^"]*)"/g)) out[m[1]] = m[2];
  return out;
}

/** Constantes `static let nom = "…"` de ArboreIcons, avec valeur résolue. */
export function parseConstants(src, knownAliases = {}) {
  const aliases = { ...knownAliases, ...swiftAliases(src) };
  const consts = [];
  const re = /^\s*static let (\w+)\s*=\s*"((?:[^"\\]|\\.)*)"\s*$/gm;
  for (const m of src.matchAll(re)) {
    const value = m[2].replace(/\\\((\w+)\)/g, (_, n) => aliases[n] ?? `\\(${n})`);
    consts.push({ name: m[1], raw: m[2], value });
  }
  return { aliases, consts };
}

function arboreIconsRange(src) {
  const start = src.indexOf('enum ArboreIcons');
  if (start < 0) throw new ImportError('`enum ArboreIcons` introuvable dans le fichier Swift.');
  const open = src.indexOf('{', start);
  let depth = 0;
  let k = open;
  for (; k < src.length; k++) {
    // Les commentaires de ligne peuvent contenir des accolades : on les saute.
    if (src[k] === '/' && src[k + 1] === '/') { while (k < src.length && src[k] !== '\n') k++; continue; }
    if (src[k] === '{') depth++;
    else if (src[k] === '}') { depth--; if (depth === 0) break; }
  }
  if (depth !== 0) throw new ImportError('Accolades déséquilibrées dans `enum ArboreIcons`.');
  return { start, open, close: k };
}

const pascal = (s) => s.split(/[-_]/).filter(Boolean).map((w) => w[0].toUpperCase() + w.slice(1)).join('');
const camel = (s) => { const p = pascal(s); return p[0].toLowerCase() + p.slice(1); };

/** Nom Swift dérivé de l'icône : concept + mots de l'idée (sans `idea-N-`). */
export function deriveName(icon, taken) {
  const idea = icon.i.replace(/^idea-\d+-?/, '');
  const base = camel(icon.c) + pascal(idea);
  let name = base;
  if (!/^p2b-/.test(icon.set)) name = base + pascal(icon.set.replace(/^p\d+b?-/, '').split('-').pop());
  for (let n = 2; taken.has(name); n++) name = `${base}${n}`;
  return name;
}

function literalFor(icon, aliases) {
  const a = Object.entries(aliases).find(([, v]) => v === icon.set);
  const head = a ? `\\(${a[0]})` : icon.set;
  return `${head}__${icon.c}__${icon.i}__${icon.v}`;
}

/**
 * Calcule le nouveau texte de `ArboreIcon.swift`. Seul le bloc
 * « Importées du kit » est écrit ; les constantes existantes ne bougent pas.
 */
export function planSwift({ swiftSrc, icons }) {
  const { aliases, consts } = parseConstants(swiftSrc);
  const range = arboreIconsRange(swiftSrc);
  const markIdx = swiftSrc.indexOf(BLOCK_MARK, range.open);
  const inBlock = markIdx >= 0 && markIdx < range.close;
  const head = inBlock ? swiftSrc.slice(0, markIdx) : swiftSrc.slice(0, range.close);
  const blockOld = inBlock ? swiftSrc.slice(markIdx, range.close) : '';
  const tail = swiftSrc.slice(range.close);

  const outside = parseConstants(head, aliases).consts;
  const referenced = new Set(outside.map((c) => c.value));
  const takenNames = new Set(outside.map((c) => c.name));

  // Entrées déjà dans le bloc : on les garde (le script ne supprime rien).
  const entries = new Map();
  for (const c of parseConstants(blockOld, aliases).consts) {
    if (referenced.has(c.value)) continue; // renommée à la main ailleurs
    entries.set(c.value, { name: c.name, raw: c.raw });
    takenNames.add(c.name);
  }
  const added = [];
  for (const [, icon] of [...icons].sort((a, b) => a[0].localeCompare(b[0]))) {
    const value = iconId(icon);
    if (referenced.has(value) || entries.has(value)) continue;
    const name = deriveName(icon, takenNames);
    takenNames.add(name);
    entries.set(value, { name, raw: literalFor(icon, aliases) });
    added.push(name);
  }

  let block = '';
  if (entries.size) {
    const lines = [...entries.values()]
      .sort((a, b) => a.name.localeCompare(b.name))
      .map((e) => `    static let ${e.name} = "${e.raw}"`);
    block =
      `    ${BLOCK_MARK}\n` +
      '    // Bloc géré par scripts/import-icons.mjs : pour donner un nom métier à une\n' +
      '    // icône, déplace sa constante dans le groupe qui lui correspond.\n' +
      lines.join('\n') + '\n';
  }
  let text;
  if (!block) text = swiftSrc;
  else {
    const body = head.replace(/\s*$/, '\n') + '\n' + block;
    text = body + tail;
  }
  return { text, added };
}

// ---------------------------------------------------------------------------
// Orchestration
// ---------------------------------------------------------------------------

export function run(opts) {
  const root = path.resolve(opts.root ?? DEFAULT_ROOT);
  const catalogDir = path.resolve(root, opts.catalog ?? REL_CATALOG);
  const swiftFile = path.resolve(root, opts.swift ?? REL_SWIFT);
  const presetFile = path.resolve(opts.preset);

  if (!fs.existsSync(presetFile)) throw new ImportError(`Preset introuvable : ${presetFile}`);
  let json;
  try { json = JSON.parse(fs.readFileSync(presetFile, 'utf8')); }
  catch (e) { throw new ImportError(`Preset illisible (JSON invalide) : ${e.message}`); }
  const parsed = parsePreset(json, { name: opts.name });

  // Le dossier d'export `DA-icones-v2/` à côté de `DA-icones-v2.json` porte
  // les SVG et la liste des icônes de l'app.
  const presetDir = path.join(path.dirname(presetFile), path.basename(presetFile, '.json'));
  const icons = new Map(parsed.icons);
  const csv = path.join(presetDir, 'liste-icones.csv');
  if (fs.existsSync(csv)) for (const [id, e] of iconsFromCsv(fs.readFileSync(csv, 'utf8'))) icons.set(id, e);

  const sources = [];
  if (fs.existsSync(presetDir)) sources.push({ dir: presetDir, index: indexSvgDir(presetDir) });
  const pipelineSources = [];
  for (const p of opts.pipeline ?? []) {
    const dir = path.resolve(p);
    if (!fs.existsSync(dir)) throw new ImportError(`Dossier de sortie du pipeline introuvable : ${dir}`);
    pipelineSources.push({ dir, index: indexSvgDir(dir) });
  }
  // Par défaut le SVG du kit gagne ; avec --prefer-pipeline c'est celui du
  // pipeline (recadré, avec sa variante sombre à côté) qui remplace.
  if (opts.preferPipeline) sources.unshift(...pipelineSources);
  else sources.push(...pipelineSources);

  const refreshed = new Set(); // hors preset : pas de constante générée
  // --refresh-catalog : les imagesets déjà au catalogue mais hors du preset
  // sont rafraîchis eux aussi, quand une source les fournit.
  if (opts.refreshCatalog && fs.existsSync(catalogDir)) {
    for (const e of fs.readdirSync(catalogDir).sort()) {
      if (!e.endsWith('.imageset')) continue;
      const id = e.slice(0, -'.imageset'.length);
      const parts = id.split('__');
      if (parts.length !== 4 || icons.has(id)) continue;
      if (!sources.some((s) => s.index.has(id))) continue;
      icons.set(id, { set: parts[0], c: parts[1], i: parts[2], v: parts[3] });
      refreshed.add(id);
    }
  }

  const resolved = resolveSources(icons, sources);
  const { found, ambiguous } = resolved;
  // Avec --existing-only, un SVG manquant pour une icône absente du catalogue
  // n'est pas une erreur : cette icône serait ignorée de toute façon.
  const missing = opts.existingOnly
    ? resolved.missing.filter((id) => fs.existsSync(path.join(catalogDir, `${id}.imageset`)))
    : resolved.missing;
  const errors = [];
  if (missing.length) {
    const where = sources.map((s) => s.dir).join(', ') || 'aucun dossier';
    errors.push(`${missing.length} SVG manquant(s), cherché(s) dans ${where}${opts.pipeline?.length ? '' : ' (passe le dossier de sortie du pipeline avec --pipeline)'} :`);
    for (const id of missing) errors.push(`  - ${id}.svg`);
  }
  for (const a of ambiguous) {
    errors.push(`SVG ambigu : ${a.id} existe en plusieurs versions différentes (${a.files.join(', ')})`);
  }
  if (errors.length) throw new ImportError(errors.join('\n'));

  const cat = planCatalog({ catalogDir, icons, sources: found, existingOnly: opts.existingOnly });

  const swiftSrc = fs.readFileSync(swiftFile, 'utf8');
  const swiftIcons = new Map([...icons].filter(([id]) => cat.touched.includes(id) && !refreshed.has(id)));
  const sw = planSwift({ swiftSrc, icons: swiftIcons });
  const ops = [...cat.ops];
  if (sw.text !== swiftSrc) ops.push({ file: swiftFile, data: Buffer.from(sw.text, 'utf8'), label: `~ ${path.relative(root, swiftFile)} (+${sw.added.length} constante(s) : ${sw.added.join(', ')})` });

  const outside = [...fs.existsSync(catalogDir) ? fs.readdirSync(catalogDir) : []]
    .filter((n) => n.endsWith('.imageset'))
    .map((n) => n.replace(/\.imageset$/, ''))
    .filter((id) => !icons.has(id));

  return { presetName: parsed.name, ops, notes: cat.notes, outside, count: cat.touched.length };
}

export function apply(ops) {
  for (const op of ops) {
    fs.mkdirSync(path.dirname(op.file), { recursive: true });
    fs.writeFileSync(op.file, op.data);
  }
}

function parseArgs(argv) {
  const o = { pipeline: [], check: false, existingOnly: false };
  const need = (k, v) => { if (v === undefined || v.startsWith('--')) throw new ImportError(`${k} attend une valeur.`); return v; };
  for (let k = 0; k < argv.length; k++) {
    const a = argv[k];
    if (a === '--check' || a === '--dry-run') o.check = true;
    else if (a === '--existing-only') o.existingOnly = true;
    else if (a === '--prefer-pipeline') o.preferPipeline = true;
    else if (a === '--refresh-catalog') o.refreshCatalog = true;
    else if (a === '--pipeline') o.pipeline.push(need(a, argv[++k]));
    else if (a === '--name') o.name = need(a, argv[++k]);
    else if (a === '--catalog') o.catalog = need(a, argv[++k]);
    else if (a === '--swift') o.swift = need(a, argv[++k]);
    else if (a === '--root') o.root = need(a, argv[++k]);
    else if (a === '-h' || a === '--help') o.help = true;
    else if (a.startsWith('--')) throw new ImportError(`Option inconnue : ${a}`);
    else if (!o.preset) o.preset = a;
    else throw new ImportError(`Argument en trop : ${a}`);
  }
  return o;
}

const USAGE = `Usage : node scripts/import-icons.mjs <preset.json> [options]

  --pipeline <dossier>  dossier de sortie du pipeline d'icônes (répétable) ; sert pour
                        les SVG absents du dossier d'export à côté du preset
  --name <preset>       preset à lire dans « presets » (par défaut : celui du fichier)
  --existing-only       ne met à jour que les icônes déjà présentes dans le catalogue
  --prefer-pipeline     le SVG du pipeline remplace celui du dossier d'export du kit
                        (versions recadrées, avec leur variante sombre)
  --refresh-catalog     rafraîchit aussi les imagesets du catalogue absents du preset
  --check, --dry-run    n'écrit rien ; code de sortie 1 si le catalogue ou ArboreIcons
                        différeraient
  --root, --catalog, --swift   chemins du dépôt, du catalogue et de ArboreIcon.swift

Codes de sortie : 0 rien à faire (ou écriture faite), 1 écart en mode --check,
2 erreur (preset invalide, SVG manquant, …).`;

function main() {
  let o;
  try {
    o = parseArgs(process.argv.slice(2));
    if (o.help) { console.log(USAGE); return 0; }
    if (!o.preset) throw new ImportError(`Preset manquant.\n${USAGE}`);
    const r = run(o);
    console.log(`Preset « ${r.presetName} » : ${r.count} icône(s) examinée(s).`);
    for (const n of r.notes) console.log(`  note : ${n}`);
    if (r.outside.length) console.log(`  info : ${r.outside.length} imageset(s) du catalogue hors du preset, laissés tels quels.`);
    if (!r.ops.length) { console.log('Catalogue et ArboreIcons à jour.'); return 0; }
    for (const op of r.ops) console.log(`  ${op.label}`);
    if (o.check) { console.log(`${r.ops.length} écart(s) : relance sans --check pour les appliquer.`); return 1; }
    apply(r.ops);
    console.log(`${r.ops.length} fichier(s) écrit(s).`);
    return 0;
  } catch (e) {
    if (!(e instanceof ImportError)) throw e;
    console.error(`Erreur : ${e.message}`);
    return 2;
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) {
  process.exitCode = main();
}
