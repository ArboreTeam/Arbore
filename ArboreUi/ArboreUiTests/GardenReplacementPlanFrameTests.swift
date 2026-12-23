//
//  GardenReplacementPlanFrameTests.swift
//  ArboreUiTests
//
//  Issue #997 — après un replacement manuel, le plan 2D doit montrer les
//  plantes et le contour dans le MÊME repère : celui de la nouvelle session.
//  Math pure : ni ARKit, ni SceneKit, ni disque.
//

import XCTest
import simd
@testable import ArboreUi

final class GardenReplacementPlanFrameTests: XCTestCase {

    private let eps: Float = 1e-3

    // MARK: - Données

    /// Ancien jardin : carré de 4 × 4 m centré sur l'origine.
    private let oldBoundary: [SIMD3<Float>] = [
        SIMD3(-2, 0, -2), SIMD3(2, 0, -2), SIMD3(2, 0, 2), SIMD3(-2, 0, 2),
    ]

    /// Relocalisation : 90° autour de Y, puis décalage de (2, 0, 3) m.
    private let rotation = simd_quatf(angle: .pi / 2, axis: SIMD3(0, 1, 0))
    private let offset = SIMD3<Float>(2, 0, 3)

    private func relocate(_ p: SIMD3<Float>) -> SIMD3<Float> {
        rotation.act(p) + offset
    }

    private var newBoundary: [SIMD3<Float>] { oldBoundary.map(relocate) }

    private func makePlant(id: String, x: Float, z: Float) -> PersistedPlant {
        PersistedPlant(
            plantID: id,
            plantName: id,
            modelURLString: "test.usdz",
            position: [x, 0, z],
            rotation: [0, 0, 0],
            scale: [1, 1, 1],
            transform: [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, x, 0, z, 1],
            upAxis: nil,
            surfaceType: "floor",
            surfaceHeight: 0
        )
    }

    private func existingScene() -> PersistedARScene {
        PersistedARScene(
            savedAt: Date(),
            plants: [],
            boundaryPoints: oldBoundary.map { [$0.x, $0.y, $0.z] },
            area: 16,
            perimeter: 16
        )
    }

    private func resolve(phase: RelocationPhase, replacement: [SIMD3<Float>],
                         replacementArea: Float = 0) -> GardenSaveBoundary.Resolved {
        GardenSaveBoundary.resolve(
            phase: phase,
            creationBoundary: [],
            creationArea: 0,
            creationPerimeter: 0,
            replacementBoundary: replacement,
            replacementArea: replacementArea,
            existing: { self.existingScene() }
        )
    }

    // MARK: - Morph

    func testMorphMovesPlantsIntoNewFrame() {
        let result = GardenMorpher.morph(
            oldPlants: [makePlant(id: "P1", x: 0, z: 0), makePlant(id: "P2", x: 1, z: 1)],
            oldBoundary: oldBoundary,
            newBoundary: newBoundary
        )
        XCTAssertEqual(result.morphedPlants.count, 2)
        let p1 = result.morphedPlants[0].newTransform.columns.3
        let p2 = result.morphedPlants[1].newTransform.columns.3
        XCTAssertEqual(p1.x, 2, accuracy: eps)
        XCTAssertEqual(p1.z, 3, accuracy: eps)
        XCTAssertEqual(p2.x, 3, accuracy: eps)
        XCTAssertEqual(p2.z, 2, accuracy: eps)
    }

    // MARK: - Contour enregistré

    func testManualReplacementSavesNewBoundary() {
        for phase in [RelocationPhase.adjusting, .completed] {
            let resolved = resolve(phase: phase, replacement: newBoundary)
            XCTAssertEqual(resolved.source, .replacement, "\(phase)")
            XCTAssertEqual(resolved.points, newBoundary.map { [$0.x, $0.y, $0.z] })
            XCTAssertEqual(resolved.area, 16, accuracy: eps)
            XCTAssertEqual(resolved.perimeter, 16, accuracy: eps)
        }
    }

