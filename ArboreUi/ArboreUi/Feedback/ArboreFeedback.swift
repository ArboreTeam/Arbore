import AVFoundation
import CoreHaptics
import Foundation
import os
import UIKit

// Les retours haptiques d'Arbore, et leur seule source (UI Kit v0.18, section 8
// « Gratification et retours »).
//
// Un écran demande un JETON (`ArboreFeedback.shared.play(.plantePosee)`),
// jamais une vibration précise. Le barème qui relie chaque jeton à son retour
// vit ici et nulle part ailleurs : même principe que `ARGuideStyle` pour la RA.
// Aucun générateur haptique n'est créé dans un écran ; un contrôle de la CI le
// vérifie (`scripts/check-feedback-central.py`).
//
// Cinq niveaux, distingués par le rythme plutôt que par la force :
//   0 · rien        aucun jeton : le toast, la consigne, annuler et rétablir,
//                   la rotation ne vibrent pas ;
//   1 · sélection   choix, suggestion cochée, plante sélectionnée, déplacée,
//                   coin ajouté, plante posée ;
//   2 · validation  tracé validé, exposition, enregistré, rappel activé ;
//   3 · refus       refus (avertissement), échec (erreur) ;
//   4 · jalon       jardin créé (motif Core Haptics).
//
// Aucune information ne passe par la seule vibration : chaque écran qui joue un
// jeton montre aussi ce qui s'est passé, et annonce les refus à VoiceOver.

/// Un moment de l'app qui mérite un retour. Exactement les lignes du barème.
enum ArboreFeedbackToken: String, CaseIterable {
    // Niveau 1 · sélection
    case choix
    case suggestionCochee
    case planteSelectionnee
    case planteDeplacee
    case coinAjoute
    case plantePosee
    // Niveau 2 · validation
    case traceValide
    case exposition
    case enregistre
    case rappelActive
    // Niveau 3 · refus
    case refus
    case echec
    // Niveau 4 · jalon
    case jardinCree

    /// Le retour iOS du barème.
    var kind: ArboreFeedbackKind {
        switch self {
        case .choix, .suggestionCochee, .planteSelectionnee: return .selection
        case .planteDeplacee, .coinAjoute: return .impact(.light)
        case .plantePosee: return .impact(.medium)
        case .traceValide, .exposition, .enregistre, .rappelActive: return .notification(.success)
        case .refus: return .notification(.warning)
        case .echec: return .notification(.error)
        case .jardinCree: return .pattern
        }
    }

    /// Le niveau du barème, de 1 à 4.
    var level: Int {
        switch self {
        case .choix, .suggestionCochee, .planteSelectionnee, .planteDeplacee, .coinAjoute, .plantePosee: return 1
        case .traceValide, .exposition, .enregistre, .rappelActive: return 2
        case .refus, .echec: return 3
        case .jardinCree: return 4
        }
    }

    /// Délai minimum entre deux retours du même jeton. Un geste rapide et
    /// répété ne doit pas devenir un bourdonnement : 50 ms pour un choix,
    /// une seconde pour un refus (toucher sans surface en rafale).
    var minimumInterval: TimeInterval {
        switch self {
        case .choix: return 0.05
        case .refus: return 1.0
        default: return 0
        }
    }

    /// Vrai pour un jeton qui ne se joue qu'une fois par clé (jardin créé :
    /// une fois par jardin, même si l'écran réapparaît).
    var oncePerKey: Bool { self == .jardinCree }

    /// Le son associé, quand il existera. Aucun fichier pour l'instant : le
    /// son viendra après les vibrations, accordé à leur rythme, dans une
    /// session audio « ambient » (voir `ArboreFeedbackSound`).
    var soundName: String? { nil }
}

/// Le retour physique demandé au téléphone.
enum ArboreFeedbackKind: Equatable {
    enum Weight: Equatable { case light, medium }
    enum Outcome: Equatable { case success, warning, error }

    case selection
    case impact(Weight)
    case notification(Outcome)
    /// Motif Core Haptics sur mesure, repli `.notification(.success)`.
    case pattern
}

