import SwiftUI
import UIKit

/// Le plan du jardin avec ses plantes (UI Kit v0.20, « Mon jardin · Plan,
/// avec plusieurs plantes »).
///
/// - Cadrage ajusté au contour à l'ouverture, marge de 12 pt ; « Recentrer »
///   y revient, et n'apparaît qu'après un pincement ou un déplacement.
/// - Contour en vert guide avec liseré blanc, comme le tracé en RA
///   (`ARGuideStyle`) ; quadrillage de 50 cm et barre d'échelle.
/// - Chaque plante en cercle à sa taille adulte, sa photo au centre ; sans
///   largeur adulte, un cercle estimé d'après la catégorie de taille, en
///   pointillés ; sans rien, 40 cm en pointillés.
/// - Étiquettes masquées quand elles recouvrent une autre étiquette ou le
///   cercle d'une autre plante ; toucher une plante affiche son nom et sa
///   fiche courte.
/// - Plantes trop serrées (recouvrement de plus de 10 cm) : zone hachurée et
///   carte écrite, avec « Ajuster en RA ». Jamais la seule couleur.
///
/// La géométrie vit dans `GardenPlanLayout`.
struct GardenPlanMap: View {
    @ObservedObject var viewModel: Garden2DViewModel

    /// Identifiants d'accessibilité, pour les tests d'interface.
    static let mapIdentifier = "plan.map"
    static let recenterIdentifier = "plan.recenter"

    /// Facteur de zoom par rapport au cadrage ajusté (1 = ajusté).
    @State private var zoom: CGFloat = 1
    @State private var lastZoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var lastPan: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Les noms des plantes et l'échelle sont dessinés sur un plan de taille
    /// fixe : ils suivent la taille du texte jusqu'à `xxxLarge`, puis
    /// s'arrêtent, comme les autres repères du tableau des plafonds (UI Kit,
    /// section 9). VoiceOver lit le nom de chaque plante sur sa photo, sans
    /// plafond (accessibilité A29).
    static let plafondEtiquettes: DynamicTypeSize = .xxxLarge