    func testReplacementKeepsComputedAreaWhenGiven() {
        let resolved = resolve(phase: .adjusting, replacement: newBoundary, replacementArea: 15.5)
        XCTAssertEqual(resolved.area, 15.5, accuracy: eps)
    }

    /// « Ajouter des plantes » après un replacement repasse en `.scanning`
    /// sans effacer le contour tracé : il reste celui du jardin.
    func testAddingPlantsAfterReplacementKeepsNewBoundary() {
        XCTAssertEqual(resolve(phase: .scanning, replacement: newBoundary).source, .replacement)
    }

    /// Garde-fou : une réouverture ordinaire (relocalisée par ARKit) relit le
    /// contour existant, comme avant.
    func testOrdinaryReopenKeepsExistingBoundary() {
        let resolved = resolve(phase: .scanning, replacement: [])
        XCTAssertEqual(resolved.source, .existing)
        XCTAssertEqual(resolved.points, oldBoundary.map { [$0.x, $0.y, $0.z] })
        XCTAssertEqual(resolved.area, 16, accuracy: eps)
        XCTAssertEqual(resolved.perimeter, 16, accuracy: eps)
    }

    func testUnvalidatedOrTooShortTraceKeepsExistingBoundary() {
        XCTAssertEqual(resolve(phase: .tracingBoundary, replacement: newBoundary).source, .existing)
        XCTAssertEqual(resolve(phase: .morphingPreview, replacement: newBoundary).source, .existing)
        XCTAssertEqual(resolve(phase: .adjusting, replacement: Array(newBoundary.prefix(2))).source, .existing)
    }

    func testCreationBoundaryWins() {
        let resolved = GardenSaveBoundary.resolve(
            phase: .scanning, creationBoundary: oldBoundary, creationArea: 16, creationPerimeter: 16,
            replacementBoundary: [], replacementArea: 0, existing: { XCTFail("relu sans raison"); return nil }
        )
        XCTAssertEqual(resolved.source, .creation)
    }

    // MARK: - Plan 2D

    func testPlanCentersPlantAndKeepsPlantsInsideOutline() throws {
        let morphed = GardenMorpher.morph(
            oldPlants: [makePlant(id: "P1", x: 0, z: 0), makePlant(id: "P2", x: 1, z: 1)],
            oldBoundary: oldBoundary,
            newBoundary: newBoundary
        ).morphedPlants
        let saved = resolve(phase: .completed, replacement: newBoundary)

        let outline = GardenPlanLayout.groundBoundary(saved.points)
        let plants = morphed.map { mp in
            GardenPlanLayout.Plant(id: mp.plantId, name: mp.plantName,
                                   x: Double(mp.newTransform.columns.3.x),
                                   z: Double(mp.newTransform.columns.3.z),
                                   adultDiameter: nil)
        }
        let size = CGSize(width: 320, height: 240)
        let framing = try XCTUnwrap(GardenPlanLayout.fit(boundary: outline, plants: plants, in: size))

        let p1 = framing.project(x: plants[0].x, z: plants[0].z, in: size)
        XCTAssertEqual(p1.x, size.width / 2, accuracy: 0.5)
        XCTAssertEqual(p1.y, size.height / 2, accuracy: 0.5)

        let polygon = outline.map { framing.project(x: $0.x, z: $0.z, in: size) }
        for plant in plants {
            let point = framing.project(x: plant.x, z: plant.z, in: size)
            XCTAssertTrue(contains(polygon, point), "\(plant.id) hors du contour sur le plan")
        }
    }

    private func contains(_ polygon: [CGPoint], _ p: CGPoint) -> Bool {
        var inside = false
        var j = polygon.count - 1
        for i in polygon.indices {
            let a = polygon[i], b = polygon[j]
            if (a.y > p.y) != (b.y > p.y),
               p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x {
                inside.toggle()
            }
            j = i
        }
        return inside
    }
}
