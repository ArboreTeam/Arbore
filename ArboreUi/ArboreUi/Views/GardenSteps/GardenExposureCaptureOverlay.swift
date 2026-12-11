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
            LinearGradient(
                colors: [.black.opacity(0.62), .clear, .black.opacity(0.72)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                Text(L10n.t("GARDEN_EXPOSURE_EYEBROW").uppercased())
                    .font(ArboreFont.scaled(size: 12, weight: .bold))
                    .tracking(1.1)
                    .foregroundColor(ArboreDesign.Colors.secondaryGreen)
                    .padding(.horizontal, 16)
                    .frame(height: 38)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.top, 18)

                Spacer()

                ZStack {
                    Circle()
                        .fill(.black.opacity(0.22))
                        .frame(width: 104, height: 104)

                    Circle()
                        .stroke(.white, style: StrokeStyle(lineWidth: 3, dash: [8, 7]))
                        .frame(width: 86, height: 86)

                    Image(systemName: "sun.max.fill")
                        .font(ArboreFont.scaled(size: 31, weight: .semibold))
                        .foregroundColor(.white)
                }
                .shadow(color: .black.opacity(0.28), radius: 12)

                Spacer()

                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        Image(systemName: "location.north.fill")
                            .font(ArboreFont.scaled(size: 20, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 46, height: 46)
                            .background(ArboreDesign.Colors.primaryGreen, in: Circle())

                        Text(title)
                            .font(ArboreFont.scaled(size: 23, weight: .bold))
                            .foregroundColor(.white)
                    }

                    Text(L10n.t("GARDEN_EXPOSURE_DESCRIPTION"))
                        .font(ArboreFont.scaled(size: 15))
                        .foregroundColor(.white.opacity(0.74))
                        .fixedSize(horizontal: false, vertical: true)

                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        onCapture(motion.magneticYawRadians)
                    } label: {
                        HStack(spacing: 9) {
                            if !motion.isReady {
                                ProgressView()
                                    .tint(.white)
                            }
                            Text(L10n.t("GARDEN_EXPOSURE_CAPTURE"))
                            if motion.isReady {
                                Image(systemName: "checkmark")
                            }
                        }
                        .font(ArboreFont.scaled(size: 16, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(
                            ArboreDesign.Colors.primaryGreen.opacity(motion.isReady ? 1 : 0.55),
                            in: RoundedRectangle(cornerRadius: 17, style: .continuous)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(!motion.isReady)
                }
                .padding(20)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(.white.opacity(0.18), lineWidth: 1)
                )
                .padding(.horizontal, 14)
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
