import Foundation
import SceneKit

#if canImport(UIKit)
import UIKit
typealias UIColorOrNSColor = UIColor
#else
import AppKit
typealias UIColorOrNSColor = NSColor
#endif

/// L'éclairage de la scène RA.
///
/// Deux éclairages existent : l'ancien, celui que SceneKit pose par défaut (une
/// lumière collée à la caméra), et le nouveau, une lumière principale venue du
/// haut et un peu de côté. Dans les deux cas l'ambiance estimée par ARKit et
/// les reflets de l'environnement restent en place : on ne change que la
/// lumière principale.
///
/// Les builds livrés n'ont que le nouveau. L'ancien ne reste que derrière un
/// interrupteur des Debug Tools, pour comparer les deux sur l'appareil.
enum ARSceneLighting {

    enum Mode: Equatable {
        /// L'éclairage par défaut de SceneKit : une lumière collée à la caméra.
        case cameraHeadlight
        /// Une lumière principale venue du haut et légèrement de côté.
        case directional
    }

    /// Nom du nœud de la lumière principale dans la scène.
    static let keyLightName = "arbore.light.key"
    /// Réglage des Debug Tools : vrai pour revenir à l'ancien éclairage.
    static let debugLegacyKey = "arDebugLegacyLighting"
    /// Réglage des Debug Tools : vrai pour couper l'ombre au sol, le temps de
    /// comparer les images par seconde avec et sans elle.
    static let debugNoShadowKey = "arDebugNoGroundShadow"

    /// L'éclairage à appliquer. Hors des Debug Tools, toujours le nouveau.
    static func currentMode(defaults: UserDefaults = .standard) -> Mode {
        #if DEBUG && SHOW_DEBUG_TOOLS
        return defaults.bool(forKey: debugLegacyKey) ? .cameraHeadlight : .directional
        #else
        return .directional
        #endif
    }

    /// Vrai si la lumière principale projette l'ombre des plantes. Hors des
    /// Debug Tools, toujours.
    static func shadowsEnabled(defaults: UserDefaults = .standard) -> Bool {
        #if DEBUG && SHOW_DEBUG_TOOLS
        return !defaults.bool(forKey: debugNoShadowKey)
        #else
        return true
        #endif
    }

    /// Règle l'ombre portée de `light` d'après `ARLightingStyle`.
    ///
    /// L'ombre est douce et ne tombe que sur les plans posés sous les plantes
    /// (`PlantAssembler.groundShadowNodeName`), qui ne montrent rien d'autre :
    /// le sol réel, filmé par la caméra, n'est pas une géométrie et ne peut pas
    /// recevoir d'ombre lui-même.
    static func configureShadow(of light: SCNLight, enabled: Bool) {
        let style = ArboreDesign.ARLightingStyle.self
        light.castsShadow = enabled
        // Différée : l'ombre est composée après le rendu, ce qui permet à un
        // plan sans couleur de n'afficher qu'elle.
        light.shadowMode = .deferred
        light.shadowColor = UIColorOrNSColor.black.withAlphaComponent(style.shadowOpacity)
        light.shadowRadius = style.shadowBlur
        light.shadowSampleCount = style.shadowSampleCount
        light.shadowMapSize = CGSize(width: style.shadowMapSize, height: style.shadowMapSize)
        light.maximumShadowDistance = style.shadowMaxDistance
        // Une seule cascade : un jardin est petit, et chaque cascade est une
        // passe de rendu de plus.
        light.shadowCascadeCount = 1
        light.automaticallyAdjustsShadowProjection = true
    }

    /// Met la scène de `view` dans l'éclairage demandé. Sans effet si elle y
    /// est déjà : on peut l'appeler autant de fois qu'on veut.
    static func apply(_ mode: Mode, to view: SCNView) {
        let root = view.scene?.rootNode
        let existing = root?.childNode(withName: keyLightName, recursively: false)
        switch mode {
        case .cameraHeadlight:
            existing?.removeFromParentNode()
            view.autoenablesDefaultLighting = true
        case .directional:
            // Sans cela, SceneKit rajouterait sa lumière de caméra.
            view.autoenablesDefaultLighting = false
            if existing == nil {
                root?.addChildNode(makeKeyLight())
            }
            if let light = root?.childNode(withName: keyLightName, recursively: false)?.light {
                configureShadow(of: light, enabled: shadowsEnabled())
            }
        }
    }

    /// L'intensité et la température de la lumière principale pour une pièce
    /// donnée, d'après ce qu'ARKit en estime (`ARLightEstimate`). L'intensité
    /// suit l'ambiance en proportion, la température la reprend ; les deux
    /// restent entre les bornes d'`ARLightingStyle`. Sans estimation, ce sont
    /// les valeurs de base.
    static func keyValues(
        ambientIntensity: CGFloat?, ambientColorTemperature: CGFloat?
    ) -> (intensity: CGFloat, temperature: CGFloat) {
        let style = ArboreDesign.ARLightingStyle.self
        var intensity = style.keyBaseIntensity
        if let ambient = ambientIntensity, ambient.isFinite, ambient >= 0 {
            intensity = style.keyBaseIntensity * ambient / style.neutralAmbientIntensity
        }
        var temperature = style.neutralTemperature
        if let ambient = ambientColorTemperature, ambient.isFinite, ambient > 0 {
            temperature = ambient
        }
        return (
            min(max(intensity, style.keyMinIntensity), style.keyMaxIntensity),
            min(max(temperature, style.keyMinTemperature), style.keyMaxTemperature)
        )
    }

