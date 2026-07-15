import XCTest
@testable import ModuleBoundaryKit

final class BoundaryValidatorTests: XCTestCase {

    private func makeValidator() throws -> BoundaryValidator {
        try BoundaryValidator(graph: SampleProject.graph)
    }

    func testValidatorRefusesBrokenGraph() {
        let broken = ModuleGraph(modules: [
            ModuleDescriptor(name: "A", layer: .core, declaredDependencies: ["B"]),
            ModuleDescriptor(name: "B", layer: .core, declaredDependencies: ["A"])
        ])
        XCTAssertThrowsError(try BoundaryValidator(graph: broken)) { error in
            guard let integrity = error as? BoundaryValidator.GraphIntegrityError else {
                return XCTFail("expected GraphIntegrityError, got \(error)")
            }
            XCTAssertFalse(integrity.issues.isEmpty)
        }
    }

    func testCleanFileProducesNoViolations() throws {
        let validator = try makeValidator()
        let file = SourceFile(
            path: "CatalogFeature/Ok.swift",
            module: "CatalogFeature",
            contents: "import SwiftUI\nimport DesignKit\nimport NetworkService\n"
        )
        XCTAssertTrue(validator.validate(files: [file]).isEmpty)
    }

    func testExternalImportsAreIgnored() throws {
        let validator = try makeValidator()
        let file = SourceFile(
            path: "CoreModels/JustSystem.swift",
            module: "CoreModels",
            contents: "import Foundation\nimport SwiftUI\nimport SomeThirdPartySDK\n"
        )
        XCTAssertTrue(validator.validate(files: [file]).isEmpty)
    }

    func testCrossFeatureImportIsError() throws {
        let validator = try makeValidator()
        let file = SourceFile(
            path: "CatalogFeature/Shortcut.swift",
            module: "CatalogFeature",
            contents: "import CartFeature\n"
        )
        let violations = validator.validate(files: [file])
        XCTAssertEqual(violations.count, 1)
        guard let violation = violations.first else { return XCTFail("missing violation") }
        XCTAssertEqual(violation.kind, .crossFeatureImport(imported: "CartFeature"))
        XCTAssertEqual(violation.severity, .error)
        XCTAssertEqual(violation.line, 1)
    }

    func testUpwardLayerImportIsError() throws {
        let validator = try makeValidator()
        let file = SourceFile(
            path: "CoreModels/Bad.swift",
            module: "CoreModels",
            contents: "import CatalogFeature\n"
        )
        let violations = validator.validate(files: [file])
        XCTAssertEqual(
            violations.first?.kind,
            .layerViolation(imported: "CatalogFeature", importedLayer: .feature, importingLayer: .core)
        )
    }

    func testUndeclaredSameOrLowerLayerImportIsError() throws {
        let validator = try makeValidator()
        // CartFeature never declared NetworkService, even though the
        // layering (feature -> service) would be legal.
        let file = SourceFile(
            path: "CartFeature/CartStore.swift",
            module: "CartFeature",
            contents: "import NetworkService\n"
        )
        let violations = validator.validate(files: [file])
        XCTAssertEqual(violations.first?.kind, .undeclaredDependency(imported: "NetworkService"))
        XCTAssertEqual(violations.first?.severity, .error)
    }

    func testDeclaredDependencyPasses() throws {
        let validator = try makeValidator()
        let file = SourceFile(
            path: "NetworkService/Ok.swift",
            module: "NetworkService",
            contents: "import CoreModels\n"
        )
        XCTAssertTrue(validator.validate(files: [file]).isEmpty)
    }

    func testFileInUnknownModuleIsError() throws {
        let validator = try makeValidator()
        let file = SourceFile(
            path: "Rogue/Rogue.swift",
            module: "RogueModule",
            contents: "import CoreModels\n"
        )
        let violations = validator.validate(files: [file])
        XCTAssertEqual(violations.count, 1)
        XCTAssertEqual(violations.first?.kind, .fileInUnknownModule)
    }

    func testTestableImportInProductionIsWarning() throws {
        let validator = try makeValidator()
        let file = SourceFile(
            path: "CatalogFeature/Sneaky.swift",
            module: "CatalogFeature",
            contents: "@testable import NetworkService\n",
            isTestTarget: false
        )
        let violations = validator.validate(files: [file])
        XCTAssertTrue(violations.contains {
            $0.kind == .testableImportInProduction(imported: "NetworkService") && $0.severity == .warning
        })
    }

    func testTestableImportInTestTargetIsAllowed() throws {
        let validator = try makeValidator()
        let file = SourceFile(
            path: "CatalogFeatureTests/Tests.swift",
            module: "CatalogFeature",
            contents: "@testable import CatalogFeature\n",
            isTestTarget: true
        )
        XCTAssertTrue(validator.validate(files: [file]).isEmpty)
    }

    func testSelfImportIsIgnored() throws {
        let validator = try makeValidator()
        let file = SourceFile(
            path: "CoreModels/SelfRef.swift",
            module: "CoreModels",
            contents: "import CoreModels\n"
        )
        XCTAssertTrue(validator.validate(files: [file]).isEmpty)
    }

    func testEmptyFileListProducesNothing() throws {
        let validator = try makeValidator()
        XCTAssertTrue(validator.validate(files: []).isEmpty)
    }

    func testViolationOrderIsDeterministic() throws {
        let validator = try makeValidator()
        let files = SampleProject.files
        let first = validator.validate(files: files)
        let second = validator.validate(files: files.reversed())
        XCTAssertEqual(first, second)
    }

    func testSampleProjectFindsExactlyThePlantedViolations() {
        let violations = SampleProject.violations()
        XCTAssertEqual(violations.count, 3)

        XCTAssertTrue(violations.contains {
            $0.kind == .crossFeatureImport(imported: "CartFeature")
                && $0.file == "CatalogFeature/CatalogCheckoutShortcut.swift"
        })
        XCTAssertTrue(violations.contains {
            $0.kind == .undeclaredDependency(imported: "NetworkService")
                && $0.file == "CartFeature/CartStore.swift"
        })
        XCTAssertTrue(violations.contains {
            $0.kind == .layerViolation(imported: "CatalogFeature", importedLayer: .feature, importingLayer: .core)
                && $0.file == "CoreModels/PriceFormatterShim.swift"
        })
    }
}
