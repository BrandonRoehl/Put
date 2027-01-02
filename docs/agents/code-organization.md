# Code organization

How Put formats, splits, and places Swift files. Read this before adding, moving, or splitting a Swift file.

## Formatting

`.swift-format` at the repo root is the single source of truth for Swift style. It is a pinned, explicit configuration: change that file deliberately when the style should change.

Run `xcrun swift-format format --in-place <files>` after editing Swift code, or format the whole project from the repo root:

```sh
xcrun swift-format format --in-place --recursive --parallel Put PutTests PutUITests
```

Xcode's **Editor → Structure → Format File with 'swift-format'** (`⌃⇧I`) reads the same repo-root `.swift-format`, so Xcode formatting and the command line produce the same output.

## Splitting files

Keep files at or under a soft target of 200 lines, in both app and test targets. Split a file that grows beyond it unless it is one cohesive declaration with no clean seam.

- **Core file**: `TypeName.swift` holds the primary type declaration, stored properties, initializers, and invariants. SwiftUI views also keep their stored state and `body` here.
- **Extension files**: `TypeName+Concern.swift` holds `extension TypeName { ... }` grouping related methods or properties by concern. Name the file after the concern it groups (`+Commit`, `+Search`, `+RegisterBins`), never a generic `+Extension` suffix.
- **One primary type per file**: a standalone top-level type gets its own `PascalCaseType.swift`. Tiny tightly coupled companions, nested types, and private helpers may stay with their primary type.
- **SwiftUI views**: move logical sections into `FooView+Concern.swift` extensions. Extract a subview into its own `FooView.swift` type when it is reusable or has its own state.
- **Access control**: relax `private` to internal only for members that must be accessed from an extension in another file. Keep stored state and invariants in the core file, and avoid widening access further than the split requires.

## Tests

Keep the primary test suite struct in `XxxTests.swift`; add `@Suite` only when the suite needs suite-wide traits. Move groups of `@Test` methods into `XxxTests+Concern.swift` extension files (`extension XxxTests { ... }`), which carry no `@Suite` attribute. Shared fakes, fixtures, and setup helpers live in `XxxTestSupport.swift` files, or in a standalone `PascalCaseType.swift` file in the same folder when a helper type is large enough to own its file. `PutUITests` follows the same pattern.

## Folders

Keep the top-level domain folders (`App`, `Capture`, `Commit`, `Intent`, `MCP`, `Models`, `Settings`, `Stores`, `Support`, `Sync`, `Updates`, `Views`). Once a folder approaches 8–10 files or holds clearly distinct concepts, add a subfolder named after the domain concept and group like files there. Current groups include `Support/{App,Layout,Registers}`, `MCP/{Server,Tools}`, `Updates/Controller`, `Views/Overlay/{Chrome,History,Search}`, `Views/RegisterCard/{Presentation,Preview}`, and `Models/Snapshots/Search`. `PutTests` mirrors the `Put` folder tree; put a test in the folder corresponding to the code it covers. New files need no project-file edits: `Put.xcodeproj/project.xcproj` includes the source folders recursively.
