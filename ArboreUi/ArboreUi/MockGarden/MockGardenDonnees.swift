#if DEBUG
import Foundation

// Données du jardin factice (`-mockGarden`).
//
// Tout ce fichier est compilé en DEBUG seulement : aucune de ces chaînes
// n'existe dans un binaire Release. Les fiches sont complètes en français et
// en anglais ; l'espagnol et l'allemand retombent sur l'anglais par le repli
// ordinaire de l'app (`translation(for:)`), ce qui est aussi le comportement
// d'une vraie fiche partiellement traduite.
//
// Les valeurs botaniques sont plausibles mais ne sont PAS sourcées : chaque
// preuve porte « Jardin factice » comme source, pour qu'une capture d'écran ne
// puisse pas passer pour une fiche du catalogue réel.

extension MockGarden {

    // MARK: - Identité

    static let idJardin = "mockgarden0000000000000001"
    static let uid = "mock-uid-jardin-factice"
    static let prenom = "Camille"
    static let nom = "Martin"
    static let nomJardin = "Mon balcon"

    /// Hôte des ressources factices (vignettes). Le domaine `.invalid` est
    /// réservé (RFC 2606) : même sans interception, il ne résout nulle part.
    static let hoteRessources = "mock.arbore.invalid"

    /// Rectangle de 2,207 m × 0,743 m : 1,64 m² de surface et 5,90 m de
    /// périmètre, les mesures du jardin de référence.
    static let surface: Float = 1.64
    static let perimetre: Float = 5.90
    static let contour: [[Float]] = [
        [-1.1035, 0, -0.3715],
        [1.1035, 0, -0.3715],
        [1.1035, 0, 0.3715],
        [-1.1035, 0, 0.3715]
    ]

    // MARK: - Plantes

    struct FicheFactice {
        let id: String
        let nom: String
        let typeFR: String
        /// Position sur le plan, en mètres, dans le repère du contour.
        let x: Float
        let z: Float
        /// Teinte de la vignette générée, pour distinguer les quatre cartes.
        let teinte: (r: Double, g: Double, b: Double)
        let hauteurCm: (Double, Double)
        /// `nil` : largeur adulte inconnue, le plan dessine alors un cercle
        /// estimé d'après la catégorie de taille (le basilic).
        let largeurCm: (Double, Double)?
        let soleilHeures: (Double, Double)
        let arrosageJours: (Double, Double)
        let temperatureMin: Double
        let toxiciteAnimaux: String
        let toxiciteEnfants: String
        let detailToxicite: String
        let fleurit: Bool
        let facile: Bool
        let natures: [String]
        let usages: [String]
        let couleurs: [String]
        let fr: [String: Any]
        let en: [String: Any]
    }

    private static func texte(
        description: String, type: String,
        lumiere: String, duree: String, orientation: String, distance: String,
        pieces: [String], astucesSoleil: [String],
        frequence: String, quantite: String, methode: String, humidite: String,
        manque: String, exces: String, eau: String,
        substrat: String, drainage: String, pot: String, rempotage: String, signesRempotage: String,
        problemes: [String], symptomes: [String], parasites: [String], traitements: [String], prevention: [String],
        croissance: String, floraison: String, repos: String, engrais: String, taille: String,
        difficulte: String, hebdo: [String], mensuel: [String], annuel: [String], astuces: [String]
    ) -> [String: Any] {
        [
            "description": description,
            "plantType": type,
            "sun": [
                "lightType": lumiere, "durationPerDay": duree, "orientation": orientation,
                "windowDistance": distance, "recommendedRooms": pieces, "tips": astucesSoleil
            ],
            "water": [
                "frequency": frequence, "amount": quantite, "method": methode, "humidity": humidite,
                "signsLack": manque, "signsExcess": exces, "recommendedWater": eau
            ],
            "soilAndPot": [
                "substrate": substrat, "drainage": drainage, "potSize": pot,
                "repotFrequency": rempotage, "repotSigns": signesRempotage
            ],
            "health": [
                "commonProblems": problemes, "symptomsAndCauses": symptomes, "pests": parasites,
                "treatments": traitements, "prevention": prevention
            ],
            "lifeCycle": [
                "growth": croissance, "flowering": floraison, "dormancy": repos,
                "fertilizer": engrais, "pruning": taille
            ],
            "care": [
                "difficulty": difficulte, "weekly": hebdo, "monthly": mensuel,
                "yearly": annuel, "extraTips": astuces
            ]
        ]
    }

