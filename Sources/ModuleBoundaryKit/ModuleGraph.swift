import Foundation

/// The architectural layer a module belongs to.
///
/// Layers are strictly ordered. A module may only depend on modules in a
/// *lower* layer (with one same-layer exception: non-feature modules may
/// depend on same-layer siblings when explicitly declared). Feature modules
/// may never depend on other feature modules — that is the single rule that
/// keeps a modular codebase from quietly re-tangling itself.
public enum ModuleLayer: Int, Codable, CaseIterable, Sendable, Comparable, Hashable {
    case core = 0
    case service = 1
    case feature = 2
    case app = 3

    public static func < (lhs: ModuleLayer, rhs: ModuleLayer) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var displayName: String {
        switch self {
        case .core: return "Core"
        case .service: return "Service"
        case .feature: return "Feature"
        case .app: return "App"
        }
    }
}

/// A single module in the graph: its name, its layer, and the dependencies
/// its owners have explicitly agreed to.
public struct ModuleDescriptor: Codable, Hashable, Sendable {
    public let name: String
    public let layer: ModuleLayer
    public let declaredDependencies: Set<String>

    public init(name: String, layer: ModuleLayer, declaredDependencies: Set<String> = []) {
        self.name = name
        self.layer = layer
        self.declaredDependencies = declaredDependencies
    }
}

/// A structural problem with the declared graph itself — before any source
/// file is ever scanned. These are the mistakes that make every downstream
/// check meaningless, so `BoundaryValidator` refuses to trust a graph that
/// has any of them.
public enum GraphIssue: Hashable, Sendable, CustomStringConvertible {
    /// A module declares a dependency on a name that isn't in the graph.
    case unknownDependency(module: String, dependency: String)
    /// A module declares a dependency on itself.
    case selfDependency(module: String)
    /// Two descriptors share the same name.
    case duplicateModuleName(String)
    /// A dependency cycle. The path is normalized to start at the
    /// lexicographically smallest member so the same cycle always
    /// reports identically.
    case cycle(path: [String])
    /// A declared dependency that violates layering: the dependency sits in a
    /// higher layer than the module declaring it.
    case layerInversion(module: String, moduleLayer: ModuleLayer, dependency: String, dependencyLayer: ModuleLayer)
    /// A feature module declares a dependency on another feature module.
    case featureToFeatureDependency(module: String, dependency: String)

    public var description: String {
        switch self {
        case let .unknownDependency(module, dependency):
            return "\(module) declares a dependency on unknown module \(dependency)"
        case let .selfDependency(module):
            return "\(module) declares a dependency on itself"
        case let .duplicateModuleName(name):
            return "duplicate module name: \(name)"
        case let .cycle(path):
            return "dependency cycle: \(path.joined(separator: " -> "))"
        case let .layerInversion(module, moduleLayer, dependency, dependencyLayer):
            return "\(module) (\(moduleLayer.displayName)) depends upward on \(dependency) (\(dependencyLayer.displayName))"
        case let .featureToFeatureDependency(module, dependency):
            return "feature \(module) depends on feature \(dependency)"
        }
    }
}

/// The declared module graph: the single source of truth for what is allowed
/// to depend on what.
public struct ModuleGraph: Codable, Sendable {
    public let modules: [ModuleDescriptor]
    private let index: [String: ModuleDescriptor]

    public init(modules: [ModuleDescriptor]) {
        self.modules = modules
        var built: [String: ModuleDescriptor] = [:]
        for module in modules where built[module.name] == nil {
            built[module.name] = module
        }
        self.index = built
    }

    // MARK: Codable

    private enum CodingKeys: String, CodingKey {
        case modules
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decoded = try container.decode([ModuleDescriptor].self, forKey: .modules)
        self.init(modules: decoded)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(modules, forKey: .modules)
    }

    // MARK: Lookup

    public func module(named name: String) -> ModuleDescriptor? {
        index[name]
    }

    public var moduleNames: [String] {
        modules.map(\.name).sorted()
    }

    // MARK: Integrity

    /// Validates the graph's own declarations. Returns issues in a
    /// deterministic order (sorted by their descriptions) so CI diffs and
    /// agent output stay stable across runs.
    public func integrityIssues() -> [GraphIssue] {
        var issues: [GraphIssue] = []

        // Duplicates.
        var seen: Set<String> = []
        for module in modules {
            if seen.contains(module.name) {
                issues.append(.duplicateModuleName(module.name))
            }
            seen.insert(module.name)
        }

        // Per-declaration checks, in sorted module order.
        for module in modules.sorted(by: { $0.name < $1.name }) {
            for dependency in module.declaredDependencies.sorted() {
                if dependency == module.name {
                    issues.append(.selfDependency(module: module.name))
                    continue
                }
                guard let target = index[dependency] else {
                    issues.append(.unknownDependency(module: module.name, dependency: dependency))
                    continue
                }
                if module.layer == .feature && target.layer == .feature {
                    issues.append(.featureToFeatureDependency(module: module.name, dependency: dependency))
                } else if target.layer > module.layer {
                    issues.append(.layerInversion(
                        module: module.name,
                        moduleLayer: module.layer,
                        dependency: dependency,
                        dependencyLayer: target.layer
                    ))
                }
            }
        }

        issues.append(contentsOf: detectCycles())
        return issues.sorted { $0.description < $1.description }
    }

    /// Depth-first cycle detection over declared dependencies. Each distinct
    /// cycle is reported exactly once, with its path rotated so the
    /// lexicographically smallest module comes first.
    private func detectCycles() -> [GraphIssue] {
        enum Color { case white, gray, black }
        var color: [String: Color] = [:]
        for module in modules { color[module.name] = .white }

        var stack: [String] = []
        var found: Set<[String]> = []

        func visit(_ name: String) {
            guard let module = index[name] else { return }
            color[name] = .gray
            stack.append(name)
            for dependency in module.declaredDependencies.sorted() {
                guard index[dependency] != nil, dependency != name else { continue }
                switch color[dependency] {
                case .white, .none:
                    visit(dependency)
                case .gray:
                    if let start = stack.firstIndex(of: dependency) {
                        let cycle = Array(stack[start...])
                        found.insert(Self.normalize(cycle: cycle))
                    }
                case .black:
                    break
                }
            }
            stack.removeLast()
            color[name] = .black
        }

        for name in moduleNames where color[name] == .white {
            visit(name)
        }

        return found.sorted { $0.joined(separator: ",") < $1.joined(separator: ",") }
            .map { GraphIssue.cycle(path: $0) }
    }

    /// Rotates a cycle path so the smallest name leads, making equal cycles
    /// compare equal regardless of where DFS entered them.
    static func normalize(cycle: [String]) -> [String] {
        guard let smallest = cycle.min(), let start = cycle.firstIndex(of: smallest) else {
            return cycle
        }
        return Array(cycle[start...] + cycle[..<start])
    }
}
