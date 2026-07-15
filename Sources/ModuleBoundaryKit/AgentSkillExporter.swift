import Foundation

/// Renders a `ModuleGraph` into a markdown "skill" document an AI coding
/// agent can load as context — the same rules the validator enforces,
/// written for a reader that generates code instead of reviewing it.
///
/// The output is fully deterministic (sorted modules, sorted dependencies)
/// so committing it produces stable diffs: when the graph changes, the diff
/// of the skill file *is* the architecture review.
public struct AgentSkillExporter: Sendable {
    public init() {}

    public func exportSkill(graph: ModuleGraph, projectName: String) -> String {
        var lines: [String] = []
        lines.append("# \(projectName) — Module Boundary Rules")
        lines.append("")
        lines.append("You are contributing code to \(projectName). These boundaries are")
        lines.append("enforced by `ModuleBoundaryKit` in CI. Code that violates them will")
        lines.append("not merge, so follow them at generation time, not review time.")
        lines.append("")
        lines.append("## Modules")
        lines.append("")
        lines.append("| Module | Layer | May import |")
        lines.append("|--------|-------|------------|")

        for module in graph.modules.sorted(by: { $0.name < $1.name }) {
            let deps = module.declaredDependencies.isEmpty
                ? "(nothing internal)"
                : module.declaredDependencies.sorted().joined(separator: ", ")
            lines.append("| \(module.name) | \(module.layer.displayName) | \(deps) |")
        }

        lines.append("")
        lines.append("## Rules")
        lines.append("")
        lines.append("1. Only import internal modules listed in the \"May import\" column.")
        lines.append("   Needing a new dependency is an architecture decision — stop and")
        lines.append("   ask, do not add the import.")
        lines.append("2. Never import one Feature module from another. Shared behavior")
        lines.append("   moves down into a Service or Core module first.")
        lines.append("3. Never import upward: Core must not know Services, Services must")
        lines.append("   not know Features, Features must not know the App target.")
        lines.append("4. `@testable import` belongs in test targets only.")
        lines.append("5. External packages (SwiftUI, Foundation, third-party) are governed")
        lines.append("   by the package manifest, not by these rules.")
        lines.append("")
        lines.append("## When adding a new type")
        lines.append("")
        lines.append("Place it in the lowest layer that can express it without importing")
        lines.append("upward. If two Features need it, it is not Feature code.")
        lines.append("")

        return lines.joined(separator: "\n")
    }
}
