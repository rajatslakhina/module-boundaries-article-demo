import XCTest
@testable import ModuleBoundaryKit

final class ImportScannerTests: XCTestCase {
    private let scanner = ImportScanner()

    func testPlainImport() {
        let imports = scanner.scan(source: "import Foundation\n")
        XCTAssertEqual(imports, [ScannedImport(module: "Foundation", line: 1, isTestable: false)])
    }

    func testTestableImport() {
        let imports = scanner.scan(source: "@testable import MyKit")
        XCTAssertEqual(imports, [ScannedImport(module: "MyKit", line: 1, isTestable: true)])
    }

    func testSubmoduleImportScansTopLevelModule() {
        let imports = scanner.scan(source: "import struct Foundation.URL")
        XCTAssertEqual(imports.first?.module, "Foundation")
    }

    func testLineNumbersAreOneBased() {
        let source = """
        // header

        import First
        struct S {}
        import Second
        """
        let imports = scanner.scan(source: source)
        XCTAssertEqual(imports.map(\.line), [3, 5])
        XCTAssertEqual(imports.map(\.module), ["First", "Second"])
    }

    func testLineCommentIsIgnored() {
        let imports = scanner.scan(source: "// import Hidden\nimport Real")
        XCTAssertEqual(imports.map(\.module), ["Real"])
    }

    func testBlockCommentSpanningLinesIsIgnored() {
        let source = """
        /*
        import Hidden
        */
        import Real
        """
        let imports = scanner.scan(source: source)
        XCTAssertEqual(imports.map(\.module), ["Real"])
    }

    func testNestedBlockCommentsAreTracked() {
        // Swift block comments nest; a naive scanner exits at the first */.
        let source = """
        /* outer /* inner */
        import StillHidden
        */
        import Real
        """
        let imports = scanner.scan(source: source)
        XCTAssertEqual(imports.map(\.module), ["Real"])
    }

    func testImportInsideConditionalCompilationIsCounted() {
        // Documented conservative behavior: a violation behind #if is still
        // a violation on the platform where it compiles.
        let source = """
        #if os(iOS)
        import UIKitBridge
        #endif
        """
        let imports = scanner.scan(source: source)
        XCTAssertEqual(imports.map(\.module), ["UIKitBridge"])
    }

    func testEmptySourceYieldsNothing() {
        XCTAssertTrue(scanner.scan(source: "").isEmpty)
    }

    func testSourceWithoutImportsYieldsNothing() {
        XCTAssertTrue(scanner.scan(source: "struct S { let x = 1 }").isEmpty)
    }

    func testTrailingLineCommentAfterImportStillScans() {
        let imports = scanner.scan(source: "import Real // pulls in the model layer")
        XCTAssertEqual(imports.map(\.module), ["Real"])
    }

    func testIndentedImportIsScanned() {
        let imports = scanner.scan(source: "    import Indented")
        XCTAssertEqual(imports.map(\.module), ["Indented"])
    }
}