    static let fiches: [FicheFactice] = [
        FicheFactice(
            id: "mockplante00000000000001", nom: "Lavande vraie",
            typeFR: "Arbuste aromatique",
            x: -0.80, z: -0.10, teinte: (0.62, 0.55, 0.82),
            hauteurCm: (40, 60), largeurCm: (40, 60), soleilHeures: (6, 10), arrosageJours: (7, 14),
            temperatureMin: -15, toxiciteAnimaux: "toxic", toxiciteEnfants: "safe",
            detailToxicite: "Le linalol de la lavande peut provoquer des troubles digestifs chez le chat et le chien.",
            fleurit: true, facile: true,
            natures: ["shrub", "aromaticEdible"], usages: ["addColor", "attractPollinators", "edibleAromatic"],
            couleurs: ["purple", "silver"],
            fr: texte(
                description: "La lavande vraie forme un coussin gris-vert coiffé d'épis violets très parfumés de juin à août. Rustique et sobre, elle aime le plein soleil et les sols qui sèchent vite : c'est la plante de balcon la plus simple à réussir.",
                type: "Arbuste aromatique",
                lumiere: "Plein soleil", duree: "6 à 10 heures de soleil direct par jour",
                orientation: "Sud, est ou ouest", distance: "Au bord du balcon, sans ombre portée",
                pieces: ["Balcon", "Terrasse", "Rebord de fenêtre ensoleillé"],
                astucesSoleil: ["Tourne le pot d'un quart de tour chaque mois pour un port régulier.", "Écarte-la d'un mur blanc en été : la chaleur réfléchie brûle le feuillage."],
                frequence: "Tous les 7 à 14 jours en été, presque jamais en hiver",
                quantite: "Environ 30 cl pour un pot de 25 cm",
                methode: "Arrose au pied, le matin, sans mouiller le feuillage",
                humidite: "Air sec bien toléré",
                manque: "Tiges molles et épis qui penchent en fin de journée",
                exces: "Feuilles qui jaunissent par la base, tiges noircies au collet",
                eau: "Eau du robinet, même calcaire",
                substrat: "Terreau léger mélangé à un tiers de sable ou de gravier",
                drainage: "Indispensable : billes d'argile au fond et pot percé",
                pot: "25 à 30 cm de diamètre, en terre cuite de préférence",
                rempotage: "Tous les 2 à 3 ans, au printemps",
                signesRempotage: "Racines qui sortent du pot, terre qui sèche en une journée",
                problemes: ["Pourriture du collet après un excès d'eau", "Bois dégarni faute de taille", "Floraison faible à mi-ombre"],
                symptomes: ["Base des tiges brune et molle : terre gorgée d'eau", "Touffe creuse au centre : taille trop tardive ou absente"],
                parasites: ["Cicadelles écumeuses au printemps", "Chrysomèle du romarin, rare en pot"],
                traitements: ["Retire les amas d'écume au jet d'eau", "Ramasse les chrysomèles à la main le matin"],
                prevention: ["Laisse sécher la terre entre deux arrosages", "Taille chaque année après la floraison", "Aère la touffe en retirant les tiges sèches"],
                croissance: "D'avril à septembre, avec une pousse marquée en mai",
                floraison: "De juin à août, épis violets très mellifères",
                repos: "De novembre à février : presque aucun arrosage",
                engrais: "Une poignée de compost mûr en mars, rien de plus",
                taille: "Rabats d'un tiers après la floraison, sans jamais couper dans le vieux bois",
                difficulte: "Facile",
                hebdo: ["Vérifie la terre au doigt avant d'arroser", "Retire les épis fanés"],
                mensuel: ["Tourne le pot d'un quart de tour", "Contrôle le trou de drainage"],
                annuel: ["Taille après la floraison", "Rempote ou surface le pot au printemps"],
                astuces: ["Fais sécher quelques épis tête en bas pour parfumer le linge.", "Associe-la au romarin : mêmes besoins, même pot possible."]
            ),
            en: texte(
                description: "True lavender forms a grey-green cushion topped with fragrant purple spikes from June to August. Hardy and undemanding, it loves full sun and fast-drying soil: the easiest balcony plant to succeed with.",
                type: "Aromatic shrub",
                lumiere: "Full sun", duree: "6 to 10 hours of direct sun per day",
                orientation: "South, east or west", distance: "At the edge of the balcony, with no cast shade",
                pieces: ["Balcony", "Terrace", "Sunny windowsill"],
                astucesSoleil: ["Turn the pot a quarter turn each month for an even shape.", "Keep it away from a white wall in summer: reflected heat scorches the foliage."],
                frequence: "Every 7 to 14 days in summer, almost never in winter",
                quantite: "About 30 cl for a 25 cm pot",
                methode: "Water at the base, in the morning, without wetting the foliage",
                humidite: "Tolerates dry air well",
                manque: "Limp stems and spikes drooping late in the day",
                exces: "Leaves yellowing from the base, stems blackened at the collar",
                eau: "Tap water, even hard",
                substrat: "Light potting mix with one third sand or gravel",
                drainage: "Essential: clay pebbles at the bottom and a pot with holes",
                pot: "25 to 30 cm in diameter, terracotta preferred",
                rempotage: "Every 2 to 3 years, in spring",
                signesRempotage: "Roots coming out of the pot, soil drying within a day",
                problemes: ["Collar rot after overwatering", "Bare wood for lack of pruning", "Weak flowering in part shade"],
                symptomes: ["Brown, soft stem base: waterlogged soil", "Hollow centre: pruning too late or skipped"],
                parasites: ["Froghoppers in spring", "Rosemary beetle, rare in pots"],
                traitements: ["Rinse off the foam with a jet of water", "Pick the beetles by hand in the morning"],
                prevention: ["Let the soil dry between waterings", "Prune every year after flowering", "Thin the clump by removing dry stems"],
                croissance: "From April to September, with a strong flush in May",
                floraison: "From June to August, purple spikes loved by bees",
                repos: "From November to February: almost no watering",
                engrais: "A handful of mature compost in March, nothing more",
                taille: "Cut back by a third after flowering, never into old wood",
                difficulte: "Easy",
                hebdo: ["Check the soil with a finger before watering", "Remove faded spikes"],
                mensuel: ["Turn the pot a quarter turn", "Check the drainage hole"],
                annuel: ["Prune after flowering", "Repot or top-dress in spring"],
                astuces: ["Dry a few spikes upside down to scent the linen.", "Pair it with rosemary: same needs, same pot possible."]
            )
        ),
        FicheFactice(
            id: "mockplante00000000000002", nom: "Romarin",
            typeFR: "Arbuste aromatique",
            x: -0.25, z: 0.12, teinte: (0.45, 0.66, 0.52),
            hauteurCm: (60, 120), largeurCm: (50, 90), soleilHeures: (6, 10), arrosageJours: (7, 10),
            temperatureMin: -10, toxiciteAnimaux: "safe", toxiciteEnfants: "safe",
            detailToxicite: "Aucune toxicité connue pour le chat, le chien ou l'enfant aux quantités d'un usage culinaire.",
            fleurit: true, facile: true,
            natures: ["shrub", "aromaticEdible"], usages: ["edibleAromatic", "attractPollinators", "addVolume"],
            couleurs: ["blue", "green"],
            fr: texte(
                description: "Le romarin est un arbuste persistant aux aiguilles vert sombre, très aromatiques, qui se couvre de petites fleurs bleues dès la fin de l'hiver. Il supporte la sécheresse et se récolte toute l'année.",
                type: "Arbuste aromatique",
                lumiere: "Plein soleil", duree: "Au moins 6 heures de soleil direct par jour",
                orientation: "Sud ou est", distance: "À l'endroit le plus lumineux du balcon",
                pieces: ["Balcon", "Terrasse", "Cuisine très lumineuse"],
                astucesSoleil: ["Rentre-le près d'une fenêtre si le gel dépasse -10 °C.", "Un coin abrité du vent d'est prolonge la floraison."],
                frequence: "Tous les 7 à 10 jours en été, tous les mois en hiver",
                quantite: "Environ 40 cl pour un pot de 30 cm",
                methode: "Arrose copieusement puis laisse sécher sur 3 cm",
                humidite: "Préfère un air sec et bien ventilé",
                manque: "Aiguilles qui se recroquevillent et tombent du bas des tiges",
                exces: "Pointes brunes et odeur de terre humide persistante",
                eau: "Eau du robinet",
                substrat: "Terreau pour plantes méditerranéennes, bien sableux",
                drainage: "Très important : couche drainante de 3 cm",
                pot: "30 cm de diamètre et autant de profondeur",
                rempotage: "Tous les 2 ans, en mars",
                signesRempotage: "Croissance qui ralentit, eau qui traverse le pot sans être retenue",
                problemes: ["Oïdium par temps humide", "Dessèchement brutal après un oubli d'arrosage en été", "Racines asphyxiées en soucoupe pleine"],
                symptomes: ["Feutrage blanc sur les aiguilles : air stagnant et humidité", "Rameaux entiers bruns : motte restée sèche trop longtemps"],
                parasites: ["Chrysomèle du romarin", "Araignées rouges par forte chaleur"],
                traitements: ["Coupe les rameaux atteints et aère la touffe", "Douche le feuillage le soir en cas d'araignées rouges"],
                prevention: ["Vide la soucoupe après chaque arrosage", "Espace les pots pour laisser circuler l'air", "Taille légèrement après la floraison"],
                croissance: "De mars à octobre",
                floraison: "De février à mai, parfois une remontée en automne",
                repos: "De décembre à janvier : croissance très lente",
                engrais: "Engrais organique dilué une fois par mois d'avril à juillet",
                taille: "Pince les extrémités toute l'année en récoltant, taille de forme en juin",
                difficulte: "Facile",
                hebdo: ["Récolte quelques brins pour ramifier la plante", "Vérifie la soucoupe"],
                mensuel: ["Apporte de l'engrais dilué en saison", "Inspecte le revers des rameaux"],
                annuel: ["Taille de forme après la floraison", "Rempote au printemps si besoin"],
                astuces: ["Les jeunes pousses sont les plus parfumées.", "Une bouture de 10 cm s'enracine dans un verre d'eau en trois semaines."]
            ),
            en: texte(
                description: "Rosemary is an evergreen shrub with dark green, highly aromatic needles, covered in small blue flowers from late winter. It withstands drought and can be harvested all year round.",
                type: "Aromatic shrub",
                lumiere: "Full sun", duree: "At least 6 hours of direct sun per day",
                orientation: "South or east", distance: "In the brightest spot on the balcony",
                pieces: ["Balcony", "Terrace", "Very bright kitchen"],
                astucesSoleil: ["Bring it near a window if frost goes below -10 °C.", "A corner sheltered from east wind extends flowering."],
                frequence: "Every 7 to 10 days in summer, monthly in winter",
                quantite: "About 40 cl for a 30 cm pot",
                methode: "Water generously, then let the top 3 cm dry out",
                humidite: "Prefers dry, well-ventilated air",
                manque: "Needles curling and dropping from the base of the stems",
                exces: "Brown tips and a lingering smell of damp soil",
                eau: "Tap water",
                substrat: "Sandy potting mix for Mediterranean plants",
                drainage: "Very important: a 3 cm drainage layer",
                pot: "30 cm in diameter and just as deep",
                rempotage: "Every 2 years, in March",
                signesRempotage: "Slower growth, water running straight through the pot",
                problemes: ["Powdery mildew in damp weather", "Sudden drying after a missed watering in summer", "Suffocated roots in a full saucer"],
                symptomes: ["White felt on needles: stagnant air and humidity", "Whole brown branches: root ball left dry for too long"],
                parasites: ["Rosemary beetle", "Red spider mites in hot weather"],
                traitements: ["Cut out affected branches and thin the plant", "Shower the foliage in the evening against spider mites"],
                prevention: ["Empty the saucer after each watering", "Space out the pots so air can circulate", "Prune lightly after flowering"],
                croissance: "From March to October",
                floraison: "From February to May, sometimes again in autumn",
                repos: "From December to January: very slow growth",
                engrais: "Diluted organic feed once a month from April to July",
                taille: "Pinch tips all year when harvesting, shape in June",
                difficulte: "Easy",
                hebdo: ["Harvest a few sprigs to encourage branching", "Check the saucer"],
                mensuel: ["Feed with diluted fertiliser in season", "Inspect the underside of the branches"],
                annuel: ["Shape after flowering", "Repot in spring if needed"],
                astuces: ["Young shoots are the most fragrant.", "A 10 cm cutting roots in a glass of water within three weeks."]
            )
        ),
        FicheFactice(
            id: "mockplante00000000000003", nom: "Géranium-lierre",
            typeFR: "Vivace retombante",
            x: 0.35, z: -0.14, teinte: (0.90, 0.52, 0.56),
            hauteurCm: (20, 30), largeurCm: (60, 150), soleilHeures: (4, 8), arrosageJours: (2, 4),
            temperatureMin: 2, toxiciteAnimaux: "toxic", toxiciteEnfants: "irritant",
            detailToxicite: "Le géraniol et le linalol sont toxiques pour le chat et le chien ; la sève peut irriter la peau d'un enfant.",
            fleurit: true, facile: false,
            natures: ["floweringPlant", "perennial"], usages: ["addColor", "createCascade"],
            couleurs: ["pink", "red"],
            fr: texte(
                description: "Le géranium-lierre déroule de longues tiges souples couvertes de fleurs roses de mai aux gelées. Installé en jardinière sur la rambarde, il habille le balcon d'une cascade continue, à condition d'être arrosé et nourri régulièrement.",
                type: "Vivace retombante",
                lumiere: "Soleil ou mi-ombre lumineuse", duree: "4 à 8 heures de soleil par jour",
                orientation: "Est ou sud-est", distance: "Sur la rambarde, côté lumière",
                pieces: ["Balcon", "Rebord de fenêtre", "Véranda claire"],
                astucesSoleil: ["Le soleil du matin d'une exposition est lui convient parfaitement.", "En plein sud, ombre-le aux heures les plus chaudes de juillet."],
                frequence: "Tous les 2 à 4 jours en été, tous les 10 jours en hiver",
                quantite: "Environ 50 cl par jardinière de 60 cm",
                methode: "Arrose au pied, jamais sur les fleurs",
                humidite: "Air sec bien toléré, feuillage à garder au sec",
                manque: "Feuilles du bas qui jaunissent puis rougissent, boutons qui avortent",
                exces: "Œdème : petites pustules liégeuses sous les feuilles",
                eau: "Eau du robinet à température ambiante",
                substrat: "Terreau géranium riche, allégé de perlite",
                drainage: "Jardinière percée avec couche de billes d'argile",
                pot: "Jardinière de 60 cm pour trois plants",
                rempotage: "Chaque printemps, en renouvelant tout le terreau",
                signesRempotage: "Floraison qui s'essouffle, racines en chignon",
                problemes: ["Rouille du pélargonium", "Pourriture grise sur les fleurs fanées", "Tiges qui filent faute de lumière"],
                symptomes: ["Pustules brunes en cercle sous les feuilles : rouille", "Feutrage gris sur les fleurs : humidité stagnante"],
                parasites: ["Brun du pélargonium (petit papillon)", "Pucerons sur les jeunes pousses", "Aleurodes"],
                traitements: ["Coupe les tiges percées par la chenille et jette-les", "Pulvérise du savon noir dilué contre pucerons et aleurodes", "Retire les feuilles rouillées dès leur apparition"],
                prevention: ["Retire les fleurs fanées chaque semaine", "Arrose le matin pour que le feuillage sèche vite", "Hiverne les plants à l'abri du gel, au sec"],
                croissance: "De mars à octobre, très rapide en été",
                floraison: "De mai aux premières gelées",
                repos: "De novembre à février, hors gel et presque au sec",
                engrais: "Engrais liquide géranium tous les 10 jours de mai à septembre",
                taille: "Rabats de moitié en mars, pince les tiges trop longues en été",
                difficulte: "Intermédiaire",
                hebdo: ["Retire les fleurs fanées", "Arrose dès que la surface est sèche", "Apporte de l'engrais une semaine sur deux"],
                mensuel: ["Inspecte le revers des feuilles", "Pince les tiges qui filent"],
                annuel: ["Rabats et rempote en mars", "Rentre les plants avant les gelées"],
                astuces: ["Trois plants par jardinière de 60 cm suffisent à la remplir.", "Une bouture de tige prise en août donne un plant fleuri l'été suivant."]
            ),
            en: texte(
                description: "Ivy geranium unrolls long supple stems covered in pink flowers from May until the frosts. Planted in a railing box, it dresses the balcony in a continuous cascade, provided it is watered and fed regularly.",
                type: "Trailing perennial",
                lumiere: "Sun or bright part shade", duree: "4 to 8 hours of sun per day",
                orientation: "East or south-east", distance: "On the railing, on the bright side",
                pieces: ["Balcony", "Windowsill", "Bright conservatory"],
                astucesSoleil: ["Morning sun from an east aspect suits it perfectly.", "Facing due south, shade it during the hottest hours of July."],
                frequence: "Every 2 to 4 days in summer, every 10 days in winter",
                quantite: "About 50 cl per 60 cm planter",
                methode: "Water at the base, never on the flowers",
                humidite: "Tolerates dry air, keep the foliage dry",
                manque: "Lower leaves turning yellow then red, buds aborting",
                exces: "Oedema: small corky blisters under the leaves",
                eau: "Tap water at room temperature",
                substrat: "Rich geranium compost lightened with perlite",
                drainage: "Planter with holes and a layer of clay pebbles",
                pot: "A 60 cm planter for three plants",
                rempotage: "Every spring, replacing all the compost",
                signesRempotage: "Flowering running out of steam, roots circling",
                problemes: ["Pelargonium rust", "Grey mould on faded flowers", "Leggy stems for lack of light"],
                symptomes: ["Brown pustules in rings under leaves: rust", "Grey felt on flowers: stagnant humidity"],
                parasites: ["Geranium bronze (small butterfly)", "Aphids on young shoots", "Whiteflies"],
                traitements: ["Cut out stems bored by the caterpillar and discard them", "Spray diluted soft soap against aphids and whiteflies", "Remove rusted leaves as soon as they appear"],
                prevention: ["Deadhead every week", "Water in the morning so the foliage dries quickly", "Overwinter the plants frost-free and dry"],
                croissance: "From March to October, very fast in summer",
                floraison: "From May to the first frosts",
                repos: "From November to February, frost-free and almost dry",
                engrais: "Liquid geranium feed every 10 days from May to September",
                taille: "Cut back by half in March, pinch overlong stems in summer",
                difficulte: "Intermediate",
                hebdo: ["Deadhead", "Water as soon as the surface is dry", "Feed every other week"],
                mensuel: ["Inspect the underside of the leaves", "Pinch leggy stems"],
                annuel: ["Cut back and repot in March", "Bring the plants in before the frosts"],
                astuces: ["Three plants fill a 60 cm planter.", "A stem cutting taken in August gives a flowering plant the next summer."]
            )
        ),
        FicheFactice(
            id: "mockplante00000000000004", nom: "Basilic grand vert",
            typeFR: "Annuelle aromatique",
            x: 0.85, z: 0.10, teinte: (0.50, 0.76, 0.42),
            hauteurCm: (30, 50), largeurCm: nil, soleilHeures: (5, 8), arrosageJours: (1, 3),
            temperatureMin: 10, toxiciteAnimaux: "safe", toxiciteEnfants: "safe",
            detailToxicite: "Plante comestible, sans toxicité connue pour le chat, le chien ou l'enfant.",
            fleurit: false, facile: true,
            natures: ["annual", "aromaticEdible"], usages: ["edibleAromatic"],
            couleurs: ["green"],
            fr: texte(
                description: "Le basilic grand vert donne de larges feuilles tendres et très parfumées tout l'été. Frileux et gourmand en eau, il se plaît au soleil du matin, à l'abri du vent, et se récolte au fur et à mesure des besoins.",
                type: "Annuelle aromatique",
                lumiere: "Soleil doux", duree: "5 à 8 heures de soleil par jour",
                orientation: "Est ou sud-est", distance: "À l'abri du vent, près du mur",
                pieces: ["Balcon abrité", "Rebord de fenêtre de cuisine"],
                astucesSoleil: ["Le soleil du matin lui suffit ; celui de 15 h en août le fait flétrir.", "Sors-le seulement quand les nuits dépassent 12 °C."],
                frequence: "Tous les 1 à 3 jours en été",
                quantite: "Environ 20 cl pour un pot de 20 cm",
                methode: "Arrose au pied le matin, ou par trempage de 10 minutes",
                humidite: "Apprécie un air ni trop sec ni confiné",
                manque: "Feuilles qui pendent en milieu de journée",
                exces: "Tiges noires à la base, terre verdâtre en surface",
                eau: "Eau du robinet reposée, à température ambiante",
                substrat: "Terreau potager riche et frais",
                drainage: "Pot percé, sans soucoupe pleine",
                pot: "20 cm de diamètre pour un plant",
                rempotage: "Une seule fois, dès l'achat du godet",
                signesRempotage: "Godet rempli de racines, terre sèche en quelques heures",
                problemes: ["Fonte des semis et pourriture du collet", "Mildiou du basilic par temps humide", "Montée en graines précoce"],
                symptomes: ["Taches jaunes dessus et duvet gris dessous : mildiou", "Tige pincée et noire au ras du sol : excès d'eau"],
                parasites: ["Limaces sur les jeunes plants", "Pucerons verts"],
                traitements: ["Retire les feuilles tachées et aère le plant", "Rince les pucerons à l'eau claire", "Pose une barrière de cendre contre les limaces"],
                prevention: ["Arrose le matin, jamais le soir", "Éclaircis le godet du commerce en trois pots", "Pince les fleurs dès qu'elles apparaissent"],
                croissance: "De mai à septembre",
                floraison: "Épis blancs en été, à supprimer pour garder des feuilles",
                repos: "Aucun : la plante meurt aux premiers froids",
                engrais: "Engrais organique dilué tous les 15 jours",
                taille: "Pince au-dessus d'une paire de feuilles pour faire ramifier",
                difficulte: "Facile",
                hebdo: ["Récolte en pinçant la tête des tiges", "Supprime les boutons floraux"],
                mensuel: ["Apporte de l'engrais deux fois", "Contrôle la présence de pucerons"],
                annuel: ["Sème ou rachète un plant en mai", "Récolte tout avant les premières nuits fraîches"],
                astuces: ["Cueille toujours le haut de la tige, jamais les grandes feuilles du bas.", "Les feuilles se conservent mieux dans l'huile qu'au congélateur."]
            ),
            en: texte(
                description: "Sweet basil produces broad, tender, highly fragrant leaves all summer. Cold-sensitive and thirsty, it thrives in morning sun, sheltered from wind, and is harvested as needed.",
                type: "Aromatic annual",
                lumiere: "Gentle sun", duree: "5 to 8 hours of sun per day",
                orientation: "East or south-east", distance: "Sheltered from wind, near the wall",
                pieces: ["Sheltered balcony", "Kitchen windowsill"],
                astucesSoleil: ["Morning sun is enough; 3 pm sun in August makes it wilt.", "Only put it outside once nights stay above 12 °C."],
                frequence: "Every 1 to 3 days in summer",
                quantite: "About 20 cl for a 20 cm pot",
                methode: "Water at the base in the morning, or soak for 10 minutes",
                humidite: "Likes air that is neither too dry nor stuffy",
                manque: "Leaves drooping in the middle of the day",
                exces: "Stems black at the base, greenish soil surface",
                eau: "Rested tap water at room temperature",
                substrat: "Rich, moist vegetable compost",
                drainage: "Pot with holes, no standing water in the saucer",
                pot: "20 cm in diameter for one plant",
                rempotage: "Just once, as soon as you buy the plug",
                signesRempotage: "Plug full of roots, soil dry within hours",
                problemes: ["Damping off and collar rot", "Basil downy mildew in damp weather", "Bolting early"],
                symptomes: ["Yellow patches above and grey down below: downy mildew", "Pinched black stem at soil level: overwatering"],
                parasites: ["Slugs on young plants", "Green aphids"],
                traitements: ["Remove spotted leaves and thin the plant", "Rinse aphids off with clean water", "Lay a ring of ash against slugs"],
                prevention: ["Water in the morning, never in the evening", "Split the shop-bought pot into three", "Pinch out flowers as soon as they appear"],
                croissance: "From May to September",
                floraison: "White spikes in summer, to be removed to keep the leaves coming",
                repos: "None: the plant dies at the first cold spell",
                engrais: "Diluted organic feed every 2 weeks",
                taille: "Pinch above a pair of leaves to encourage branching",
                difficulte: "Easy",
                hebdo: ["Harvest by pinching the stem tips", "Remove flower buds"],
                mensuel: ["Feed twice", "Check for aphids"],
                annuel: ["Sow or buy a new plant in May", "Harvest everything before the first cool nights"],
                astuces: ["Always pick the top of the stem, never the large lower leaves.", "Leaves keep better in oil than in the freezer."]
            )
        )
    ]

