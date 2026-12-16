# Development

## Layout

- `project.yml` defines the Xcode project (XcodeGen). `FrontLog.xcodeproj` is generated and git-ignored.
- `App/Sources` is the app, `App/Tests` the unit tests (Testing), `App/UITests` the UI tests (XCUIAutomation).
- `Packages/FrontLogCore` is a Swift package with no UI. It holds everything that reads or writes Backlog.md data.

## Running the app

1. `brew install xcodegen`, then `xcodegen generate` and open `FrontLog.xcodeproj`.
2. Signing: copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` (git-ignored, so your team ID
   never reaches the public repo) and fill in your own values, then regenerate:

   ```
   DEVELOPMENT_TEAM = ABCDE12345
   APP_BUNDLE_PREFIX = com.yourname
   ```

   Without a team the Keychain and the simulator still work for tests (`CODE_SIGNING_ALLOWED=NO`), but a
   device or Mac run needs signing.
3. Sign in with GitHub (device flow) or GitLab, or paste a personal access token for self-hosted servers.
   GitHub lists every repo your account can reach (with the GitHub App client ID it is limited to repos where the app is installed).

UI tests pass `-UITestHost`, which swaps the network and Keychain for an in-memory Git host
(`UITestFixtures`), so they need no account.

## Running the tests

```sh
cd Packages/FrontLogCore
swift test --enable-code-coverage          # core library, includes CLI conformance tests when `backlog` is installed
```

```sh
xcodegen generate
xcodebuild test -scheme FrontLog -destination 'platform=macOS' -only-testing:FrontLogTests
xcodebuild test -scheme FrontLog -destination 'platform=iOS Simulator,name=iPhone Duo'
```

The iPhone Duo simulator is part of Xcode 27.3 and later. If it is missing, create one with
`xcrun simctl create "iPhone Duo" com.apple.CoreSimulator.SimDeviceType.iPhone-Duo <runtime>`.

## Layout rules

Lay screens out by size class, never by device model, orientation or fixed dimensions. Test folding
and unfolding the iPhone Duo simulator: selection and unsaved edits must survive.

## Conformance baseline

File format behavior was observed against Backlog.md CLI 1.57.4 (see [backlog-format.md](backlog-format.md)).
When a newer CLI changes the format, add a fixture and a test first.
