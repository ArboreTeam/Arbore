// Capture des « téléphones » du UI Kit pour scripts/verify-display.sh.
//
// Ouvre <kit>/index.html#ecrans dans Chromium (Playwright), en thème clair puis
// sombre, et photographie le premier téléphone de chaque `section.screen`.
// Les écrans ne sont PAS codés ici : ils sont lus dans la page, avec leur
// identifiant et leur titre, et consignés dans `ecrans.json`. Un kit qui
// ajoute, retire ou renomme un écran est donc suivi sans toucher à ce fichier.
//
// Usage : node kit.cjs <dossier du kit> <dossier de sortie>
// Playwright est résolu par NODE_PATH : il n'est jamais installé dans le dépôt.

const fs = require("fs");
const path = require("path");
const { pathToFileURL } = require("url");
const { chromium } = require("playwright");

// Le Chromium attendu par cette version de Playwright peut manquer alors
// qu'un autre, voisin, est déjà dans le cache de la machine : on s'en sert
// plutôt que d'en télécharger un second. ARBORE_VERIFY_CHROMIUM force un binaire.
async function lancer() {
  if (process.env.ARBORE_VERIFY_CHROMIUM) {
    return chromium.launch({ executablePath: process.env.ARBORE_VERIFY_CHROMIUM });
  }
  try {
    return await chromium.launch();
  } catch (erreur) {
    const cache = process.env.PLAYWRIGHT_BROWSERS_PATH || path.join(require("os").homedir(), "Library", "Caches", "ms-playwright");
    const candidats = [];
    if (fs.existsSync(cache)) {
      for (const dossier of fs.readdirSync(cache).sort().reverse()) {
        if (!dossier.startsWith("chromium")) continue;
        for (const relatif of [
          "chrome-headless-shell-mac-arm64/chrome-headless-shell",
          "chrome-headless-shell-mac-x64/chrome-headless-shell",
          "chrome-headless-shell-mac/chrome-headless-shell",
        ]) {
          const binaire = path.join(cache, dossier, relatif);
          if (fs.existsSync(binaire)) candidats.push(binaire);
        }
      }
    }
    if (!candidats.length) throw erreur;
    console.error(`Chromium attendu absent, emploi de ${candidats[0]}`);
    return chromium.launch({ executablePath: candidats[0] });
  }
}

async function main() {
  const [kit, sortie] = process.argv.slice(2);
  if (!kit || !sortie) {
    console.error("usage : node kit.cjs <dossier du kit> <dossier de sortie>");
    process.exit(2);
  }
  const page_html = path.join(kit, "index.html");
  if (!fs.existsSync(page_html)) {
    console.error(`kit introuvable : ${page_html}`);
    process.exit(2);
  }

  const navigateur = await lancer();
  const ecrans = new Map();
  let version = "";

  for (const theme of ["clair", "sombre"]) {
    const contexte = await navigateur.newContext({
      viewport: { width: 1500, height: 1100 },
      deviceScaleFactor: 2,
      colorScheme: theme === "sombre" ? "dark" : "light",
    });
    const page = await contexte.newPage();
    await page.goto(pathToFileURL(page_html).href + "#ecrans", { waitUntil: "networkidle" });
    // Le kit mémorise un thème forcé ; on l'impose plutôt que d'en dépendre.
    await page.evaluate((t) => document.documentElement.setAttribute("data-theme", t), theme === "sombre" ? "dark" : "light");
    await page.waitForTimeout(900);
    await page.evaluate(() => document.fonts && document.fonts.ready);

    if (!version) {
      version = await page.evaluate(() => {
        const texte = document.body.innerText || "";
        const trouve = texte.match(/v0\.\d+/g);
        return trouve ? trouve.sort((a, b) => parseFloat(b.slice(1)) - parseFloat(a.slice(1)))[0] : "";
      });
    }

    const sections = await page.$$("section.screen");
    fs.mkdirSync(path.join(sortie, theme), { recursive: true });
    for (const section of sections) {
      const fiche = await section.evaluate((s) => {
        const h3 = s.querySelector("h3");
        let titre = "";
        if (h3) {
          const copie = h3.cloneNode(true);
          copie.querySelectorAll(".status, .src").forEach((e) => e.remove());
          titre = copie.textContent.trim().replace(/\s+/g, " ");
        }
        const icones = Array.from(s.querySelectorAll("[data-icid]")).map((e) => e.getAttribute("data-icid"));
        return { id: s.id, titre, icones, telephones: s.querySelectorAll(".phone").length };
      });
      if (!fiche.id) continue;
      const telephone = await section.$(".phone");
      if (!telephone) continue;
      await telephone.scrollIntoViewIfNeeded();
      const fichier = path.join(theme, `${fiche.id}.png`);
      await telephone.screenshot({ path: path.join(sortie, fichier) });
      const entree = ecrans.get(fiche.id) || { ...fiche, images: {} };
      entree.images[theme] = fichier;
      ecrans.set(fiche.id, entree);
    }
    await contexte.close();
  }

  await navigateur.close();
  fs.writeFileSync(
    path.join(sortie, "ecrans.json"),
    JSON.stringify({ kit: path.resolve(kit), version, ecrans: Array.from(ecrans.values()) }, null, 2)
  );
  console.log(`kit ${version || "(version non lue)"} : ${ecrans.size} écrans capturés en clair et en sombre`);
}

main().catch((erreur) => {
  console.error(erreur);
  process.exit(1);
});