    // MARK: - JSON servi par l'interception

    private static let preuve: [String: Any] = [
        "sourceName": "Jardin factice",
        "reviewedAt": "2026-12-12",
        // « high » pour que le moteur de suggestion accepte ces fiches : il
        // écarte toute valeur de moindre confiance, et le jardin suggéré
        // resterait vide. La source affichée, elle, dit bien « Jardin factice ».
        "reliability": "high"
    ]

    private static func fait(_ valeur: Any, detail: String? = nil) -> [String: Any] {
        var objet: [String: Any] = ["value": valeur, "evidence": preuve]
        if let detail { objet["detail"] = detail }
        return objet
    }

    private static func plage(_ bornes: (Double, Double), _ unite: String) -> [String: Any] {
        ["minimum": bornes.0, "maximum": bornes.1, "unit": unite, "evidence": preuve]
    }

    static func jsonPlante(_ fiche: FicheFactice) -> [String: Any] {
        let compacte = fiche.hauteurCm.1 <= 60
        let retombante = fiche.usages.contains("createCascade")
        let sobre = fiche.arrosageJours.0 >= 7
        return [
            "id": fiche.id,
            "name": fiche.nom,
            "type": fiche.typeFR,
            "imageURLs": ["https://\(hoteRessources)/vignettes/\(fiche.id).png"],
            "description": (fiche.fr["description"] as? String) ?? "",
            "translations": ["fr": fiche.fr, "en": fiche.en],
            "generated": false,
            "flags": [
                "toxicToPets": fiche.toxiciteAnimaux != "safe",
                "toxicToChildren": fiche.toxiciteEnfants != "safe",
                "easyCare": fiche.facile,
                "shadeTolerant": false,
                "fullSunTolerant": true,
                "droughtTolerant": sobre,
                "humidityLoving": false,
                "flowering": fiche.fleurit,
                "climbing": false,
                "trailing": retombante,
                "compact": compacte,
                "airPurifying": false
            ],
            "botanicalProfile": [
                "environments": fait(["outdoor"]),
                "minimumTemperatureC": fait(fiche.temperatureMin),
                "directSunHours": plage(fiche.soleilHeures, "h"),
                "indoorHumidityPercent": plage((40, 60), "%"),
                "wateringIntervalDays": MockGarden.sansIntervalle ? NSNull() as Any : plage(fiche.arrosageJours, "d") as Any,
                "drainage": fait("fast"),
                "matureHeightCm": plage(fiche.hauteurCm, "cm"),
                "matureWidthCm": fiche.largeurCm.map { plage($0, "cm") as Any } ?? NSNull(),
                "minimumPotVolumeLiters": fait(5.0),
                "minimumPotDepthCm": fait(20.0),
                "windTolerance": fait("moderate"),
                "droughtTolerance": fait(sobre ? "high" : "low"),
                "saltTolerance": fait("moderate"),
                "petToxicity": fait(fiche.toxiciteAnimaux, detail: fiche.detailToxicite),
                "childToxicity": fait(fiche.toxiciteEnfants, detail: fiche.detailToxicite),
                "size": fait(compacte ? "small" : "medium"),
                "kinds": fait(fiche.natures),
                "goals": fait(fiche.usages),
                "colors": fait(fiche.couleurs),
                "placement": fait(["floor"]),
                "flowering": fait(fiche.fleurit ? "yes" : "no"),
                "easyCare": fait(fiche.facile ? "yes" : "no"),
                "compact": fait(compacte ? "yes" : "no"),
                "climbing": fait("no"),
                "trailing": fait(retombante ? "yes" : "no"),
                "humidityLoving": fait("no"),
                "airPurifying": fait("unknown"),
                "schemaVersion": 1
            ],
            "hasHeavy": false,
            "heightMeters": fiche.hauteurCm.0 / 100
        ]
    }