    /// Taille de police d'une étiquette du plan dessinée à `base` points au
    /// réglage par défaut, pour la taille de texte `taille`.
    static func tailleEtiquette(_ base: CGFloat, pour taille: DynamicTypeSize) -> CGFloat {
        let plafonnee = min(taille, plafondEtiquettes)
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(plafonnee))
        return UIFontMetrics(forTextStyle: .caption2).scaledValue(for: base, compatibleWith: traits)
    }

    /// Aux tailles Accessibilité, les noms ne tiennent plus sur le plan : la
    /// plupart seraient masqués pour ne pas se chevaucher. Chaque plante porte
    /// alors un numéro, et `GardenPlanLegend` donne tous les noms sous le plan,
    /// sans plafond (A29).
    static func numerosEtLegende(_ taille: DynamicTypeSize) -> Bool {
        taille.isAccessibilitySize
    }

    /// Le numéro de chaque plante, dans l'ordre de lecture du plan : de haut en
    /// bas, puis de gauche à droite. Le même pour le plan et la légende.
    static func numeros(_ plantes: [GardenPlanLayout.Plant]) -> [(numero: Int, plante: GardenPlanLayout.Plant)] {
        plantes
            .sorted { ($0.z, $0.x, $0.id) < ($1.z, $1.x, $1.id) }
            .enumerated()
            .map { ($0.offset + 1, $0.element) }
    }

    private var guide: Color { Color(ArboreDesign.ARGuideStyle.guide) }
    private var halo: Color { Color(ArboreDesign.ARGuideStyle.halo) }

    var body: some View {
        GeometryReader { geo in
            let plantes = layoutPlants
            let ajuste = GardenPlanLayout.fit(boundary: boundary, plants: plantes, in: geo.size)
            let cadrage = ajuste.map { base in
                var c = base
                c.scale *= zoom
                c.center.x -= pan.width / c.scale
                c.center.y -= pan.height / c.scale
                return c
            }
            let serrees = GardenPlanLayout.crowding(plantes)

            ZStack {
                ArboreDesign.Colors.softSurface

                if let cadrage {
                    Canvas { context, taille in
                        drawGrid(context, cadrage, taille)
                        drawCircles(context, cadrage, taille, plantes)
                        drawCrowding(context, cadrage, taille, serrees)
                        // Le contour par-dessus les cercles : vu à travers
                        // leur fond, il passait pour un second trait pâle.
                        drawBoundary(context, cadrage, taille)
                    }
                    .accessibilityHidden(true)

                    plantPhotos(cadrage, geo.size, plantes)
                    if !Self.numerosEtLegende(dynamicTypeSize) {
                        plantLabels(cadrage, geo.size, plantes)
                    }

                    controls(cadrage)

                    // L'alerte « plantes trop proches » n'est plus posée sur le
                    // plan, qu'elle recouvrait (#999) : `GardenPlanCrowdingCard`
                    // l'affiche sous le plan.
                }
            }
            // Le plan garde la taille de son cadre, quel que soit le zoom :
            // rien de ce qu'il contient ne doit l'élargir hors de l'écran.
            .frame(width: geo.size.width, height: geo.size.height)
            .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.image, style: .continuous))
            .contentShape(Rectangle())
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(Self.mapIdentifier)
            .gesture(
                MagnificationGesture()
                    .onChanged { zoom = max(1, min(lastZoom * $0, 6)) }
                    .onEnded { _ in lastZoom = zoom; if zoom == 1 { resetPan() } }
            )
            .simultaneousGesture(
                DragGesture()
                    .onChanged { valeur in
                        guard zoom > 1.01 else { return }
                        pan = CGSize(width: lastPan.width + valeur.translation.width,
                                     height: lastPan.height + valeur.translation.height)
                    }
                    .onEnded { _ in lastPan = pan },
                including: zoom > 1.01 ? .all : .subviews
            )
        }
    }

    // MARK: Données

    private var boundary: [(x: Double, z: Double)] {
        GardenPlanLayout.groundBoundary(viewModel.boundaryPoints)
    }

    private var layoutPlants: [GardenPlanLayout.Plant] { Self.layoutPlants(of: viewModel) }

    /// Les plantes posées, avec leur diamètre adulte s'il est connu.
    static func layoutPlants(of viewModel: Garden2DViewModel) -> [GardenPlanLayout.Plant] {
        // Une plante sans position [x, y, z] complète et finie n'est pas
        // dessinée, plutôt que de faire planter le plan.
        viewModel.displayPlants.compactMap { p in
            guard let point = GardenPlanLayout.groundPoint(p.data.position) else { return nil }
            let fiche = viewModel.catalogPlants[p.data.plantID]
            return GardenPlanLayout.Plant(
                id: p.id.uuidString,
                name: fiche?.displayName ?? PlantDisplayName.clean(p.data.plantName),
                x: point.x,
                z: point.z,
                adultDiameter: fiche?.adultDiameterMeters,
                estimatedDiameter: fiche?.estimatedAdultDiameterMeters
            )
        }
    }

    private func displayPlant(_ id: String) -> DisplayPlant? {
        viewModel.displayPlants.first { $0.id.uuidString == id }
    }

    // MARK: Dessin

    private func drawGrid(_ context: GraphicsContext, _ c: GardenPlanLayout.Framing, _ taille: CGSize) {
        let pas = CGFloat(GardenPlanLayout.gridStep) * c.scale
        guard pas > 6 else { return }
        let origine = c.project(x: 0, z: 0, in: taille)
        var grille = Path()
        var x = origine.x.truncatingRemainder(dividingBy: pas); if x < 0 { x += pas }
        while x <= taille.width { grille.move(to: CGPoint(x: x, y: 0)); grille.addLine(to: CGPoint(x: x, y: taille.height)); x += pas }
        var y = origine.y.truncatingRemainder(dividingBy: pas); if y < 0 { y += pas }
        while y <= taille.height { grille.move(to: CGPoint(x: 0, y: y)); grille.addLine(to: CGPoint(x: taille.width, y: y)); y += pas }
        context.stroke(grille, with: .color(ArboreDesign.Colors.textPrimary.opacity(0.07)), lineWidth: 1)
    }

    private func polygon(_ points: [(x: Double, z: Double)], _ c: GardenPlanLayout.Framing, _ taille: CGSize) -> Path {
        var chemin = Path()
        for (i, p) in points.enumerated() {
            let q = c.project(x: p.x, z: p.z, in: taille)
            if i == 0 { chemin.move(to: q) } else { chemin.addLine(to: q) }
        }
        chemin.closeSubpath()
        return chemin
    }

    private func drawBoundary(_ context: GraphicsContext, _ c: GardenPlanLayout.Framing, _ taille: CGSize) {
        guard boundary.count > 2 else { return }
        let contour = polygon(boundary, c, taille)
        context.fill(contour, with: .color(guide.opacity(0.08)))
        // Même rendu que le tracé en RA : vert guide sur un liseré blanc.
        context.stroke(contour, with: .color(halo), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
        context.stroke(contour, with: .color(guide), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
    }

    private func circle(_ p: GardenPlanLayout.Plant, _ c: GardenPlanLayout.Framing, _ taille: CGSize) -> Path {
        let centre = c.project(x: p.x, z: p.z, in: taille)
        let r = CGFloat(p.drawnDiameter / 2) * c.scale
        return Path(ellipseIn: CGRect(x: centre.x - r, y: centre.y - r, width: 2 * r, height: 2 * r))
    }

    private func drawCircles(_ context: GraphicsContext, _ c: GardenPlanLayout.Framing, _ taille: CGSize,
                             _ plantes: [GardenPlanLayout.Plant]) {
        let selection = viewModel.selectedPlant?.id.uuidString
        for p in plantes.sorted(by: { $0.drawnDiameter > $1.drawnDiameter }) {
            let cercle = circle(p, c, taille)
            context.fill(cercle, with: .color(ArboreDesign.Colors.card.opacity(0.72)))
            let choisie = p.id == selection
            context.stroke(cercle, with: .color(choisie ? guide : guide.opacity(0.7)),
                           style: StrokeStyle(lineWidth: choisie ? 3 : 1.5,
                                              dash: p.isDiameterKnown ? [] : [5, 4]))
        }
    }

    /// Hachures rouges sur la zone où deux cercles adultes se recouvrent.
    private func drawCrowding(_ context: GraphicsContext, _ c: GardenPlanLayout.Framing, _ taille: CGSize,
                              _ serrees: [GardenPlanLayout.Crowding]) {
        for paire in serrees {
            let zone = circle(paire.first, c, taille).intersection(circle(paire.second, c, taille))
            var hachures = Path()
            let cadre = zone.boundingRect
            var x = cadre.minX - cadre.height
            while x < cadre.maxX {
                hachures.move(to: CGPoint(x: x, y: cadre.maxY))
                hachures.addLine(to: CGPoint(x: x + cadre.height, y: cadre.minY))
                x += 6
            }
            var calque = context
            calque.clip(to: zone)
            calque.fill(zone, with: .color(ArboreDesign.Colors.danger.opacity(0.18)))
            calque.stroke(hachures, with: .color(ArboreDesign.Colors.danger), lineWidth: 1.6)
            context.stroke(zone, with: .color(ArboreDesign.Colors.danger), lineWidth: 1.5)
        }
    }

    // MARK: Photos et étiquettes

    private func plantPhotos(_ c: GardenPlanLayout.Framing, _ taille: CGSize,
                             _ plantes: [GardenPlanLayout.Plant]) -> some View {
        let numeros = Self.numerosEtLegende(dynamicTypeSize)
            ? Dictionary(uniqueKeysWithValues: Self.numeros(plantes).map { ($0.plante.id, $0.numero) })
            : [:]
        return ForEach(plantes, id: \.id) { p in
            let centre = c.project(x: p.x, z: p.z, in: taille)
            let diametre = CGFloat(p.drawnDiameter) * c.scale
            let cote = max(18, min(diametre * 0.62, 56))
            let fiche = displayPlant(p.id).flatMap { viewModel.catalogPlants[$0.data.plantID] }
            Button {
                if let d = displayPlant(p.id) { viewModel.selectPlant(d) }
            } label: {
                // Zone de toucher : la photo, au moins 44 pt, jamais tout le
                // cercle adulte. Des cercles qui se recouvrent donneraient
                // sinon la plante du dessus pour celle qu'on a touchée.
                PlanPlantPhoto(url: fiche?.currentThumbnailURL)
                    .frame(width: cote, height: cote)
                    .overlay(alignment: .topTrailing) {
                        if let n = numeros[p.id] {
                            PlanPlantNumber(numero: n, police: Self.tailleEtiquette(11, pour: dynamicTypeSize))
                                .offset(x: 8, y: -8)
                        }
                    }
                    .frame(width: max(cote, 44), height: max(cote, 44))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .position(centre)
            .accessibilityLabel(numeros[p.id].map { "\($0). \(p.name)" } ?? p.name)
            .accessibilityHint(L10n.t("GARDEN_PLAN_PLANT_HINT"))
        }
    }

    private func plantLabels(_ c: GardenPlanLayout.Framing, _ taille: CGSize,
                             _ plantes: [GardenPlanLayout.Plant]) -> some View {
        let selection = viewModel.selectedPlant?.id.uuidString
        // Priorité : la plante touchée, puis les plus grandes.
        let ordre = plantes.sorted {
            if ($0.id == selection) != ($1.id == selection) { return $0.id == selection }
            return $0.drawnDiameter > $1.drawnDiameter
        }
        let cercles = plantes.map { p in
            GardenPlanLayout.ScreenCircle(id: p.id, center: c.project(x: p.x, z: p.z, in: taille),
                                          radius: CGFloat(p.drawnDiameter / 2) * c.scale)
        }
        // Chaque étiquette essaie dessous, dessus, à droite, à gauche de son
        // cercle avant d'être masquée.
        // Mesures prévues pour 10 pt, agrandies avec le texte (A29).
        let police = Self.tailleEtiquette(10, pour: dynamicTypeSize)
        let agrandissement = police / 10
        let hauteur = (18 * agrandissement).rounded(.up)
        let candidates = ordre.map { p -> (id: String, candidates: [CGRect]) in
            let largeur = CGFloat(min(p.name.count, 18)) * 6.4 * agrandissement + 14
            return (p.id, GardenPlanLayout.labelCandidates(
                center: c.project(x: p.x, z: p.z, in: taille),
                radius: CGFloat(p.drawnDiameter / 2) * c.scale,
                size: CGSize(width: largeur, height: hauteur)))
        }
        let places = GardenPlanLayout.placeLabels(candidates, circles: cercles,
                                                  bounds: CGRect(origin: .zero, size: taille).insetBy(dx: 4, dy: 4),
                                                  alwaysVisible: selection)

        return ForEach(ordre, id: \.id) { p in
            if let cadre = places[p.id] {
                Text(p.name)
                    .font(.system(size: police, weight: .bold, design: .rounded))
                    .foregroundStyle(ArboreDesign.Colors.textPrimary)
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .frame(height: hauteur)
                    .background(Capsule().fill(ArboreDesign.Colors.card.opacity(0.9)))
                    .position(x: cadre.midX, y: cadre.midY)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
        }
    }

    // MARK: Échelle, cadrage, alerte

    private func controls(_ c: GardenPlanLayout.Framing) -> some View {
        let barre = GardenPlanLayout.scaleBar(scale: c.scale)
        return VStack {
            Spacer()
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(Self.meters(barre.meters))
                        .font(.system(size: Self.tailleEtiquette(10, pour: dynamicTypeSize), weight: .bold, design: .rounded))
                        .foregroundStyle(ArboreDesign.Colors.textPrimary)
                    Rectangle()
                        .fill(ArboreDesign.Colors.textPrimary)
                        .frame(width: barre.width, height: 2)
                        .overlay(alignment: .leading) { Rectangle().frame(width: 2, height: 7) }
                        .overlay(alignment: .trailing) { Rectangle().frame(width: 2, height: 7) }
                }
                .padding(8)
                .fixedSize()
                .background(RoundedRectangle(cornerRadius: 10).fill(ArboreDesign.Colors.card.opacity(0.85)))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L10n.f("GARDEN_PLAN_SCALE_ACCESSIBILITY_FORMAT", Self.meters(barre.meters)))

                Spacer()

                // « Recentrer » n'a d'effet qu'après un pincement ou un
                // déplacement : il n'apparaît qu'à ce moment-là.
                if GardenPlanLayout.isAdjusted(zoom: zoom, pan: pan) {
                    Button(action: refit) { IconBtn(icon: "scope") }
                        .accessibilityIdentifier(Self.recenterIdentifier)
                        .accessibilityLabel(L10n.t("GARDEN_PLAN_RECENTER_ACCESSIBILITY"))
                        .transition(.opacity)
                }
            }
            .padding(10)
        }
        // Le calque des commandes ne dépasse jamais le cadre du plan.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func refit() {
        let animation: Animation? = reduceMotion ? nil : .easeInOut(duration: 0.3)
        withAnimation(animation) {
            zoom = 1; lastZoom = 1
            resetPan()
        }
    }

    private func resetPan() { pan = .zero; lastPan = .zero }

    static func meters(_ m: Double) -> String {
        guard m.isFinite else { return "0 cm" }
        return m < 1 ? "\(GardenPlanLayout.safeInt((m * 100).rounded())) cm"
              : m.formatted(.number.precision(.fractionLength(0...1)).locale(AppLocale.current)) + " m"
    }
}

