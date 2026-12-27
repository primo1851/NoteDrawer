---
name: grimoire-workflow
description: Use when working on the Grimoire iPad app in this repository — implementing, fixing or verifying anything, including running a plan or pushing a branch — to know which checks the owner expects and which to leave out.
---

# Grimoire workflow

## Before a commit

- The domain harness: `swiftc -swift-version 5 Sources/Core/Domain/*.swift Verification/*.swift`
  from `Grimoire.swiftpm`, then run the binary.
- The syntax check: `swiftc -frontend -parse` over `Grimoire.swiftpm/Sources`,
  `Grimoire.swiftpm/Verification` and `UITests`.
- `scripts/ci/polish-lint.sh` and `git diff --check`.

The syntax check doesn't find type errors. SwiftUI, UIKit and PDFKit code compiles only in Xcode,
so on Linux the first real compile is the Build workflow on GitHub.

## After every push: read the compile result

Every push starts the Build workflow. Wait for two of its jobs, "Domain harness (Linux)" and
"iPad app (Xcode, unsigned)", on the commit you pushed. They usually take 8 to 10 minutes. This
waits up to 20 and prints the errors of a failed job; run it in the background and carry on with
local work:

```bash
repo=primo1851/NoteDrawer; sha=$(git rev-parse HEAD)
for _ in $(seq 60); do
  jobs=$(gh api "repos/$repo/commits/$sha/check-runs?per_page=100" --jq '.check_runs[]
    | select(.name | test("^(Domain harness|iPad app)")) | [.id, .status, .conclusion, .name] | @tsv')
  [ "$(grep -c . <<<"$jobs")" -ge 2 ] && ! grep -qv completed <<<"$jobs" && break
  sleep 20
done
echo "${jobs:-no jobs found for $sha}"
awk -F'\t' '$3 == "failure" { print $1 }' <<<"$jobs" | while read -r id; do
  gh api "repos/$repo/actions/jobs/$id/logs" |
    grep -E 'error:|Precondition failed|Fatal error|##\[error\]' | grep -vF '[36;1m' | cut -c30- | sort -u
done
```

- **The next push waits for this result.** Commit locally meanwhile.
- **Both succeeded:** carry on.
- **One failed:** fix it before any other work, push the fix and read the result again. If the
  printed lines don't explain it, read the whole job log.
- **It fails on something you didn't change:** find the cause and tell the owner. Don't rerun the
  job until it passes.
- **Cancelled, or still running after 20 minutes:** the result is unknown. Check again, and don't
  report it as passing.

The work isn't finished while the last push has failed or its result is unknown.

Some plans in `docs/superpowers/plans` say that builds and CI are not checked. That was the rule
before this one; follow this one.

## Only when the owner asks: the simulator suite

The iPad simulator suite takes about 25 minutes. Don't start it, or any other run, on your own:
no `workflow_dispatch`, and no `[simulator]` or `[testflight]` in a commit message. Skip a plan step
that calls for it, and note the skip in the plan's ledger and in your final message.

Asking means words like "run the simulator tests" or "run the UI tests" in the current
conversation. "Go ahead", "implement it" or "execute the plan" are not.

## When you report work

Give the compile result of the last commit you pushed, and say plainly that the simulator suite was
not run, so the owner knows what is unverified.