    static func donneesPlantes() -> Data {
        donneesJSON(fiches.map(jsonPlante))
    }

    static func donneesPlante(id: String) -> Data? {
        fiches.first { $0.id == id }.map { donneesJSON(jsonPlante($0)) }
    }

    /// Fiche décodée par le vrai décodeur de l'app, pour les écrans que
    /// `-mockScreen` ouvre directement.
    static func plante(_ rang: Int = 0) -> Plant? {
        guard fiches.indices.contains(rang) else { return nil }
        return try? JSONDecoder().decode(Plant.self, from: donneesJSON(jsonPlante(fiches[rang])))
    }

    static func donneesJSON(_ objet: Any) -> Data {
        (try? JSONSerialization.data(withJSONObject: objet, options: [.sortedKeys])) ?? Data("null".utf8)
    }

    // MARK: - Jardin

    static var questionnaire: GardenWizardDTO {
        let declare = GardenValueMetadataDTO(source: .declared, confidence: .high)
        return GardenWizardDTO(
            style: GardenStyle.mediterranean.rawValue,
            spaceType: GardenSpaceType.terrace.rawValue,
            exposure: SunExposure.fullSun.rawValue,
            maintenance: MaintenanceLevel.easy.rawValue,
            safety: [SafetyOption.pets.rawValue],
            soil: nil,
            scanMethod: ScanMethod.gardenPerimeter.rawValue,
            location: .manualCity("Lyon"),
            lightExposure: nil,
            siteProfile: GardenSiteProfileDTO(
                orientation: GardenOrientationDTO(degrees: 90, metadata: declare),
                sunlight: GardenSunlightDTO(minimumHours: 4, maximumHours: 6, metadata: declare),
                wind: GardenWindDTO(level: .light, metadata: declare),
                availableHeight: GardenAvailableHeightDTO(meters: 2.4, metadata: declare)
            ),
            conditionalAnswers: GardenConditionalAnswersDTO(
                plantingMode: .containers,
                drainage: .normal,
                windExposure: .sometimesWindy,
                maximumContainerSize: .medium,
                wateringCapacity: .regular,
                directSunDuration: .fourToSixHours
            )
        )
    }