/// Le numéro d'une plante sur le plan, aux tailles Accessibilité (A29). Un
/// repère dessiné, plafonné comme les noms ; la légende le relie au nom.
private struct PlanPlantNumber: View {
    let numero: Int
    let police: CGFloat

    var body: some View {
        Text("\(numero)")
            .font(.system(size: police, weight: .heavy, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.white) // UI Kit onPrimary, blanc dans les deux thèmes
            .frame(minWidth: police * 1.9, minHeight: police * 1.9)
            .background(Circle().fill(ArboreDesign.Colors.primaryGreen))
            .overlay(Circle().stroke(ArboreDesign.Colors.card, lineWidth: 2))
            .accessibilityHidden(true)
    }
}

/// La légende du plan aux tailles Accessibilité : le numéro et le nom de
/// chaque plante, en texte qui suit la taille sans plafond (A29). Sous le
/// plan, comme l'alerte « plantes trop serrées ».
struct GardenPlanLegend: View {
    @ObservedObject var viewModel: Garden2DViewModel

    static let identifier = "plan.legend"

    var body: some View {
        let lignes = GardenPlanMap.numeros(GardenPlanMap.layoutPlants(of: viewModel))
        if !lignes.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(lignes, id: \.plante.id) { ligne in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(ligne.numero)")
                            .font(ArboreFont.scaled(size: 15, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(ArboreDesign.Colors.primaryGreen)
                        Text(ligne.plante.name)
                            .font(ArboreFont.scaled(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(ArboreDesign.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(ArboreDesign.Colors.card))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(ArboreDesign.Colors.border, lineWidth: 1))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(Self.identifier)
        }
    }
}

/// La photo d'une plante, ronde, au centre de son cercle.
private struct PlanPlantPhoto: View {
    let url: URL?

    var body: some View {
        ZStack {
            Circle().fill(ArboreDesign.Colors.softSurface)
            if let url {
                AsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image.resizable().aspectRatio(contentMode: .fill)
                    } else {
                        Image(systemName: "leaf.fill").foregroundStyle(ArboreDesign.Colors.primaryGreen)
                    }
                }
            } else {
                Image(systemName: "leaf.fill").foregroundStyle(ArboreDesign.Colors.primaryGreen)
            }
        }
        .clipShape(Circle())
        .overlay(Circle().stroke(ArboreDesign.Colors.card, lineWidth: 2))
        .shadow(color: ArboreDesign.Colors.shadow, radius: 3, x: 0, y: 1)
    }
}

/// L'alerte « plantes trop proches » du plan, avec « Ajuster en RA ».
///
/// Elle vit sous le plan, entre lui et les tuiles de mesures : posée dans le
/// plan, en haut, elle recouvrait les plantes, puisque le cadrage utilise
/// toute la hauteur du plan (#999). Même condition qu'avant : aucune plante
/// sélectionnée. Elle suit la taille du texte sans plafond : c'est du
/// contenu, pas un repère (A29).
struct GardenPlanCrowdingCard: View {
    @ObservedObject var viewModel: Garden2DViewModel
    let onAdjustInAR: () -> Void