/// Ce qu'il est advenu d'une demande, pour le journal et les tests.
enum ArboreFeedbackResult: Equatable {
    case played
    /// Le réglage « Vibrations » de l'app est coupé.
    case skippedDisabled
    /// Trop tôt après le même jeton.
    case skippedInterval
    /// Jeton à usage unique, déjà joué pour cette clé.
    case skippedAlreadyPlayed
}

/// Ce qui produit réellement la vibration. Remplacé par un double dans les tests.
protocol ArboreHapticPlayer: AnyObject {
    func prepare(_ kind: ArboreFeedbackKind)
    func play(_ kind: ArboreFeedbackKind)
}

/// Le point central.
final class ArboreFeedback {

    static let shared = ArboreFeedback()

    /// Clé du réglage « Vibrations » (Profil › Accessibilité), activé par défaut.
    static let vibrationsEnabledKey = "arbore.feedback.vibrations"

    private let player: ArboreHapticPlayer
    private let defaults: UserDefaults
    private let now: () -> Date
    private let lock = NSLock()
    private var lastPlayed: [ArboreFeedbackToken: Date] = [:]
    private var playedKeys: Set<String> = []

    #if DEBUG
    private static let log = Logger(subsystem: "com.arboreteam.arbore", category: "Feedback")
    #endif

    init(
        player: ArboreHapticPlayer = SystemHapticPlayer(),
        defaults: UserDefaults = .standard,
        now: @escaping () -> Date = Date.init
    ) {
        self.player = player
        self.defaults = defaults
        self.now = now
    }

    /// Vrai sauf si l'utilisateur a coupé les vibrations dans l'app. iOS a son
    /// propre réglage, que le système applique de toute façon.
    var vibrationsEnabled: Bool {
        defaults.object(forKey: Self.vibrationsEnabledKey) as? Bool ?? true
    }

    /// Réveille le moteur haptique au DÉBUT d'un geste fréquent (toucher en RA,
    /// glisser, ajout de coin), pour que le retour tombe sans latence à la fin.
    /// Sans effet si les vibrations sont coupées.
    func prepare(_ token: ArboreFeedbackToken) {
        guard vibrationsEnabled else { return }
        player.prepare(token.kind)
    }

    /// Joue le retour d'un jeton, s'il doit l'être.
    ///
    /// - Parameter key: pour un jeton à usage unique (`jardinCree`), ce qui
    ///   l'identifie : l'identifiant du jardin.
    @discardableResult
    func play(_ token: ArboreFeedbackToken, key: String? = nil) -> ArboreFeedbackResult {
        let result = decide(token, key: key)
        if result == .played {
            player.play(token.kind)
        }
        #if DEBUG
        let cle = key ?? "-"
        switch result {
        case .played:
            Self.log.debug("jeton \(token.rawValue, privacy: .public) joué (clé \(cle, privacy: .public))")
        case .skippedDisabled:
            Self.log.debug("jeton \(token.rawValue, privacy: .public) ignoré : vibrations coupées dans l'app")
        case .skippedInterval:
            Self.log.debug("jeton \(token.rawValue, privacy: .public) ignoré : délai minimum")
        case .skippedAlreadyPlayed:
            Self.log.debug("jeton \(token.rawValue, privacy: .public) ignoré : déjà joué pour \(cle, privacy: .public)")
        }
        #endif
        return result
    }

    /// La décision seule, sans jouer : délais, usage unique, réglage.
    private func decide(_ token: ArboreFeedbackToken, key: String?) -> ArboreFeedbackResult {
        lock.lock(); defer { lock.unlock() }
        guard vibrationsEnabled else { return .skippedDisabled }
        let instant = now()
        if token.oncePerKey {
            let cle = "\(token.rawValue)|\(key ?? "")"
            if playedKeys.contains(cle) { return .skippedAlreadyPlayed }
            playedKeys.insert(cle)
        }
        if let precedent = lastPlayed[token], instant.timeIntervalSince(precedent) < token.minimumInterval {
            return .skippedInterval
        }
        lastPlayed[token] = instant
        return .played
    }
}