    static var jardin: GardenDTO {
        let reference = Date()
        return GardenDTO(
            id: idJardin,
            uid: uid,
            name: nomJardin,
            wizard: questionnaire,
            plants: fiches.map {
                PlacedPlantDTO(plantId: $0.id, x: Double($0.x), y: 0, z: Double($0.z), note: nil)
            },
            thumbnailKey: nil,
            measurements: GardenMeasurementsDTO(boundaryPoints: contour, area: surface, perimeter: perimetre),
            createdAt: reference.addingTimeInterval(-21 * 86_400),
            updatedAt: reference.addingTimeInterval(-2 * 86_400)
        )
    }

    static func donneesJardin(enListe: Bool) -> Data {
        let encodeur = JSONEncoder()
        encodeur.dateEncodingStrategy = .iso8601
        let donnees = enListe ? try? encodeur.encode([jardin]) : try? encodeur.encode(jardin)
        return donnees ?? Data("null".utf8)
    }

    /// Scène locale lue par le plan 2D (`scene_<id>.json`), au format que
    /// `PersistedARScene` décode.
    static func donneesScene() -> Data {
        let plantes: [[String: Any]] = fiches.map { fiche in
            [
                "plantID": fiche.id,
                "plantName": fiche.nom,
                "modelURLString": "",
                "position": [fiche.x, 0, fiche.z],
                "rotation": [0, 0, 0, 1],
                "scale": [1, 1, 1],
                "transform": [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, fiche.x, 0, fiche.z, 1],
                "surfaceType": "floor",
                "surfaceHeight": 0,
                "placementMode": "floor",
                "hasHeavy": false,
                "heightMeters": fiche.hauteurCm.0 / 100
            ]
        }
        return donneesJSON([
            "savedAt": Date().timeIntervalSinceReferenceDate,
            "plants": plantes,
            "boundaryPoints": contour,
            "area": surface,
            "perimeter": perimetre
        ])
    }

