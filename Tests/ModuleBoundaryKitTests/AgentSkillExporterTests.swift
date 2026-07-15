import XCTest
@testable import ModuleBoundaryKit

final class AgentSkillExporterTests: XCTestCase {
    private let exporter = AgentSkillExporter()

    func testExportContainsEveryModuleInSortedOrder() {
        let markdown = exporter.exportSkill(graph: SampleProject.graph, projectName: "GroceryApp")
        let names = SampleProject.graph.moduleNames

        var previousIndex = markdown.startIndex
        for name in names {
            guard let range = markdown.range(of: "| \(name) |", range: previousIndex..<markdown.endIndex) else {
                return XCTFail("module \(name) missing or out of order in export")
            }
            previousIndex = range.upperBound
        }
    }

    func testExportListsDeclaredDependencies() {
        let markdown = exporter.exportSkill(graph: SampleProject.graph, projectName: "GroceryApp")
        XCTAssertTrue(markdown.contains("| CatalogFeature | Feature | CoreModels, DesignKit, NetworkService |"))
        XCTAssertTrue(markdown.contains("| CoreModels | Core | (nothing internal) |"))
    }

    func testExportContainsTheNonNegotiableRules() {
        let markdown = exporter.exportSkill(graph: SampleProject.graph, projectName: "GroceryApp")
        XCTAssertTrue(markdown.contains("Never import one Feature module from another"))
        XCTAssertTrue(markdown.contains("Never import upward"))
        XCTAssertTrue(markdown.contains("@testable import"))
    }

    func testExportIsDeterministic() {
        let first = exporter.exportSkill(graph: SampleProject.graph, projectName: "GroceryApp")
        let second = exporter.exportSkill(graph: SampleProject.graph, projectName: "GroceryApp")
        XCTAssertEqual(first, second)
    }

    func testEmptyGraphStillProducesRulesSection() {
        let markdown = exporter.exportSkill(graph: ModuleGraph(modules: []), projectName: "Empty")
        XCTAssertTrue(markdown.contains("## Rules"))
        XCTAssertTrue(markdown.contains("# Empty — Module Boundary Rules"))
    }
}
