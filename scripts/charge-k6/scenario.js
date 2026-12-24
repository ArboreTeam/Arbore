// scenario.js — test de charge k6 du back Arbore, en LOCAL uniquement.
//
// Cible : un back lancé sur 127.0.0.1 avec un Mongo jetable (voir README.md).
// La garde ci-dessous refuse toute autre adresse : ce script ne peut pas viser
// la production, le dev ou un service tiers, même par erreur de variable.
//
// Trois routes :
//   A. GET /health          — socle : Gin + réseau, sans base ni limiteur
//   B. GET /plants?lang=fr  — catalogue : clé API, auth, limiteur, lecture Mongo de 123 documents
//   C. GET /gardens         — liste des jardins de l'utilisateur : lecture Mongo filtrée et triée
//
// B et C partagent le limiteur de l'API authentifiée (120 requêtes/min PAR
// utilisateur, codé en dur). En local, l'auth Firebase est désactivée et TOUTES
// les requêtes portent le même uid : B + C ne peuvent donc pas dépasser
// 120/min sans recevoir des 429. Le scénario en tient compte :
//   - « latence » : B et C sous la limite (108/min au total), on mesure la latence ;
//   - « limite » : une rafale au-delà, on vérifie que le limiteur tient sous
//     concurrence (pas plus de 120 réponses 200 par minute, des 429 propres et rapides).

import http from "k6/http";
import { check } from "k6";
import { Counter, Trend } from "k6/metrics";

const BASE = __ENV.BASE_URL || "http://127.0.0.1:18080";
const API_KEY = __ENV.API_KEY || "cle-locale-k6"; // clé jetable du back local, pas un secret

// Garde : uniquement la boucle locale.
if (!/^http:\/\/(127\.0\.0\.1|localhost)(:\d+)?$/.test(BASE)) {
  throw new Error(`Refus : BASE_URL doit être http://127.0.0.1:<port>, reçu ${BASE}`);
}

const params = {
  headers: {
    "X-API-Key": API_KEY,
    // Le back local tourne sans Firebase : n'importe quel jeton est accepté
    // (mode « dev only », refusé en release). On en envoie un pour suivre le vrai chemin.
    Authorization: "Bearer jeton-local-k6",
  },
  timeout: "10s",
};

const refus429 = new Counter("reponses_429");
const latence429 = new Trend("latence_429", true);

export const options = {
  discardResponseBodies: false,
  scenarios: {
    // A — montée en charge sur /health, jusqu'à 300 requêtes/s.
    socle: {
      executor: "ramping-arrival-rate",
      exec: "sante",
      startRate: 10,
      timeUnit: "1s",
      preAllocatedVUs: 50,
      maxVUs: 300,
      stages: [
        { duration: "1m", target: 100 },
        { duration: "2m", target: 300 },
        { duration: "1m", target: 300 },
        { duration: "30s", target: 0 },
      ],
    },
    // B — catalogue, sous la limite : 72 requêtes/min.
    catalogue: {
      executor: "constant-arrival-rate",
      exec: "catalogue",
      rate: 72,
      timeUnit: "1m",
      duration: "5m",
      preAllocatedVUs: 5,
      startTime: "0s",
    },
    // C — jardins, sous la limite : 36 requêtes/min (B + C = 108/min < 120).
    jardins: {
      executor: "constant-arrival-rate",
      exec: "jardins",
      rate: 36,
      timeUnit: "1m",
      duration: "5m",
      preAllocatedVUs: 5,
      startTime: "0s",
    },
    // Limite — après B et C, une minute à 5 requêtes/s (300/min) sur le catalogue,
    // en attendant que la fenêtre précédente soit passée.
    limite: {
      executor: "constant-arrival-rate",
      exec: "rafale",
      rate: 5,
      timeUnit: "1s",
      duration: "1m",
      preAllocatedVUs: 20,
      startTime: "6m30s",
    },
  },
  thresholds: {
    // Socle
    "http_req_duration{scenario:socle}": ["p(95)<50", "p(99)<150"],
    "http_req_failed{scenario:socle}": ["rate<0.001"],
    // Catalogue et jardins, sous la limite : aucune erreur, latence bornée
    "http_req_duration{scenario:catalogue}": ["p(95)<250"],
    "http_req_duration{scenario:jardins}": ["p(95)<150"],
    "http_req_failed{scenario:catalogue}": ["rate==0"],
    "http_req_failed{scenario:jardins}": ["rate==0"],
    // Rafale : les refus doivent rester rapides
    latence_429: ["p(95)<20"],
  },
};

export function sante() {
  const r = http.get(`${BASE}/health`, { tags: { route: "health" } });
  check(r, { "health 200": (x) => x.status === 200 });
}

export function catalogue() {
  const r = http.get(`${BASE}/plants?lang=fr`, Object.assign({ tags: { route: "plants" } }, params));
  check(r, {
    "plants 200": (x) => x.status === 200,
    "plants : 123 entrées": (x) => {
      try {
        const corps = x.json();
        const liste = Array.isArray(corps) ? corps : corps.plants || corps.data || [];
        return liste.length === 123;
      } catch (_) {
        return false;
      }
    },
  });
}

export function jardins() {
  const r = http.get(`${BASE}/gardens`, Object.assign({ tags: { route: "gardens" } }, params));
  check(r, { "gardens 200": (x) => x.status === 200 });
}

export function rafale() {
  const r = http.get(`${BASE}/plants?lang=fr`, Object.assign({ tags: { route: "plants-rafale" } }, params));
  if (r.status === 429) {
    refus429.add(1);
    latence429.add(r.timings.duration);
  }
  check(r, { "rafale : 200 ou 429 seulement": (x) => x.status === 200 || x.status === 429 });
}

// Résumé lisible : on attend ~120 réponses 200 et ~180 refus 429 dans la minute de rafale.
export function handleSummary(data) {
  const n429 = data.metrics.reponses_429 ? data.metrics.reponses_429.values.count : 0;
  const lignes = [
    `refus 429 pendant la rafale : ${n429} (attendu : environ 180 sur 300)`,
    `p95 /health : ${data.metrics["http_req_duration{scenario:socle}"]?.values["p(95)"]?.toFixed(1)} ms`,
  ];
  return {
    stdout: lignes.join("\n") + "\n",
    "resultat-k6.json": JSON.stringify(data, null, 2),
  };
}
