import Foundation
import SceneKit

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
    /// Réglage des Debug Tools : vrai pour afficher les images par seconde.
    static let debugStatisticsKey = "arDebugLightingStatistics"

    /// L'éclairage à appliquer. Hors des Debug Tools, toujours le nouveau.
    static func currentMode(defaults: UserDefaults = .standard) -> Mode {
        #if DEBUG && SHOW_DEBUG_TOOLS
        return defaults.bool(forKey: debugLegacyKey) ? .cameraHeadlight : .directional
        #else
        return .directional
        #endif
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
        }
    }

    /// La lumière principale, réglée d'après `ARLightingStyle`. Elle est fixe
    /// dans le monde : elle ne suit pas le téléphone, c'est ce qui fait tourner
    /// les ombres propres sur les volumes quand on se déplace.
    static func makeKeyLight() -> SCNNode {
        let style = ArboreDesign.ARLightingStyle.self
        let light = SCNLight()
        light.type = .directional
        light.intensity = style.keyIntensity
        light.temperature = style.keyTemperature
        // Pas d'ombres portées : elles demandent une passe de rendu de plus.
        light.castsShadow = false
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
        #if DEBUG && SHOW_DEBUG_TOOLS
        // Images par seconde à l'écran, sur demande : appui long sur
        // l'interrupteur de la vue RA.
        view.showsStatistics = UserDefaults.standard.bool(forKey: ARSceneLighting.debugStatisticsKey)
        #endif
    }

    #if DEBUG && SHOW_DEBUG_TOOLS
    /// Écrit dans la console, toutes les cinq secondes, l'éclairage en cours
    /// et l'état thermique de l'appareil : c'est ce qui permet de vérifier que
    /// le nouvel éclairage ne fait pas chauffer le téléphone.
    private func startMonitoring() {
        monitor?.invalidate()
        monitor = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
            let mode = ARSceneLighting.currentMode() == .directional ? "directionnel" : "caméra"
            let thermal: String
            switch ProcessInfo.processInfo.thermalState {
            case .nominal: thermal = "nominal"
            case .fair: thermal = "tiède"
            case .serious: thermal = "chaud"
            case .critical: thermal = "critique"
            @unknown default: thermal = "inconnu"
            }
            AppLog.arSession.notice("éclairage=\(mode, privacy: .public) thermique=\(thermal, privacy: .public)")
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
