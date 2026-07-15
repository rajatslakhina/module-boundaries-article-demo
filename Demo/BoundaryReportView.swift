import SwiftUI
import ModuleBoundaryKit

/// Root view of the demo: scans the bundled sample project live and shows
/// the validator's verdicts, the declared module graph, and the exported
/// agent-skill markdown side by side.
struct BoundaryReportView: View {
    private let violations = SampleProject.violations()
    private let graph = SampleProject.graph
    private let skillMarkdown = SampleProject.agentSkillMarkdown()

    var body: some View {
        TabView {
            NavigationStack { violationsList }
                .tabItem { Label("Violations", systemImage: "exclamationmark.triangle") }

            NavigationStack { moduleList }
                .tabItem { Label("Modules", systemImage: "square.grid.2x2") }

            NavigationStack { skillView }
                .tabItem { Label("Agent Skill", systemImage: "doc.text") }
        }
    }

    private var violationsList: some View {
        List {
            Section {
                ForEach(Array(violations.enumerated()), id: \.offset) { _, violation in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: violation.severity == .error
                                ? "xmark.octagon.fill"
                                : "exclamationmark.triangle.fill")
                                .foregroundStyle(violation.severity == .error ? .red : .orange)
                            Text(violation.module)
                                .font(.subheadline.weight(.semibold))
                        }
                        Text(violation.description)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("\(violations.count) violation(s) in the sample project")
            } footer: {
                Text("Three files in the bundled GroceryApp sample break the rules on purpose: a cross-feature import, an undeclared dependency, and a core module importing a feature.")
            }
        }
        .navigationTitle("Boundary Report")
    }

    private var moduleList: some View {
        List {
            ForEach(ModuleLayer.allCases.reversed(), id: \.self) { layer in
                let members = graph.modules
                    .filter { $0.layer == layer }
                    .sorted { $0.name < $1.name }
                if !members.isEmpty {
                    Section(layer.displayName) {
                        ForEach(members, id: \.name) { module in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(module.name).font(.subheadline.weight(.medium))
                                Text(module.declaredDependencies.isEmpty
                                    ? "No internal dependencies"
                                    : "Depends on: " + module.declaredDependencies.sorted().joined(separator: ", "))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Module Graph")
    }

    private var skillView: some View {
        ScrollView {
            Text(skillMarkdown)
                .font(.system(.caption, design: .monospaced))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .navigationTitle("Exported Agent Skill")
    }
}