    static func donneesUtilisateur() -> Data {
        donneesJSON([
            "user": [
                "uid": uid,
                "email": "camille.martin@\(hoteRessources)",
                "name": "\(prenom) \(nom)",
                "createdAt": "2026-09-01T08:00:00Z",
                "banned": false,
                "householdSafety": ["avoidPetToxicity": true, "avoidChildToxicity": false]
            ],
            "message": "ok"
        ])
    }

    // MARK: - Soins à venir

    private static func jour(_ decalage: Int, heure: Int = 9) -> Date {
        let calendrier = Calendar.current
        let base = calendrier.date(byAdding: .day, value: decalage, to: Date()) ?? Date()
        return calendrier.date(bySettingHour: heure, minute: 0, second: 0, of: base) ?? base
    }

    static var arrosages: [WateringRoutine] {
        [
            WateringRoutine(
                id: "mock-arrosage-1", gardenId: idJardin, plantId: fiches[2].id, plantName: fiches[2].nom,
                frequency: .twiceWeekly, reminderTime: jour(0, heure: 18), amount: "50 cl",
                createdAt: jour(-20), nextWateringDate: jour(0, heure: 18), lastWateredAt: jour(-3)
            ),
            WateringRoutine(
                id: "mock-arrosage-2", gardenId: idJardin, plantId: fiches[3].id, plantName: fiches[3].nom,
                frequency: .daily, reminderTime: jour(1), amount: "20 cl",
                createdAt: jour(-20), nextWateringDate: jour(1), lastWateredAt: jour(-1)
            ),
            WateringRoutine(
                id: "mock-arrosage-3", gardenId: idJardin, plantId: fiches[0].id, plantName: fiches[0].nom,
                frequency: .weekly, reminderTime: jour(3), amount: "30 cl",
                createdAt: jour(-20), nextWateringDate: jour(3), lastWateredAt: jour(-4)
            ),
            WateringRoutine(
                id: "mock-arrosage-4", gardenId: idJardin, plantId: fiches[1].id, plantName: fiches[1].nom,
                frequency: .weekly, reminderTime: jour(5), amount: "40 cl",
                createdAt: jour(-20), nextWateringDate: jour(5), lastWateredAt: jour(-2)
            )
        ]
    }

