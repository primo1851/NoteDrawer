# Grimoire

Offline-first iPad notebook for handwriting, calligraphy and drawing on the same page.

| Path | Contents |
|---|---|
| `Grimoire.swiftpm/` | The app: Swift Playgrounds app package, sources, documentation and verification records. This is the source of truth. |
| `Grimoire.swiftpm/Documentation/Engineering/` | Backlogs, technical acceptance criteria, ADRs. Start with [Unified-Workspace-Backlog.md](Grimoire.swiftpm/Documentation/Engineering/Unified-Workspace-Backlog.md). |
| `project.yml` | [XcodeGen](https://github.com/yonaskolb/XcodeGen) definition of a native iPad app target over the same sources (GRI-502). |
| `UITests/` | Simulator launch test used by CI. Not part of the Playgrounds package. |
| `.github/workflows/build.yml` | CI: domain tests, unsigned device build, simulator tests, then TestFlight upload. |
| `AppSupport/` | Native-build-only resources, such as the App Store privacy manifest. |

## Build

**Swift Playgrounds (iPad or Mac).** Open `Grimoire.swiftpm` and run. App Settings holds the team, bundle ID, version and icon. With an Apple Developer Program membership, *Upload to App Store Connect* sends a build to TestFlight.

**Xcode (Mac).** Builds with Xcode 16 or later; App Store and TestFlight uploads require Xcode 26 or later (CI uses it). The package targets iOS 17 with Swift 5 language mode.

```sh
brew install xcodegen
xcodegen generate            # creates Grimoire.xcodeproj (not committed)
open Grimoire.xcodeproj
```

Command-line compile check without signing:

```sh
xcodebuild build -project Grimoire.xcodeproj -scheme Grimoire \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO
```

Simulator launch test:

```sh
xcodebuild test -project Grimoire.xcodeproj -scheme Grimoire \
  -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M2)'
```

Keep the bundle ID, version and build number in `project.yml` in step with `Grimoire.swiftpm/Package.swift`. CI reads the version and build number from `Package.swift`.

**Domain tests (macOS or Linux, any Swift 5.9+ toolchain).** From `Grimoire.swiftpm/`:

```sh
swiftc -swift-version 5 Sources/Core/Domain/*.swift Verification/main.swift -o /tmp/grimoire-verification
/tmp/grimoire-verification
```

## Continuous integration

Every push and pull request runs the domain harness and the device build (about 5 minutes). The iPad simulator acceptance suite takes about 25 minutes, so it runs on demand: **Actions → Build → Run workflow** with *Also run the iPad simulator suite* ticked, or a commit message containing `[simulator]`. The separate **Upload to TestFlight** checkbox defaults to off. Select the release branch `claude/vigilant-archimedes-7a83kc` to use it.

| Job | Runner | Checks |
|---|---|---|
| Domain harness | Ubuntu | Compiles and runs `Verification/main.swift` against `Sources/Core/Domain`. |
| iPad app (Xcode, unsigned) | macOS | Release build for `generic/platform=iOS`; lists Swift compiler warnings in the job summary. |
| iPad simulator tests (on demand) | macOS | Runs the acceptance suite in `UITests/` on an iPad simulator and records screenshots, the accessibility hierarchy and per-issue results in the job log. Evidence is uploaded as the `simulator-evidence` artifact. |

On that branch, checking the upload option or pushing a commit marked `[testflight]` requests a release. After the harness and any selected simulator tests pass, a fourth job archives, signs and uploads the build to TestFlight (`.github/workflows/testflight.yml`). It stays inactive until its App Store Connect secrets are set; see [TestFlight setup](Grimoire.swiftpm/Documentation/Engineering/TestFlight-Setup.md). No certificate or profile is stored: signing uses an App Store Connect API key with Apple-managed certificates.

Simulator results are supplemental evidence; device acceptance still happens on a physical iPad.