    /// Rapproche la lumière principale de `scene` de ce que demande la pièce.
    /// À appeler à chaque image : le pas est petit, la lumière glisse au lieu
    /// de clignoter. Sans effet sous l'ancien éclairage, qui n'a pas de
    /// lumière principale.
    static func follow(ambientIntensity: CGFloat?, ambientColorTemperature: CGFloat?, in scene: SCNScene) {
        guard let light = scene.rootNode.childNode(withName: keyLightName, recursively: false)?.light else {
            return
        }
        let target = keyValues(ambientIntensity: ambientIntensity, ambientColorTemperature: ambientColorTemperature)
        let step = ArboreDesign.ARLightingStyle.followSmoothing
        light.intensity += (target.intensity - light.intensity) * step
        light.temperature += (target.temperature - light.temperature) * step
    }

    /// La lumière principale. Sa direction est fixe dans le monde : elle ne
    /// suit pas le téléphone, c'est ce qui fait tourner les ombres propres sur
    /// les volumes quand on se déplace. Elle part des valeurs de base ;
    /// `follow` l'accorde ensuite à la pièce.
    static func makeKeyLight() -> SCNNode {
        let style = ArboreDesign.ARLightingStyle.self
        let light = SCNLight()
        light.type = .directional
        let base = keyValues(ambientIntensity: nil, ambientColorTemperature: nil)
        light.intensity = base.intensity
        light.temperature = base.temperature
        configureShadow(of: light, enabled: true)
        let node = SCNNode()
        node.name = keyLightName
        node.light = light
        // Une lumière directionnelle éclaire vers son -Z. On la penche vers le
        // bas de `elevation`, puis on la tourne de `azimuth` autour de la
        // verticale.
        node.eulerAngles = SCNVector3(
            -style.keyElevationDegrees * .pi / 180,
            style.keyAzimuthDegrees * .pi / 180,
            0
        )
        return node
    }
}

/// Garde l'éclairage d'une vue RA à jour, y compris quand l'interrupteur des
/// Debug Tools change pendant que la vue est ouverte.
final class ARSceneLightingController {

    private weak var view: SCNView?
    private var observer: NSObjectProtocol?
    #if DEBUG && SHOW_DEBUG_TOOLS
    private var monitor: Timer?
    private let frameLock = NSLock()
    private var frameCount = 0
    private var lastIntensity: CGFloat = 0
    private var lastTemperature: CGFloat = 0
    #endif

    /// Applique l'éclairage courant à `view` et le suit.
    func attach(to view: SCNView) {
        self.view = view
        refresh()
        #if DEBUG && SHOW_DEBUG_TOOLS
        observer = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.refresh() }
        startMonitoring()
        #endif
    }

    func refresh() {
        guard let view else { return }
        ARSceneLighting.apply(ARSceneLighting.currentMode(), to: view)
    }

    /// À appeler à chaque image rendue, avec l'estimation d'ARKit : accorde la
    /// lumière principale à la pièce.
    func frameRendered(ambientIntensity: CGFloat?, ambientColorTemperature: CGFloat?, in scene: SCNScene?) {
        guard let scene else { return }
        ARSceneLighting.follow(
            ambientIntensity: ambientIntensity, ambientColorTemperature: ambientColorTemperature, in: scene)
        #if DEBUG && SHOW_DEBUG_TOOLS
        let light = scene.rootNode.childNode(withName: ARSceneLighting.keyLightName, recursively: false)?.light
        frameLock.lock()
        frameCount += 1
        lastIntensity = light?.intensity ?? 0
        lastTemperature = light?.temperature ?? 0
        frameLock.unlock()
        #endif
    }

    #if DEBUG && SHOW_DEBUG_TOOLS
    private static let monitorInterval: TimeInterval = 5

    /// Écrit dans la console, toutes les cinq secondes, l'éclairage en cours,
    /// les images par seconde et l'état thermique de l'appareil : c'est ce qui
    /// permet de vérifier que le nouvel éclairage ne fait pas chauffer le
    /// téléphone. Rien ne s'affiche dans la vue RA.
    private func startMonitoring() {
        monitor?.invalidate()
        monitor = Timer.scheduledTimer(withTimeInterval: Self.monitorInterval, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.frameLock.lock()
            let frames = self.frameCount
            let intensity = Int(self.lastIntensity), temperature = Int(self.lastTemperature)
            self.frameCount = 0
            self.frameLock.unlock()
            let fps = Int((Double(frames) / Self.monitorInterval).rounded())
            let mode = ARSceneLighting.currentMode() == .directional ? "directionnel" : "caméra"
            let ombre = ARSceneLighting.currentMode() == .directional && ARSceneLighting.shadowsEnabled() ? "oui" : "non"
            let thermal: String
            switch ProcessInfo.processInfo.thermalState {
            case .nominal: thermal = "nominal"
            case .fair: thermal = "tiède"
            case .serious: thermal = "chaud"
            case .critical: thermal = "critique"
            @unknown default: thermal = "inconnu"
            }
            AppLog.arSession.notice(
                "éclairage=\(mode, privacy: .public) ombre=\(ombre, privacy: .public) ips=\(fps) thermique=\(thermal, privacy: .public) lumière=\(intensity) lm \(temperature) K")
        }
    }
    #endif

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        #if DEBUG && SHOW_DEBUG_TOOLS
        monitor?.invalidate()
        #endif
    }
}
