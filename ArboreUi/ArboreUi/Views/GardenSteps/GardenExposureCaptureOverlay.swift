import CoreMotion
import SwiftUI
import UIKit

/// Étape très courte affichée au-dessus de la caméra une fois les dimensions
/// prises. Elle ne concerne pas les jardins extérieurs.
struct GardenExposureCaptureOverlay: View {
    let spaceType: GardenSpaceType
    let onCapture: (Double?) -> Void

    @StateObject private var motion = GardenExposureMotionController()

    var body: some View {
        ZStack {
            // L'image s'assombrit pour laisser lire la cible : la carte et la
            // capsule, elles, sont en texte foncé sur verre clair.
            ArboreDesign.Colors.textPrimaryLight.opacity(0.4)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            VStack(spacing: 0) {
                Text(L10n.t("GARDEN_EXPOSURE_EYEBROW"))
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(ArboreDesign.Colors.textPrimary)
                    .padding(.horizontal, 14)
                    .frame(height: 32)
                    .arLightGlass(Capsule())
                    .padding(.top, 18)

                Spacer()

                ZStack {
                    Circle()
                        .stroke(ArboreDesign.Colors.cardLight, style: StrokeStyle(lineWidth: 3, dash: [8, 7]))
                        .frame(width: 86, height: 86)

                    Image(systemName: "sun.max.fill")
                        .font(.system(size: 31, weight: .semibold))
                        .foregroundStyle(ArboreDesign.Colors.cardLight)
                }
                .shadow(color: .black.opacity(0.28), radius: 12)
                .accessibilityHidden(true)

                Spacer()

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        ArboreIcon(ArboreIcons.soleilPlein, size: 42)
                            .accessibilityHidden(true)

                        Text(title)
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(ArboreDesign.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Text(L10n.t("GARDEN_EXPOSURE_DESCRIPTION"))
                        .font(.system(size: 13, design: .rounded))
                        .foregroundStyle(ArboreDesign.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        onCapture(motion.magneticYawRadians)
                    } label: {
                        HStack(spacing: 8) {
                            if motion.isReady {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 13, weight: .bold))
                                    .accessibilityHidden(true)
                            } else {
                                ProgressView().tint(ArboreDesign.Colors.cardLight)
                            }
                            Text(L10n.t("GARDEN_EXPOSURE_CAPTURE"))
                        }
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(ArboreDesign.Colors.cardLight)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(
                            ArboreDesign.Colors.primaryButton.opacity(motion.isReady ? 1 : 0.55),
                            in: RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(!motion.isReady)
                    .padding(.top, 4)
                }
                .padding(14)
                .arLightGlass(RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous))
                .padding(.horizontal, 12)
                .padding(.bottom, 14)
            }
        }
        .onAppear { motion.start() }
        .onDisappear { motion.stop() }
    }

    private var title: String {
        switch spaceType {
        case .interior:
            return L10n.t("GARDEN_EXPOSURE_INTERIOR_TITLE")
        case .balcony:
            return L10n.t("GARDEN_EXPOSURE_BALCONY_TITLE")
        case .terrace:
            return L10n.t("GARDEN_EXPOSURE_TERRACE_TITLE")
        case .garden:
            return ""
        }
    }
}

@MainActor
private final class GardenExposureMotionController: ObservableObject {
    @Published private(set) var magneticYawRadians: Double?
    @Published private(set) var isReady = false

    private let manager = CMMotionManager()

    func start() {
        guard manager.isDeviceMotionAvailable else {
            // L'exposition lumineuse reste capturable sur un appareil sans
            // mouvement disponible, mais l'orientation sera absente.
            isReady = true
            return
        }
        let available = CMMotionManager.availableAttitudeReferenceFrames()
        let reference: CMAttitudeReferenceFrame = available.contains(.xMagneticNorthZVertical)
            ? .xMagneticNorthZVertical
            : .xArbitraryCorrectedZVertical

        manager.deviceMotionUpdateInterval = 0.12
        manager.showsDeviceMovementDisplay = true
        manager.startDeviceMotionUpdates(using: reference, to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            // `heading` est directement exprimé dans [0, 360) par rapport au
            // nord magnétique avec le repère xMagneticNorthZVertical. Il est
            // plus explicite et plus stable ici que l'angle d'Euler `yaw`.
            self.magneticYawRadians = motion.heading >= 0
                ? motion.heading * .pi / 180
                : nil
            // Empêche surtout la validation dans les toutes premières
            // millisecondes, avant que la boussole ait fourni sa valeur.
            self.isReady = true
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
    }
}
