import Foundation

/// One `import` statement found in a Swift source file.
public struct ScannedImport: Hashable, Sendable {
    /// The top-level module name (`import struct Foo.Bar` scans as `Foo`).
    public let module: String
    /// 1-based line number where the import appears.
    public let line: Int
    /// Whether the import was marked `@testable`.
    public let isTestable: Bool

    public init(module: String, line: Int, isTestable: Bool) {
        self.module = module
        self.line = line
        self.isTestable = isTestable
    }
}

/// Scans Swift source text for import statements.
///
/// Deliberately a lexical scanner, not a SwiftSyntax pass: it has zero
/// dependencies, runs anywhere (including inside a CI step or an agent
/// skill with no toolchain), and import statements are grammatically simple
/// enough that line-level scanning with comment tracking is sufficient.
/// The one conservative choice: imports inside `#if` blocks are still
/// counted — a conditionally-compiled boundary violation is still a
/// boundary violation on the platform where it compiles.
public struct ImportScanner: Sendable {
    public init() {}

    private static let pattern = #"^\s*(@testable\s+)?import\s+(?:(?:struct|class|enum|protocol|typealias|func|var|let)\s+)?([A-Za-z_][A-Za-z0-9_]*)"#

    public func scan(source: String) -> [ScannedImport] {
        guard let regex = try? NSRegularExpression(pattern: Self.pattern) else {
            // The pattern is a compile-time constant; if it ever fails to
            // build we return no imports rather than trapping.
            return []
        }

        var results: [ScannedImport] = []
        var blockCommentDepth = 0

        let lines = source.components(separatedBy: "\n")
        for (offset, rawLine) in lines.enumerated() {
            let lineNumber = offset + 1
            let (codePortion, newDepth) = Self.stripComments(from: rawLine, blockDepth: blockCommentDepth)
            blockCommentDepth = newDepth
            guard !codePortion.isEmpty else { continue }

            let range = NSRange(codePortion.startIndex..<codePortion.endIndex, in: codePortion)
            guard let match = regex.firstMatch(in: codePortion, range: range) else { continue }

            let isTestable = match.range(at: 1).location != NSNotFound
            guard let moduleRange = Range(match.range(at: 2), in: codePortion) else { continue }

            results.append(ScannedImport(
                module: String(codePortion[moduleRange]),
                line: lineNumber,
                isTestable: isTestable
            ))
        }
        return results
    }

    /// Removes comment content from a single line, tracking nested block
    /// comments (Swift block comments nest) across lines. Returns the code
    /// portion of the line and the block-comment depth after the line.
    static func stripComments(from line: String, blockDepth: Int) -> (code: String, depth: Int) {
        var depth = blockDepth
        var code = ""
        let characters = Array(line)
        var i = 0

        while i < characters.count {
            let hasNext = i + 1 < characters.count
            if depth > 0 {
                if hasNext && characters[i] == "*" && characters[i + 1] == "/" {
                    depth -= 1
                    i += 2
                } else if hasNext && characters[i] == "/" && characters[i + 1] == "*" {
                    depth += 1
                    i += 2
                } else {
                    i += 1
                }
                continue
            }
            if hasNext && characters[i] == "/" && characters[i + 1] == "/" {
                break // rest of line is a comment
            }
            if hasNext && characters[i] == "/" && characters[i + 1] == "*" {
                depth += 1
                i += 2
                continue
            }
            code.append(characters[i])
            i += 1
        }
        return (code, depth)
    }
}