/// Le lecteur réel : générateurs UIKit gardés en vie, Core Haptics pour le
/// motif. C'est le seul endroit de l'app qui crée un générateur.
final class SystemHapticPlayer: ArboreHapticPlayer {

    private let selection = UISelectionFeedbackGenerator()
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let medium = UIImpactFeedbackGenerator(style: .medium)
    private let notification = UINotificationFeedbackGenerator()
    private let pattern = ArboreHapticPattern()

    func prepare(_ kind: ArboreFeedbackKind) {
        onMain { [self] in
            switch kind {
            case .selection: selection.prepare()
            case .impact(.light): light.prepare()
            case .impact(.medium): medium.prepare()
            case .notification: notification.prepare()
            case .pattern: pattern.prepare(); notification.prepare()
            }
        }
    }

    func play(_ kind: ArboreFeedbackKind) {
        onMain { [self] in
            switch kind {
            case .selection: selection.selectionChanged()
            case .impact(.light): light.impactOccurred()
            case .impact(.medium): medium.impactOccurred()
            case .notification(.success): notification.notificationOccurred(.success)
            case .notification(.warning): notification.notificationOccurred(.warning)
            case .notification(.error): notification.notificationOccurred(.error)
            case .pattern:
                if !pattern.play() { notification.notificationOccurred(.success) }
            }
        }
    }

    private func onMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
    }
}

/// Le motif Core Haptics du jalon (`jardinCree.ahap`).
///
/// Le matériel est testé (`supportsHaptics`) ; le moteur est relancé quand iOS
/// l'arrête (`stoppedHandler`) ou le réinitialise (`resetHandler`). En cas de
/// doute, `play()` rend `false` et l'appelant se replie sur `.success`.
final class ArboreHapticPattern {

    static let resourceName = "jardinCree"

    private var engine: CHHapticEngine?
    private var needsStart = true

    var isSupported: Bool { CHHapticEngine.capabilitiesForHardware().supportsHaptics }

    func prepare() {
        guard isSupported else { return }
        _ = startEngineIfNeeded()
    }

    /// Joue le motif. Rend `false` s'il n'a pas pu l'être.
    @discardableResult
    func play() -> Bool {
        guard isSupported,
              let url = Self.patternURL(),
              let engine = startEngineIfNeeded() else { return false }
        do {
            try engine.playPattern(from: url)
            return true
        } catch {
            needsStart = true
            return false
        }
    }

    static func patternURL(in bundle: Bundle = .main) -> URL? {
        bundle.url(forResource: resourceName, withExtension: "ahap")
    }

    private func startEngineIfNeeded() -> CHHapticEngine? {
        if engine == nil {
            guard let created = try? CHHapticEngine() else { return nil }
            created.playsHapticsOnly = true
            created.isAutoShutdownEnabled = true
            created.stoppedHandler = { [weak self] _ in
                // Arrêté par iOS (passage en arrière-plan, appel, inactivité) :
                // relancé au prochain jeu.
                self?.needsStart = true
            }
            created.resetHandler = { [weak self] in
                // Le serveur haptique a redémarré : le moteur doit être relancé.
                self?.needsStart = true
                try? self?.engine?.start()
                self?.needsStart = false
            }
            engine = created
        }
        if needsStart {
            do {
                try engine?.start()
                needsStart = false
            } catch {
                return nil
            }
        }
        return engine
    }
}

/// La place du son, préparée mais inactive : aucun fichier n'existe encore.
///
/// Quand les sons arriveront : session « ambient », qui respecte le mode
/// silencieux et ne coupe pas la musique de l'utilisateur ; vibration et son
/// lancés ensemble, la vibration jamais après le son ; un interrupteur « Sons »
/// dans Profil › Accessibilité. Rien ici n'active la session aujourd'hui.
enum ArboreFeedbackSound {

    /// La catégorie que la session audio prendra.
    static let category: AVAudioSession.Category = .ambient

    /// Prépare la catégorie sans activer la session. Aucun appelant pour
    /// l'instant.
    static func configureAmbientSession(_ session: AVAudioSession = .sharedInstance()) {
        try? session.setCategory(category, mode: .default, options: [.mixWithOthers])
    }
}
