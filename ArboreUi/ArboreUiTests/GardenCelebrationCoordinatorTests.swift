import XCTest
@testable import ArboreUi

// GardenCelebrationCoordinatorTests
//
// La fin du parcours n'attend pas la célébration : elle se vérifie en
// arrière-plan et ne s'affiche que si l'enregistrement est confirmé à temps,
// et que la personne n'est pas déjà partie faire autre chose.

@MainActor
final class GardenCelebrationCoordinatorTests: XCTestCase {

    private typealias Context = GardenCelebrationCoordinator.UserContext

    private let candidate = GardenCelebrationCoordinator.Celebration(
        gardenId: "g1", plantCount: 2, spaceType: .terrace
    )

    /// Un contexte qui déroule une suite d'états, puis reste sur le dernier.
    private func sequence(_ states: [Context]) -> @MainActor () -> Context {
        var remaining = states
        return {
            remaining.count > 1 ? remaining.removeFirst() : remaining[0]
        }
    }

    private func confirm(_ value: Bool, after seconds: TimeInterval = 0) -> @Sendable () async -> Bool {
        return {
            if seconds > 0 { try? await Task.sleep(for: .seconds(seconds)) }
            return value
        }
    }

    // MARK: Confirmation rapide : célébration

    func testConfirmationRapideAfficheLaCelebration() async {
        let coordinator = GardenCelebrationCoordinator()
        await coordinator.verify(
            candidate, timeout: 2, pollInterval: 0.01,
            context: sequence([.idle]),
            confirm: confirm(true)
        ).value
        XCTAssertEqual(coordinator.celebration, candidate)
    }

    func testAttendQueLeParcoursAitFiniDeSeFermer() async {
        let coordinator = GardenCelebrationCoordinator()
        await coordinator.verify(
            candidate, timeout: 2, pollInterval: 0.01,
            context: sequence([.flowClosing, .flowClosing, .flowClosing, .idle]),
            confirm: confirm(true)
        ).value
        XCTAssertEqual(coordinator.celebration, candidate)
    }

    // MARK: Confirmation au-delà du délai : rien

    func testConfirmationAuDelaDuDelaiNafficheRien() async {
        let coordinator = GardenCelebrationCoordinator()
        await coordinator.verify(
            candidate, timeout: 0.1, pollInterval: 0.01,
            context: sequence([.idle]),
            confirm: confirm(true, after: 1)
        ).value
        XCTAssertNil(coordinator.celebration)

        // Et la réponse tardive ne fait rien apparaître après coup.
        try? await Task.sleep(for: .seconds(1.2))
        XCTAssertNil(coordinator.celebration)
    }

    func testLeDelaiParDefautEstDeDixSecondes() {
        XCTAssertEqual(GardenCelebrationCoordinator.defaultTimeout, 10)
    }

    // MARK: Local seulement : rien

    func testJardinGardeEnLocalSeulementNafficheRien() async {
        let coordinator = GardenCelebrationCoordinator()
        await coordinator.verify(
            candidate, timeout: 2, pollInterval: 0.01,
            context: sequence([.idle]),
            confirm: confirm(false)
        ).value
        XCTAssertNil(coordinator.celebration)
    }

    // MARK: Partie ailleurs : rien

    func testPersonnePartieAilleursNafficheRien() async {
        let coordinator = GardenCelebrationCoordinator()
        await coordinator.verify(
            candidate, timeout: 2, pollInterval: 0.01,
            context: sequence([.flowClosing, .elsewhere]),
            confirm: confirm(true, after: 0.1)
        ).value
        XCTAssertNil(coordinator.celebration)
    }

    func testRevenirApresEtrePartieNeRelanceRien() async {
        // Autre onglet puis retour avant la confirmation : c'est trop tard.
        let coordinator = GardenCelebrationCoordinator()
        await coordinator.verify(
            candidate, timeout: 2, pollInterval: 0.01,
            context: sequence([.idle, .elsewhere, .idle]),
            confirm: confirm(true, after: 0.2)
        ).value
        XCTAssertNil(coordinator.celebration)
    }

    func testLancerUnAutreParcoursAnnuleLaVerification() async {
        // Navigation poussée depuis l'accueil : la sonde reste sur `.idle`,
        // c'est l'accueil qui prévient le coordinateur.
        let coordinator = GardenCelebrationCoordinator()
        let verification = coordinator.verify(
            candidate, timeout: 2, pollInterval: 0.01,
            context: sequence([.idle]),
            confirm: confirm(true, after: 0.3)
        )
        try? await Task.sleep(for: .seconds(0.05))
        coordinator.userStartedSomethingElse()
        await verification.value
        try? await Task.sleep(for: .seconds(0.5))
        XCTAssertNil(coordinator.celebration)
    }

    // MARK: Fermeture

    func testFermerRetireLaCelebration() async {
        let coordinator = GardenCelebrationCoordinator()
        await coordinator.verify(
            candidate, timeout: 2, pollInterval: 0.01,
            context: sequence([.idle]),
            confirm: confirm(true)
        ).value
        coordinator.dismiss()
        XCTAssertNil(coordinator.celebration)
    }
}
