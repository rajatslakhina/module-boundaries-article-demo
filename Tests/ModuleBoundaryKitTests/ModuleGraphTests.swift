import XCTest
@testable import ModuleBoundaryKit

final class ModuleGraphTests: XCTestCase {

    func testEmptyGraphHasNoIssues() {
        let graph = ModuleGraph(modules: [])
        XCTAssertTrue(graph.integrityIssues().isEmpty)
    }

    func testValidLayeredGraphHasNoIssues() {
        XCTAssertTrue(SampleProject.graph.integrityIssues().isEmpty)
    }

    func testUnknownDependencyIsFlagged() {
        let graph = ModuleGraph(modules: [
            ModuleDescriptor(name: "A", layer: .feature, declaredDependencies: ["Ghost"])
        ])
        let issues = graph.integrityIssues()
        XCTAssertEqual(issues, [.unknownDependency(module: "A", dependency: "Ghost")])
    }

    func testSelfDependencyIsFlagged() {
        let graph = ModuleGraph(modules: [
            ModuleDescriptor(name: "A", layer: .core, declaredDependencies: ["A"])
        ])
        XCTAssertEqual(graph.integrityIssues(), [.selfDependency(module: "A")])
    }

    func testDuplicateModuleNameIsFlagged() {
        let graph = ModuleGraph(modules: [
            ModuleDescriptor(name: "A", layer: .core),
            ModuleDescriptor(name: "A", layer: .feature)
        ])
        XCTAssertTrue(graph.integrityIssues().contains(.duplicateModuleName("A")))
    }

    func testLayerInversionInDeclarationIsFlagged() {
        let graph = ModuleGraph(modules: [
            ModuleDescriptor(name: "Low", layer: .core, declaredDependencies: ["High"]),
            ModuleDescriptor(name: "High", layer: .feature)
        ])
        let issues = graph.integrityIssues()
        XCTAssertEqual(issues.count, 1)
        guard case let .layerInversion(module, moduleLayer, dependency, dependencyLayer)? = issues.first else {
            return XCTFail("expected layerInversion, got \(issues)")
        }
        XCTAssertEqual(module, "Low")
        XCTAssertEqual(moduleLayer, .core)
        XCTAssertEqual(dependency, "High")
        XCTAssertEqual(dependencyLayer, .feature)
    }

    func testFeatureToFeatureDeclarationIsFlagged() {
        let graph = ModuleGraph(modules: [
            ModuleDescriptor(name: "FeatureA", layer: .feature, declaredDependencies: ["FeatureB"]),
            ModuleDescriptor(name: "FeatureB", layer: .feature)
        ])
        XCTAssertEqual(
            graph.integrityIssues(),
            [.featureToFeatureDependency(module: "FeatureA", dependency: "FeatureB")]
        )
    }

    func testTwoNodeCycleIsDetectedOnce() {
        let graph = ModuleGraph(modules: [
            ModuleDescriptor(name: "A", layer: .core, declaredDependencies: ["B"]),
            ModuleDescriptor(name: "B", layer: .core, declaredDependencies: ["A"])
        ])
        let cycles = graph.integrityIssues().filter {
            if case .cycle = $0 { return true } else { return false }
        }
        XCTAssertEqual(cycles, [.cycle(path: ["A", "B"])])
    }

    func testThreeNodeCyclePathIsNormalized() {
        // Declared so DFS could enter the cycle at any member; the reported
        // path must still start at the lexicographically smallest node.
        let graph = ModuleGraph(modules: [
            ModuleDescriptor(name: "C", layer: .core, declaredDependencies: ["A"]),
            ModuleDescriptor(name: "A", layer: .core, declaredDependencies: ["B"]),
            ModuleDescriptor(name: "B", layer: .core, declaredDependencies: ["C"])
        ])
        let cycles = graph.integrityIssues().filter {
            if case .cycle = $0 { return true } else { return false }
        }
        XCTAssertEqual(cycles, [.cycle(path: ["A", "B", "C"])])
    }

    func testAcyclicDiamondIsNotReportedAsCycle() {
        let graph = ModuleGraph(modules: [
            ModuleDescriptor(name: "App", layer: .app, declaredDependencies: ["Left", "Right"]),
            ModuleDescriptor(name: "Left", layer: .service, declaredDependencies: ["Base"]),
            ModuleDescriptor(name: "Right", layer: .service, declaredDependencies: ["Base"]),
            ModuleDescriptor(name: "Base", layer: .core)
        ])
        XCTAssertTrue(graph.integrityIssues().isEmpty)
    }

    func testIssueOrderIsDeterministic() {
        let graph = ModuleGraph(modules: [
            ModuleDescriptor(name: "Z", layer: .core, declaredDependencies: ["Ghost2"]),
            ModuleDescriptor(name: "A", layer: .core, declaredDependencies: ["Ghost1"])
        ])
        let first = graph.integrityIssues()
        let second = graph.integrityIssues()
        XCTAssertEqual(first, second)
        XCTAssertEqual(first.map(\.description), first.map(\.description).sorted())
    }

    func testCodableRoundTripPreservesLookup() throws {
        let data = try JSONEncoder().encode(SampleProject.graph)
        let decoded = try JSONDecoder().decode(ModuleGraph.self, from: data)
        XCTAssertEqual(decoded.moduleNames, SampleProject.graph.moduleNames)
        XCTAssertEqual(decoded.module(named: "CartFeature")?.layer, .feature)
        XCTAssertTrue(decoded.integrityIssues().isEmpty)
    }

    func testCycleNormalizationRotatesToSmallest() {
        XCTAssertEqual(ModuleGraph.normalize(cycle: ["C", "A", "B"]), ["A", "B", "C"])
        XCTAssertEqual(ModuleGraph.normalize(cycle: ["A"]), ["A"])
        XCTAssertEqual(ModuleGraph.normalize(cycle: []), [])
    }
}
