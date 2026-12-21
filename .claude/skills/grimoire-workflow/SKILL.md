---
name: grimoire-workflow
description: Use when working on the Grimoire iPad app in this repository — implementing, fixing or verifying anything, including running a plan — to know which checks the owner expects and which to leave out.
---

# Grimoire workflow

## Builds: don't check them unless asked

Do not check builds unless the owner clearly asks for it in the current conversation. That means:

- Don't wait on, poll or read GitHub Actions runs (the Xcode build, the domain harness job, the
  simulator suite), and don't download their logs or artifacts.
- Don't start the simulator suite (`workflow_dispatch`) or any other CI run on your own.
- A plan step that says to run CI, or to check a build, is skipped. Note the skip in the
  plan's ledger and in your final message, and carry on.

Pushing the branch is still fine; CI runs on its own and the owner looks at it.

"Clearly asks" means words like "check the build", "run CI", "run the simulator tests" or
"make sure it compiles". "Go ahead", "implement it" or "execute the plan" are not.

## Checks that stay

These are tests, not builds, and still run before a commit:

- The domain harness: `swiftc -swift-version 5 Sources/Core/Domain/*.swift Verification/*.swift`
  from `Grimoire.swiftpm`, then run the binary.
- The syntax check: `swiftc -frontend -parse` over `Grimoire.swiftpm/Sources`,
  `Grimoire.swiftpm/Verification` and `UITests`.
- `scripts/ci/polish-lint.sh` and `git diff --check`.

When you report work, say plainly that native compilation and the simulator suite were not
checked, so the owner knows what is unverified.
