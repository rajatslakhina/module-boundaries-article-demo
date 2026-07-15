# ModuleBoundaryKit — module boundaries your CI *and* your AI agent both read

A small, fully tested Swift library that treats a modular iOS codebase's
dependency rules as data: declare the module graph once, then consume it twice —
as a **CI boundary validator** that fails merges on violations, and as an
**exported agent skill** that AI coding assistants load as context so they follow
the same rules at generation time instead of getting corrected at review time.

![One source of truth, two consumers: the declared ModuleGraph feeds the BoundaryValidator (CI gate — violation means no merge) and the AgentSkillExporter (SKILL.md in agent context — rules obeyed at generation time)](article-assets/diagram.png)

Article: [Your Module Boundaries Have a Second Reader Now — and It Isn't Human](https://medium.com/p/227cddd691ad)

## What's inside

- **`ModuleGraph`** — modules, layers (`Core → Service → Feature → App`), and
  explicitly declared dependencies. Validates its *own* declarations first:
  cycles (with normalized, deterministic cycle paths), layer inversions,
  feature-to-feature dependencies, self/unknown/duplicate declarations.
- **`ImportScanner`** — a zero-dependency lexical scanner for Swift `import`
  statements. Handles `@testable`, submodule imports (`import struct Foo.Bar`),
  line comments, and *nested* block comments (Swift block comments nest — a
  naive scanner exits at the first `*/`). Deliberately not SwiftSyntax: import
  grammar is simple enough that a lexical pass runs anywhere, including in a
  CI step or agent skill with no toolchain.
- **`BoundaryValidator`** — checks scanned files against the graph. Errors:
  cross-feature imports, upward layer imports, undeclared internal
  dependencies. Warning: `@testable import` outside a test target. External
  modules (SwiftUI, Foundation, third-party) are out of scope by design.
  Refuses to run against a structurally broken graph.
- **`AgentSkillExporter`** — renders the same graph as deterministic markdown
  for an AI coding agent's context. Because output is fully sorted, committing
  the skill file means **the diff of the skill file is the architecture review**.
- **`SampleProject`** — a small grocery-app module graph with three violations
  planted on purpose; the demo app scans it live.

```swift
let validator = try BoundaryValidator(graph: graph)   // throws if the graph itself is broken
let violations = validator.validate(files: changedFiles)
// CatalogFeature/CatalogCheckoutShortcut.swift:2 [CatalogFeature] feature imports feature CartFeature

let skill = AgentSkillExporter().exportSkill(graph: graph, projectName: "GroceryApp")
// -> markdown table of modules + the five non-negotiable rules, ready for .claude/skills/
```

## How to run it

1. Clone this repo (everything is in this one repo — no second repo to fetch).
2. Open `Demo/Demo.xcodeproj` in Xcode.
3. Pick any iOS Simulator and **Build & Run** — no other setup.

The demo app has three tabs: **Violations** (the live boundary report over the
sample project), **Modules** (the declared graph by layer), and **Agent Skill**
(the exported markdown, exactly as an agent would read it).

The app target consumes the library through a local Swift Package reference
(`XCLocalSwiftPackageReference`, relative path `..`), so the clone-open-run
loop has no external dependency resolution at all.

## Verification — what was actually run, and what wasn't

- `swift build` and `swift test` were run for real on Swift 6.0.3 (Linux):
  **44/44 tests passing, zero warnings.** Coverage includes cycle detection and
  path normalization, layer-inversion and feature-to-feature declarations,
  nested-block-comment scanning, `@testable` handling, determinism of both the
  validator output and the exported skill, and the three planted sample
  violations being found exactly.
- `project.pbxproj` was hand-authored and verified structurally: brace/paren
  balanced, all 21 object IDs cross-referenced with zero dangling references,
  scheme XML validated, demo sources pass `swiftc -parse`.
- **The demo app was NOT launched on an iOS Simulator before publishing.** This
  repo was produced by an unattended scheduled automation run, and computer-use
  access (Xcode/Simulator) is hard-blocked in that environment — the access
  request was made twice and refused both times ("Computer-use access can't be
  approved during a scheduled run"). There are no faked screenshots here; the
  images above are original explanatory graphics, not Simulator captures. If
  the project fails to open or build for you, please open an issue.

## License

MIT — do whatever helps.