    static let identifier = "plan.crowded"

    var body: some View {
        let serrees = GardenPlanLayout.crowding(GardenPlanMap.layoutPlants(of: viewModel))
        if let premiere = serrees.first, viewModel.selectedPlant == nil {
            card(premiere, count: Set(serrees.flatMap { [$0.first.id, $0.second.id] }).count)
        }
    }

    private func card(_ paire: GardenPlanLayout.Crowding, count: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(ArboreDesign.Colors.dangerText)
                    .accessibilityHidden(true)
                Text(L10n.plural("GARDEN_PLAN_CROWDED_TITLE", count))
                    .font(ArboreFont.scaled(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(ArboreDesign.Colors.textPrimary)
            }
            Text(L10n.f("GARDEN_PLAN_CROWDED_BODY_FORMAT", paire.first.name, paire.second.name, paire.suggestedSpacingCm))
                .font(ArboreFont.scaled(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(ArboreDesign.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onAdjustInAR) {
                HStack(spacing: 4) {
                    Text(L10n.t("GARDEN_PLAN_ADJUST_IN_AR"))
                    Image(systemName: "chevron.right").font(ArboreFont.scaled(size: 11, weight: .bold))
                        .accessibilityHidden(true)
                }
                .font(ArboreFont.scaled(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(ArboreDesign.Colors.primaryGreen)
                // 44 pt de haut au moins (A32).
                .zoneDeToucherMinimale()
            }
            .accessibilityIdentifier("plan.crowded.adjust")
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(ArboreDesign.Colors.card))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(ArboreDesign.Colors.danger.opacity(0.5), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Self.identifier)
    }
}
