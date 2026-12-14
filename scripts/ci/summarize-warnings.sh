#!/usr/bin/env bash
# Lists unique Swift compiler warnings from an xcodebuild log.
# Usage: summarize-warnings.sh <xcodebuild.log> <title>
set -uo pipefail
log="$1"; title="$2"
[ -f "$log" ] || { echo "No log at $log"; exit 0; }
out="$(dirname "$log")/warnings-$(basename "$log" .log).txt"
grep -E '\.swift:[0-9]+:[0-9]+: warning:' "$log" \
  | sed -E 's#^.*/(Grimoire\.swiftpm/Sources|UITests)/#\1/#; s#^Grimoire\.swiftpm/##' \
  | sort -u > "$out"
count=$(wc -l < "$out" | tr -d ' ')
compiled=$(grep -cE '^(SwiftCompile|CompileSwift) ' "$log" || true)
other=$(grep -c 'warning:' "$log" || true)
echo "Swift files compiled: $compiled; Swift warnings: $count; all lines containing 'warning:': $other"
echo "== WARNINGS ($count) =="
cat "$out"
echo "== END WARNINGS =="
if [ "$count" -eq 0 ] && [ "$other" -gt 0 ]; then
  echo "== OTHER WARNING LINES =="
  grep 'warning:' "$log" | sort -u | head -50
  echo "== END OTHER =="
fi
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### $title: $count Swift warnings ($compiled compile steps)"
    if [ "$count" -gt 0 ]; then echo '```'; head -200 "$out"; echo '```'; fi
  } >> "$GITHUB_STEP_SUMMARY"
fi
