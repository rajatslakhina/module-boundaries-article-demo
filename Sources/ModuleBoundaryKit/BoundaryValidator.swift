import Foundation

/// A Swift source file presented for validation, tagged with the module it
/// belongs to.
public struct SourceFile: Hashable, Sendable {
    public let path: String
    public let module: String
    public let contents: String
    public let isTestTarget: Bool

    public init(path: String, module: String, contents: String, isTestTarget: Bool = false) {
        self.path = path
        self.module = module
        self.contents = contents
        self.isTestTarget = isTestTarget
    }
}

/// How bad a violation is. `error` means the dependency edge is forbidden;
/// `warning` means it's legal but suspicious.
public enum ViolationSeverity: Int, Sendable, Comparable, Hashable {
    case warning = 0
    case error = 1

    public static func < (lhs: ViolationSeverity, rhs: ViolationSeverity) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// A single boundary violation found in a source file.
public struct BoundaryViolation: Hashable, Sendable, CustomStringConvertible {
    public enum Kind: Hashable, Sendable {
        /// The import targets a declared module the importer never declared
        /// a dependency on.
        case undeclaredDependency(imported: String)
        /// A feature module imports another feature module.
        case crossFeatureImport(imported: String)
        /// The import points at a module in a higher layer.
        case layerViolation(imported: String, importedLayer: ModuleLayer, importingLayer: ModuleLayer)
        /// `@testable import` appearing outside a test target.
        case testableImportInProduction(imported: String)
        /// The file claims to belong to a module the graph doesn't know.
        case fileInUnknownModule
    }

    public let kind: Kind
    public let severity: ViolationSeverity
    public let module: String
    public let file: String
    public let line: Int

    public var description: String {
        let detail: String
        switch kind {
        case let .undeclaredDependency(imported):
            detail = "imports \(imported) without declaring the dependency"
        case let .crossFeatureImport(imported):
            detail = "feature imports feature \(imported)"
        case let .layerViolation(imported, importedLayer, importingLayer):
            detail = "\(importingLayer.displayName) layer imports \(imported) in the \(importedLayer.displayName) layer above it"
        case let .testableImportInProduction(imported):
            detail = "@testable import \(imported) outside a test target"
        case .fileInUnknownModule:
            detail = "file belongs to a module the graph doesn't declare"
        }
        return "\(file):\(line) [\(module)] \(detail)"
    }
}

/// Validates scanned source files against a declared `ModuleGraph`.
///
/// Design decisions, stated so a reviewer (human or agent) can disagree
/// with them explicitly rather than discover them by surprise:
///
/// - Imports of modules the graph doesn't declare (SwiftUI, Foundation,
///   third-party packages) are treated as external and ignored. The graph
///   governs *internal* boundaries; external policy belongs to a package
///   manifest, not this validator.
/// - An undeclared internal dependency is an error even when layering would
///   permit it. Declaration is the contract; layering is the ceiling.
/// - The validator refuses to run against a graph whose own declarations are
///   broken (`GraphIntegrityError`), because every verdict it produced would
///   be built on a lie.
public struct BoundaryValidator: Sendable {
    public struct GraphIntegrityError: Error, Sendable {
        public let issues: [GraphIssue]
    }

    public let graph: ModuleGraph
    private let scanner = ImportScanner()

    public init(graph: ModuleGraph) throws {
        let issues = graph.integrityIssues()
        guard issues.isEmpty else {
            throw GraphIntegrityError(issues: issues)
        }
        self.graph = graph
    }

    /// Validates the given files. Output order is deterministic:
    /// sorted by file path, then line, then description.
    public func validate(files: [SourceFile]) -> [BoundaryViolation] {
        var violations: [BoundaryViolation] = []

        for file in files {
            guard let owner = graph.module(named: file.module) else {
                violations.append(BoundaryViolation(
                    kind: .fileInUnknownModule,
                    severity: .error,
                    module: file.module,
                    file: file.path,
                    line: 1
                ))
                continue
            }

            for scanned in scanner.scan(source: file.contents) {
                if scanned.isTestable && !file.isTestTarget {
                    violations.append(BoundaryViolation(
                        kind: .testableImportInProduction(imported: scanned.module),
                        severity: .warning,
                        module: file.module,
                        file: file.path,
                        line: scanned.line
                    ))
                }

                // External modules are out of scope.
                guard let imported = graph.module(named: scanned.module) else { continue }
                // Importing your own module (e.g. in tests) is fine.
                guard imported.name != owner.name else { continue }

                if owner.layer == .feature && imported.layer == .feature {
                    violations.append(BoundaryViolation(
                        kind: .crossFeatureImport(imported: imported.name),
                        severity: .error,
                        module: file.module,
                        file: file.path,
                        line: scanned.line
                    ))
                    continue
                }

                if imported.layer > owner.layer {
                    violations.append(BoundaryViolation(
                        kind: .layerViolation(
                            imported: imported.name,
                            importedLayer: imported.layer,
                            importingLayer: owner.layer
                        ),
                        severity: .error,
                        module: file.module,
                        file: file.path,
                        line: scanned.line
                    ))
                    continue
                }

                if !owner.declaredDependencies.contains(imported.name) {
                    // Test targets may import their own module's declared
                    // dependencies transitively in practice; we still hold
                    // them to the declared contract for imports of *other*
                    // modules, which keeps test code honest too.
                    violations.append(BoundaryViolation(
                        kind: .undeclaredDependency(imported: imported.name),
                        severity: .error,
                        module: file.module,
                        file: file.path,
                        line: scanned.line
                    ))
                }
            }
        }

        return violations.sorted {
            if $0.file != $1.file { return $0.file < $1.file }
            if $0.line != $1.line { return $0.line < $1.line }
            return $0.description < $1.description
        }
    }
}
