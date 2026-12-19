#!/usr/bin/env bash
# Polish checks for Grimoire's UI code. Usage: polish-lint.sh [check…]; no arguments runs every check.
#   sliders  every Slider has a name VoiceOver can read
#   spelling UI strings use US spelling (color, organize, recognize, favorite, center, gray)
#   locales  every DateFormatter or NumberFormatter in Core/Domain sets its locale, so files
#            mean the same on an iPad in any language (Linux Foundation ignores LANG, so CI
#            cannot run the harness in other locales)
# Prints path:line for each violation and exits 1 if there are any.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
sources="$root/Grimoire.swiftpm/Sources"
checks=("$@")
[ ${#checks[@]} -eq 0 ] && checks=(sliders spelling locales)
failed=0

check_sliders() {
    # Reads each Slider(...) call with its trailing closure and chained modifiers. It is named
    # when its arguments have label: or minimumValueLabel, its label closure has a Text, a
    # modifier is accessibilityLabel or grimoireTip (which sets the label), or LabeledContent
    # opens within the 3 lines above.
    local out
    out=$(python3 -I - "$sources" "$root" <<'PY'
import pathlib, re, sys
sources, root = pathlib.Path(sys.argv[1]), sys.argv[2].rstrip("/") + "/"
def close(text, i, open_, shut):
    depth, quote = 0, False
    while i < len(text):
        c = text[i]
        if c == '"' and text[i - 1] != "\\": quote = not quote
        elif not quote:
            if c == open_: depth += 1
            elif c == shut:
                depth -= 1
                if depth == 0: return i
        i += 1
    return len(text) - 1
for path in sorted(sources.rglob("*.swift")):
    text = path.read_text(encoding="utf-8")
    for match in re.finditer(r"\bSlider\(value", text):
        start = match.start() + len("Slider")
        end = close(text, start, "(", ")")
        named = bool(re.search(r"\blabel:|minimumValueLabel", text[start:end]))
        i = end + 1
        rest = re.match(r"[ \t]*\{", text[i:])
        if rest:
            stop = close(text, i + rest.end() - 1, "{", "}")
            named = named or "Text(" in text[i:stop]
            i = stop + 1
        while True:
            modifier = re.match(r"\s*\.(\w+)", text[i:])
            if not modifier: break
            named = named or modifier.group(1) in ("accessibilityLabel", "grimoireTip")
            i += modifier.end()
            if text[i:i + 1] == "(": i = close(text, i, "(", ")") + 1
        line = text.count("\n", 0, match.start()) + 1
        above = "\n".join(text.splitlines()[max(0, line - 4):line - 1])
        if not named and "LabeledContent" not in above:
            print(f"{str(path).replace(root, '')}:{line}: slider without a label")
PY
)
    if [ -n "$out" ]; then echo "$out"; failed=1; fi
}

check_spelling() {
    # String literals under Features and DesignSystem only. Storage keys (grimoire.…) and file
    # names (….json) keep their spelling, as does data in Core.
    local out
    out=$(python3 -I - "$sources" "$root" <<'PY'
import pathlib, re, sys
sources, root = pathlib.Path(sys.argv[1]), sys.argv[2].rstrip("/") + "/"
british = re.compile(r"colour|organis|recognis|favourite|centre|grey", re.I)
literal = re.compile(r'"((?:[^"\\\n]|\\.)*)"')
for folder in ("Features", "DesignSystem"):
    for path in sorted((sources / folder).rglob("*.swift")):
        for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            # Comments, and search keywords that keep British forms so either spelling finds a command.
            if line.lstrip().startswith("//") or "keywords:" in line:
                continue
            for match in literal.finditer(line):
                text = match.group(1)
                if text.startswith("grimoire.") or text.endswith(".json"):
                    continue
                if british.search(text):
                    print(f"{str(path).replace(root, '')}:{number}: British spelling in \"{text[:60]}\"")
PY
)
    if [ -n "$out" ]; then echo "$out"; failed=1; fi
}

check_locales() {
    local out
    out=$(python3 -I - "$sources" "$root" <<'PY'
import pathlib, re, sys
sources, root = pathlib.Path(sys.argv[1]), sys.argv[2].rstrip("/") + "/"
for path in sorted((sources / "Core" / "Domain").rglob("*.swift")):
    lines = path.read_text(encoding="utf-8").splitlines()
    for number, line in enumerate(lines, 1):
        if re.search(r"\b(DateFormatter|NumberFormatter)\(\)", line) and not line.lstrip().startswith("//"):
            if not any(".locale" in later for later in lines[number - 1:number + 7]):
                print(f"{str(path).replace(root, '')}:{number}: formatter without a fixed locale")
PY
)
    if [ -n "$out" ]; then echo "$out"; failed=1; fi
}

for check in "${checks[@]}"; do
    case "$check" in
        sliders) check_sliders ;;
        spelling) check_spelling ;;
        locales) check_locales ;;
        *) echo "polish-lint: unknown check '$check'" >&2; exit 2 ;;
    esac
done
exit $failed
