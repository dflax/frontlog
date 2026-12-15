# Contributing to Front Log

Thanks for helping. Front Log is a SwiftUI app for iOS, iPadOS and macOS 27 and later.

## Getting set up

Follow [Build and test](README.md#build-and-test). The Xcode project is generated from `project.yml`
and is not committed, so run `xcodegen generate` after pulling.

## Ground rules

- **Tests come with the change.** Use the Testing framework for unit tests and XCUIAutomation for UI
  tests. Tests that touch repos use a temporary directory or a fixture `backlog/` tree, never a real
  project.
- **Never lose user data.** Edits change only the field being edited. Unknown frontmatter fields and
  text Front Log does not manage must come through unchanged.
- **Match the CLI.** Files Front Log writes must be readable by the `backlog` CLI without loss. The
  conformance tests in `Packages/FrontLogCore` check this against the real CLI.
- **Keep secrets in the Keychain.** Never commit tokens, keys or client secrets.
- **Swift 6 strict concurrency, async/await, no Combine.** No new third-party dependencies without
  discussing them in an issue first.
- Use tabs for indentation, and keep changes focused.

## Pull requests

Describe what changed and why, and how you tested it. Link the Backlog task or issue it relates to.
