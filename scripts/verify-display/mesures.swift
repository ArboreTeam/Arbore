// Mesures d'image pour scripts/verify-display.sh.
//
// Lit chaque paire capture + arbre d'accessibilité (`<écran>__pNN.png` et
// `.json`) d'un dossier de variante, et écrit `<écran>__pNN.mesures.json` :
//
//   - `lignes`  : le texte LU dans l'image (reconnaissance de caractères de
//                 Vision), ligne par ligne, avec son cadre en points. C'est ce
//                 qui permet de voir une troncature : l'arbre d'accessibilité
//                 donne toujours le libellé entier, seule l'image montre « … ».
//   - `images`  : pour chaque image de l'arbre, des mesures de pixels (image
//                 unie, dessin qui touche le bord du cadre, dessin au-delà du
//                 cadre, grille de couleurs pour comparer clair et sombre).
//
// Usage : mesures <dossier de variante>
//         mesures --symboles < noms.txt   (filtre les vrais symboles SF)
// Compilé à la volée par le script (swiftc), pour macOS : aucun paquet tiers.

import AppKit
import CoreGraphics
import Foundation
import Vision

struct Pixels {
    let largeur: Int
    let hauteur: Int
    let octets: [UInt8]   // RGBA, 8 bits

    init?(image: CGImage) {
        largeur = image.width
        hauteur = image.height
        var tampon = [UInt8](repeating: 0, count: largeur * hauteur * 4)
        guard let contexte = CGContext(
            data: &tampon, width: largeur, height: hauteur, bitsPerComponent: 8, bytesPerRow: largeur * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        contexte.draw(image, in: CGRect(x: 0, y: 0, width: largeur, height: hauteur))
        octets = tampon
    }

    @inline(__always) func rvb(_ x: Int, _ y: Int) -> (Int, Int, Int) {
        let i = (y * largeur + x) * 4
        return (Int(octets[i]), Int(octets[i + 1]), Int(octets[i + 2]))
    }

    func contient(_ x: Int, _ y: Int) -> Bool { x >= 0 && y >= 0 && x < largeur && y < hauteur }
}

func ecart(_ a: (Int, Int, Int), _ b: (Int, Int, Int)) -> Int {
    max(abs(a.0 - b.0), abs(a.1 - b.1), abs(a.2 - b.2))
}

func mediane(_ valeurs: [Int]) -> Int {
    guard !valeurs.isEmpty else { return 0 }
    return valeurs.sorted()[valeurs.count / 2]
}

/// Seuil au-delà duquel un pixel est compté comme « du dessin » et non du fond.
let seuilDessin = 26

func mesurer(_ pixels: Pixels, cadre: [Double], echelle: Double) -> [String: Any]? {
    let x0 = Int((cadre[0] * echelle).rounded()), y0 = Int((cadre[1] * echelle).rounded())
    let x1 = Int(((cadre[0] + cadre[2]) * echelle).rounded()), y1 = Int(((cadre[1] + cadre[3]) * echelle).rounded())
    guard x1 - x0 >= 12, y1 - y0 >= 12, pixels.contient(x0, y0), pixels.contient(x1 - 1, y1 - 1) else { return nil }
    let l = x1 - x0, h = y1 - y0

    // Écart-type de la luminance : une image unie en a un quasi nul.
    var somme = 0.0, carres = 0.0
    let pas = max(1, min(l, h) / 64)
    var compte = 0.0
    var y = y0
    while y < y1 {
        var x = x0
        while x < x1 {
            let (r, v, b) = pixels.rvb(x, y)
            let lum = 0.299 * Double(r) + 0.587 * Double(v) + 0.114 * Double(b)
            somme += lum; carres += lum * lum; compte += 1
            x += pas
        }
        y += pas
    }
    let moyenne = somme / max(compte, 1)
    let ecartType = (max(carres / max(compte, 1) - moyenne * moyenne, 0)).squareRoot()
    var resultat: [String: Any] = ["ecartType": (ecartType * 100).rounded() / 100]

    // Au-delà d'une certaine taille ce n'est plus une icône : on s'arrête là.
    guard cadre[2] <= 170, cadre[3] <= 170 else { return resultat }

    // Fond : médiane d'un anneau situé juste à l'extérieur du cadre.
    let recul = max(3, Int(echelle * 2)), epaisseur = max(2, Int(echelle))
    var anneau: [(Int, Int, Int)] = []
    func ajouter(_ x: Int, _ y: Int) { if pixels.contient(x, y) { anneau.append(pixels.rvb(x, y)) } }
    for d in recul..<(recul + epaisseur) {
        var x = x0 - d
        while x < x1 + d { ajouter(x, y0 - d); ajouter(x, y1 - 1 + d); x += 2 }
        var yy = y0 - d
        while yy < y1 + d { ajouter(x0 - d, yy); ajouter(x1 - 1 + d, yy); yy += 2 }
    }
    guard anneau.count > 16 else { return resultat }
    let fond = (mediane(anneau.map { $0.0 }), mediane(anneau.map { $0.1 }), mediane(anneau.map { $0.2 }))
    resultat["fond"] = [fond.0, fond.1, fond.2]
    // Un anneau lui-même bigarré (photo, dégradé) rend les mesures de bord
    // sans valeur : on le dit plutôt que de signaler à tort.
    let anneauHeterogene = Double(anneau.filter { ecart($0, fond) > seuilDessin }.count) / Double(anneau.count)
    resultat["fondHeterogene"] = (anneauHeterogene * 1000).rounded() / 1000

    func dessin(_ x: Int, _ y: Int) -> Bool { ecart(pixels.rvb(x, y), fond) > seuilDessin }

    var couverts = 0
    for yy in y0..<y1 { for xx in x0..<x1 where dessin(xx, yy) { couverts += 1 } }
    resultat["couverture"] = (Double(couverts) / Double(l * h) * 1000).rounded() / 1000

    // Bords intérieurs : part de chaque côté occupée par du dessin.
    let bande = max(2, Int(echelle))
    func part(_ points: [(Int, Int)]) -> Double {
        let valides = points.filter { pixels.contient($0.0, $0.1) }
        guard !valides.isEmpty else { return 0 }
        return (Double(valides.filter { dessin($0.0, $0.1) }.count) / Double(valides.count) * 1000).rounded() / 1000
    }
    /// Bande horizontale (lignes `y`...) ou verticale (colonnes `x`...).
    func lignes(_ ys: Range<Int>) -> [(Int, Int)] { ys.flatMap { yy in (x0..<x1).map { ($0, yy) } } }
    func colonnes(_ xs: Range<Int>) -> [(Int, Int)] { xs.flatMap { xx in (y0..<y1).map { (xx, $0) } } }
    // Ordre : haut, droite, bas, gauche.
    resultat["bords"] = [
        part(lignes(y0..<(y0 + bande))), part(colonnes((x1 - bande)..<x1)),
        part(lignes((y1 - bande)..<y1)), part(colonnes(x0..<(x0 + bande)))
    ]
    // Juste dehors (les `bande` pixels au-delà du cadre, après 1 px de garde) :
    // du dessin ici a franchi le cadre.
    resultat["dehors"] = [
        part(lignes((y0 - 1 - bande)..<(y0 - 1))), part(colonnes((x1 + 1)..<(x1 + 1 + bande))),
        part(lignes((y1 + 1)..<(y1 + 1 + bande))), part(colonnes((x0 - 1 - bande)..<(x0 - 1)))
    ]

    // Grille 12 × 12 des couleurs du dessin, pour comparer clair et sombre.
    let n = 12
    var grille: [[Int]] = []
    for gy in 0..<n {
        for gx in 0..<n {
            var r = 0, v = 0, b = 0, c = 0, total = 0
            for yy in (y0 + gy * h / n)..<(y0 + (gy + 1) * h / n) {
                for xx in (x0 + gx * l / n)..<(x0 + (gx + 1) * l / n) {
                    total += 1
                    let p = pixels.rvb(xx, yy)
                    if ecart(p, fond) > seuilDessin { r += p.0; v += p.1; b += p.2; c += 1 }
                }
            }
            // Une case compte si le dessin l'occupe en majorité : les bords
            // lissés, mêlés au fond, sont écartés.
            if total > 0, c * 10 >= total * 7 { grille.append([r / c, v / c, b / c]) } else { grille.append([]) }
        }
    }
    resultat["grille"] = grille
    return resultat
}

/// Rend `nil` quand la reconnaissance elle-même échoue. Une liste vide veut
/// dire « aucun texte dans l'image », pas « lecture impossible » : confondre
/// les deux faisait passer une variante entière pour exempte de texte coupé.
func lire(_ image: CGImage, echelle: Double) -> [[String: Any]]? {
    let requete = VNRecognizeTextRequest()
    requete.recognitionLevel = .accurate
    requete.recognitionLanguages = ["fr-FR", "en-US"]
    // Sans correction linguistique : elle « répare » une fin de mot coupée, ce
    // qui est exactement ce qu'on cherche à voir.
    requete.usesLanguageCorrection = false
    do {
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([requete])
    } catch {
        return nil
    }
    guard let observations = requete.results else { return nil }
    let l = Double(image.width), h = Double(image.height)
    return observations.compactMap { observation in
        guard let candidat = observation.topCandidates(1).first else { return nil }
        let b = observation.boundingBox
        return [
            "texte": candidat.string,
            "confiance": (Double(candidat.confidence) * 100).rounded() / 100,
            "cadre": [
                Double(b.minX) * l / echelle, (1 - Double(b.maxY)) * h / echelle,
                Double(b.width) * l / echelle, Double(b.height) * h / echelle
            ].map { ($0 * 10).rounded() / 10 }
        ]
    }
}

func images(dans noeud: [String: Any], chemin: String, vers liste: inout [(String, [String: Any])]) {
    if (noeud["type"] as? String) == "image" { liste.append((chemin, noeud)) }
    for (rang, enfant) in ((noeud["enfants"] as? [[String: Any]]) ?? []).enumerated() {
        images(dans: enfant, chemin: chemin + "/" + String(rang), vers: &liste)
    }
}

// Mode annexe : `mesures --symboles` lit des noms sur l'entrée standard et
// rend ceux qui sont de vrais symboles SF, d'après le catalogue du système.
if CommandLine.arguments.count > 1, CommandLine.arguments[1] == "--symboles" {
    while let ligne = readLine() {
        let nom = ligne.trimmingCharacters(in: .whitespaces)
        if !nom.isEmpty, NSImage(systemSymbolName: nom, accessibilityDescription: nil) != nil { print(nom) }
    }
    exit(0)
}

guard CommandLine.arguments.count > 1 else {
    FileHandle.standardError.write(Data("usage : mesures <dossier de variante>\n".utf8))
    exit(2)
}
let dossier = URL(fileURLWithPath: CommandLine.arguments[1])
let fichiers = ((try? FileManager.default.contentsOfDirectory(at: dossier, includingPropertiesForKeys: nil)) ?? [])
    .filter { $0.pathExtension == "png" }
    .sorted { $0.lastPathComponent < $1.lastPathComponent }

var illisibles: [String] = []
var pagesAvecTexte = 0

for png in fichiers {
    let base = png.deletingPathExtension()
    guard let donnees = try? Data(contentsOf: base.appendingPathExtension("json")),
          let fiche = try? JSONSerialization.jsonObject(with: donnees) as? [String: Any],
          let fenetre = fiche["fenetre"] as? [Double],
          let arbre = fiche["arbre"] as? [String: Any],
          let source = NSImage(contentsOf: png)?.cgImage(forProposedRect: nil, context: nil, hints: nil),
          let pixels = Pixels(image: source), fenetre[2] > 0 else {
        FileHandle.standardError.write(Data("ignoré : \(png.lastPathComponent)\n".utf8))
        continue
    }
    let echelle = Double(source.width) / fenetre[2]

    var liste: [(String, [String: Any])] = []
    images(dans: arbre, chemin: "", vers: &liste)
    var mesures: [[String: Any]] = []
    for (chemin, noeud) in liste {
        guard let cadre = noeud["cadre"] as? [Double], cadre.count == 4 else { continue }
        var entree: [String: Any] = ["chemin": chemin, "cadre": cadre]
        if let identifiant = noeud["identifiant"] { entree["identifiant"] = identifiant }
        if let libelle = noeud["libelle"] { entree["libelle"] = libelle }
        if let m = mesurer(pixels, cadre: cadre, echelle: echelle) { entree["mesure"] = m }
        mesures.append(entree)
    }

    // La reconnaissance échoue parfois sans raison sur une machine chargée :
    // trois essais, puis l'échec se dit au lieu de s'écrire comme « rien lu ».
    var lignes: [[String: Any]]?
    for essai in 0..<3 {
        lignes = lire(source, echelle: echelle)
        if let lues = lignes, !lues.isEmpty { break }
        if essai < 2 { Thread.sleep(forTimeInterval: 1.5) }
    }
    if lignes == nil { illisibles.append(png.lastPathComponent) }
    if !(lignes ?? []).isEmpty { pagesAvecTexte += 1 }
    let sortie: [String: Any] = ["echelle": echelle, "lignes": lignes ?? [], "images": mesures]
    if let json = try? JSONSerialization.data(withJSONObject: sortie, options: [.sortedKeys]) {
        try? json.write(to: URL(fileURLWithPath: base.path + ".mesures.json"))
    }
}

// Chaque écran de l'app porte du texte. Une page sans une seule ligne lue,
// c'est une lecture en panne : les contrôles de texte coupé ne vaudraient rien.
if !illisibles.isEmpty || (!fichiers.isEmpty && pagesAvecTexte < fichiers.count) {
    let manquantes = fichiers.count - pagesAvecTexte
    FileHandle.standardError.write(Data(
        "lecture du texte en échec : \(manquantes) page(s) sans texte lu sur \(fichiers.count)\(illisibles.isEmpty ? "" : " (erreur sur \(illisibles.prefix(5).joined(separator: ", ")))")\n".utf8))
    exit(1)
}
