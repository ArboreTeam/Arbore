// seed.js — données synthétiques pour le test de charge LOCAL.
// À lancer avec mongosh sur le Mongo jetable du test, jamais sur Atlas :
//   mongosh "mongodb://127.0.0.1:27017/arbore_k6" seed.js
// Aucun vrai nom d'utilisateur ni vraie donnée : tout est généré.

const uriConnexion = String(db.getMongo()._uri || "");
if (!/^mongodb:\/\/(127\.0\.0\.1|localhost)(:\d+)?\//.test(uriConnexion)) {
  throw new Error("Refus : ce script ne s'exécute que sur le Mongo local (127.0.0.1).");
}
if (db.getName() !== "arbore_k6") {
  throw new Error("Refus : base attendue arbore_k6, reçu " + db.getName());
}

db.plants.drop();
db.gardens.drop();

// Catalogue : 123 plantes, la taille réelle du catalogue de production.
const types = ["intérieur", "extérieur", "aromatique", "succulente", "arbuste"];
const plantes = [];
for (let i = 1; i <= 123; i++) {
  const nom = "Plante de test " + String(i).padStart(3, "0");
  plantes.push({
    name: nom,
    type: types[i % types.length],
    imageURLs: [],
    description: "Description synthétique de " + nom + ". ".repeat(1) + "x".repeat(400),
    modelURL: "",
    translations: {
      fr: { name: nom, description: "Description synthétique (fr) " + "x".repeat(400) },
      en: { name: "Test plant " + i, description: "Synthetic description (en) " + "x".repeat(400) },
    },
    generated: false,
    updatedAt: new Date(),
  });
}
db.plants.insertMany(plantes);

// Jardins : 20 jardins pour l'uid fixe du mode « auth désactivée » du back local.
const jardins = [];
for (let i = 1; i <= 20; i++) {
  jardins.push({
    uid: "unauthenticated",
    name: "Jardin de test " + i,
    wizard: {},
    createdAt: new Date(),
    updatedAt: new Date(Date.now() - i * 60000),
  });
}
db.gardens.insertMany(jardins);

print("plants=" + db.plants.countDocuments() + " gardens=" + db.gardens.countDocuments());