    static var entretiens: [PlantCareRoutine] {
        [
            PlantCareRoutine(
                id: "mock-entretien-1", gardenId: idJardin, plantId: fiches[2].id, plantName: fiches[2].nom,
                kind: .fertilize, intervalDays: 10, reminderTime: jour(2),
                nextCareDate: jour(2), createdAt: jour(-20), lastCompletedAt: jour(-8)
            ),
            PlantCareRoutine(
                id: "mock-entretien-2", gardenId: idJardin, plantId: fiches[0].id, plantName: fiches[0].nom,
                kind: .pruneLeaves, intervalDays: 30, reminderTime: jour(6),
                nextCareDate: jour(6), createdAt: jour(-20)
            ),
            PlantCareRoutine(
                id: "mock-entretien-3", gardenId: idJardin, plantId: fiches[1].id, plantName: fiches[1].nom,
                kind: .pestCheck, intervalDays: 14, reminderTime: jour(9),
                nextCareDate: jour(9), createdAt: jour(-20), lastCompletedAt: jour(-5)
            )
        ]
    }

    static var historique: [GardenCareAction] {
        [
            GardenCareAction(
                id: "mock-action-1", gardenId: idJardin, plantId: fiches[3].id, plantName: fiches[3].nom,
                routineId: "mock-arrosage-2", type: .watered, date: jour(-1)
            ),
            GardenCareAction(
                id: "mock-action-2", gardenId: idJardin, plantId: fiches[1].id, plantName: fiches[1].nom,
                routineId: "mock-arrosage-4", type: .watered, date: jour(-2)
            ),
            GardenCareAction(
                id: "mock-action-3", gardenId: idJardin, plantId: fiches[2].id, plantName: fiches[2].nom,
                routineId: "mock-entretien-1", type: .careCompleted, careKind: .fertilize, date: jour(-8)
            )
        ]
    }
}
#endif
