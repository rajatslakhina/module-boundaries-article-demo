import Foundation

/// A small, deliberately imperfect sample project the demo app scans live.
/// Three of its files break the rules on purpose; the rest are clean.
public enum SampleProject {
    public static let projectName = "GroceryApp"

    public static let graph = ModuleGraph(modules: [
        ModuleDescriptor(name: "CoreModels", layer: .core),
        ModuleDescriptor(name: "DesignKit", layer: .core),
        ModuleDescriptor(name: "NetworkService", layer: .service, declaredDependencies: ["CoreModels"]),
        ModuleDescriptor(name: "PersistenceService", layer: .service, declaredDependencies: ["CoreModels"]),
        ModuleDescriptor(name: "CatalogFeature", layer: .feature, declaredDependencies: ["CoreModels", "DesignKit", "NetworkService"]),
        ModuleDescriptor(name: "CartFeature", layer: .feature, declaredDependencies: ["CoreModels", "DesignKit", "PersistenceService"]),
        ModuleDescriptor(name: "GroceryApp", layer: .app, declaredDependencies: ["CatalogFeature", "CartFeature", "DesignKit", "CoreModels"])
    ])

    public static let files: [SourceFile] = [
        SourceFile(
            path: "CatalogFeature/CatalogListView.swift",
            module: "CatalogFeature",
            contents: """
            import SwiftUI
            import DesignKit
            import CoreModels

            struct CatalogListView { let items: [String] }
            """
        ),
        SourceFile(
            path: "CatalogFeature/CatalogCheckoutShortcut.swift",
            module: "CatalogFeature",
            contents: """
            import CoreModels
            import CartFeature // reaching sideways into another feature

            struct CatalogCheckoutShortcut {}
            """
        ),
        SourceFile(
            path: "CartFeature/CartStore.swift",
            module: "CartFeature",
            contents: """
            import CoreModels
            import PersistenceService
            import NetworkService

            struct CartStore {}
            """
        ),
        SourceFile(
            path: "NetworkService/RequestBuilder.swift",
            module: "NetworkService",
            contents: """
            import Foundation
            import CoreModels

            struct RequestBuilder {}
            """
        ),
        SourceFile(
            path: "CoreModels/PriceFormatterShim.swift",
            module: "CoreModels",
            contents: """
            import Foundation
            import CatalogFeature // core reaching up into a feature

            struct PriceFormatterShim {}
            """
        ),
        SourceFile(
            path: "GroceryApp/AppRoot.swift",
            module: "GroceryApp",
            contents: """
            import SwiftUI
            import CatalogFeature
            import CartFeature

            struct AppRoot {}
            """
        )
    ]

    /// Runs the validator over the sample files.
    /// The sample graph is valid by construction, so a thrown integrity
    /// error would be a library bug — surfaced loudly instead of hidden.
    public static func violations() -> [BoundaryViolation] {
        do {
            let validator = try BoundaryValidator(graph: graph)
            return validator.validate(files: files)
        } catch {
            assertionFailure("SampleProject graph must be structurally valid: \(error)")
            return []
        }
    }

    public static func agentSkillMarkdown() -> String {
        AgentSkillExporter().exportSkill(graph: graph, projectName: projectName)
    }
}
