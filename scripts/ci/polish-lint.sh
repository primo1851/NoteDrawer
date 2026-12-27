#!/usr/bin/env bash
# Polish checks for Grimoire's UI code. Usage: polish-lint.sh [check…]; no arguments runs every check.
#   sliders  every Slider has a name VoiceOver can read
#   spelling UI strings use US spelling (color, organize, recognize, favorite, center, gray)
#   locales  every DateFormatter or NumberFormatter in Core/Domain sets its locale, so files
#            mean the same on an iPad in any language (Linux Foundation ignores LANG, so CI
#            cannot run the harness in other locales)
#   navigation  every palette id in the navigation map exists; no help text points into old More submenus
#   names    text styles, spaces and corner radii exist in the design system: a wrong name parses on
#            Linux and fails only in Xcode
#   tokens   screens converted to the design system (KAN-128) use only its tokens: no literal
#            colors, system fonts, padding or corner numbers (token_files lists the screens)
#   widget   the Core/Domain files the widget compiles need no others: Xcode builds them without
#            the rest of the app, which the harness does not show. Needs swiftc; says so if missing.
#            The SwiftUI files it shares may not name the app's own tokens, since Linux cannot
#            compile those
# Prints path:line for each violation and exits 1 if there are any.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
sources="$root/Grimoire.swiftpm/Sources"
checks=("$@")
[ ${#checks[@]} -eq 0 ] && checks=(sliders spelling locales names tokens navigation widget)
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

check_names() {
    # A text style, space or corner that doesn't exist parses, so only Xcode would notice it.
    local out
    out=$(python3 -I - "$sources" "$root" <<'PY'
import pathlib, re, sys
sources, root = pathlib.Path(sys.argv[1]), sys.argv[2].rstrip("/") + "/"
type_file = (sources / "Core/Domain/ManuscriptType.swift").read_text(encoding="utf-8")
look_file = (sources / "DesignSystem/ReleaseAppearance.swift").read_text(encoding="utf-8")
def body(text, name):
    return re.search(r"enum " + name + r"\b[^{]*\{(.*?)\n\s*\}", text, re.S).group(1)
def statics(text):
    return set(re.findall(r"static (?:let|var|func) (\w+)", text))
styles = {name for line in re.findall(r"case ([^\n]+)", body(type_file, "ManuscriptTextStyle")) for name in re.findall(r"\w+", line)}
names = [
    (re.compile(r"\b(?:manuscriptText|\.manuscript)\(\s*\.(\w+)"), styles, "text style"),
    (re.compile(r"\bReleaseAppearance\.Spacing\.(\w+)"), statics(body(look_file, "Spacing")), "space"),
    (re.compile(r"\bReleaseAppearance\.Radius\.(\w+)"), statics(body(look_file, "Radius")), "corner radius"),
]
assert all(known for _, known, _ in names), "the design system's names were not found"
for path in sorted(sources.rglob("*.swift")):
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        for pattern, known, kind in names:
            for name in pattern.findall(line):
                if name not in known:
                    print(f"{str(path).replace(root, '')}:{number}: no {kind} named {name}")
PY
)
    if [ -n "$out" ]; then echo "$out"; failed=1; fi
}

check_tokens() {
    # Screens that use only design tokens; each redesign story appends its screens.
    local token_files=(Features/Notebook/AgedPageSheet.swift Features/Notebook/LibraryArchiveView.swift Features/Notebook/SwatchBookViews.swift Features/Notebook/DomainWorkspace+LivingInk.swift Features/Notebook/AutomaticBackups.swift Features/Notebook/ThemesSheet.swift Features/Shell/GrimoireShell.swift Features/Shell/ShellHomeView.swift Features/Shell/SkyCard.swift Features/Shell/SpacesSheet.swift Features/Shell/SortNotebooksSheet.swift
        DesignSystem/GrimoireControls.swift
        Features/Notebook/DomainWorkspace+Toolbar.swift Features/Notebook/DomainWorkspace+ToolIsland.swift
        Features/Notebook/WritingQuickControls.swift Features/Notebook/DomainWorkspace+Controls.swift
        Features/Notebook/DomainWorkspace+Pencil.swift Features/Notebook/DomainWorkspace+HoverPreview.swift
        Features/Notebook/WritingPresetViews.swift Features/Notebook/DomainWorkspace+Colors.swift
        Features/Notebook/DomainWorkspace+Writing.swift Features/Notebook/DomainWorkspace+Brushes.swift
        Features/Notebook/DomainWorkspace+Curves.swift Features/BrushStudio/BrushLibrary.swift
        Features/BrushStudio/Workspace.swift Features/BrushStudio/StudioControls.swift Features/BrushStudio/BrushSwatch.swift
        Features/Notebook/DomainWorkspace+PagesLayers.swift
        Features/Notebook/DomainWorkspace+NotesPage.swift
        Features/Notebook/DomainWorkspace+Canvas.swift
        Features/Notebook/DomainWorkspace+Sigils.swift
        Features/Notebook/DomainWorkspace+TemplateEditing.swift
        Features/Notebook/DomainWorkspace+Sorting.swift
        Features/Notebook/DomainWorkspace+Support.swift
        Features/Notebook/DomainWorkspace+PageCard.swift
        Features/Books/BookReader.swift
        Features/Books/BookReaderMarks.swift
        Features/Books/BookReaderSheets.swift
        Features/Books/BookTypographySheet.swift
        Features/Books/BookReaderSearch.swift
        Features/Notebook/DomainWorkspace+Reading.swift
        Features/Notebook/DomainWorkspace+BooksIndex.swift
        Features/Notebook/MoonCalendarView.swift
        Features/Notebook/CorrespondenceTablesView.swift
        Features/Notebook/UnifiedSearchView.swift
        Features/Notebook/NowView.swift
        Features/Notebook/PageCardView.swift
        Features/Notebook/ConnectionsPanel.swift
        Features/Notebook/LocalConnectionsView.swift
        Features/Notebook/KnowledgeGraphView.swift
        Features/Notebook/ThemeGraphCard.swift
        Features/Notebook/ReleaseGallery.swift
        Features/Notebook/WorkViews.swift
        Features/Notebook/PageTemplateViews.swift
        Features/Notebook/PageIndexViews.swift
        Features/Notebook/NotebookExportSheet.swift
        Features/Notebook/QuickSwitcher.swift
        Features/Notebook/CommandPaletteView.swift
        Features/Notebook/FeatureTourView.swift
        Features/Canvas/PencilPractice.swift Features/Canvas/PencilCheck.swift
        Features/Notebook/DomainWorkspace+Organiser.swift
        Features/Notebook/DomainWorkspace+Settings.swift
        Features/Notebook/GestureGuide.swift
        Features/Notebook/HelpGuide.swift
        Features/Notebook/StorageView.swift
        Features/Notebook/SigilViews.swift
        Features/Notebook/ContentsSheet.swift
        Features/Notebook/InkReplaySheet.swift
        Features/Notebook/TextBoxEditor.swift
        Features/Notebook/NotebookSetupViews.swift
        Features/Notebook/NotebookCoverDesigner.swift
        Features/Notebook/ManuscriptPanels.swift
        Features/Notebook/IntelligentNotebook.swift
        Features/Shell/DeskView.swift
        Features/Shell/LightboxView.swift
        Features/Shell/LightboxDrawing.swift
        Features/Shell/LightboxPaper.swift
        Features/Shell/LightboxPaperController.swift
        Features/Canvas/ImageAdjustmentPanel.swift
        Features/Canvas/PixelArtwork.swift
        Features/Canvas/ReferenceFillPanel.swift
        Features/Canvas/ReferenceWindow.swift
        Features/Canvas/VectorHandleEditor.swift
        Features/Canvas/VectorMaskControls.swift
        Features/Notebook/AttachmentEditor.swift
        Features/Notebook/CalligraphyGuidePanel.swift
        Features/Notebook/CoverOpeningView.swift
        Features/Notebook/DeviceBenchmark.swift
        Features/Notebook/DockedPassage.swift
        Features/Notebook/FloatingPassage.swift
        Features/Notebook/DomainWorkspace+CompanionPad.swift
        Features/Notebook/NotebookWindows.swift
        Features/Notebook/PaperFinishPicker.swift
        Features/Notebook/PressureCalibrationView.swift
        Features/Notebook/SmoothnessCheck.swift)
    local out
    out=$(python3 -I - "$sources" "$root" "${token_files[@]}" <<'PY'
import pathlib, re, sys
sources, root, files = pathlib.Path(sys.argv[1]), sys.argv[2].rstrip("/") + "/", sys.argv[3:]
rules = [
    (re.compile(r"\bColor\s*[.(]"), "literal color"),
    (re.compile(r"\.foregroundStyle\(\s*\.(secondary|primary|tertiary)\b"), "system text color"),
    (re.compile(r"\.font\(\s*\.(largeTitle|title|title2|title3|headline|subheadline|body|callout|footnote|caption|caption2)\b"), "system text style"),
    (re.compile(r"\.system\(\s*size:|design:\s*\.serif"), "system font"),
    (re.compile(r"\.padding\(\s*(\.\w+\s*,\s*)?\d"), "literal padding"),
    (re.compile(r"cornerRadius:\s*\d"), "literal corner radius"),
]
for name in files:
    path = sources / name
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if line.lstrip().startswith("//"):
            continue
        # A color that shows the owner's content (ink, paper, swatches, the reader page) is not
        # chrome: a trailing "// content color" marker lets it keep its value (KAN-131).
        content = "// content color" in line
        checked = line.replace("Color.clear", "")
        for rule, label in rules:
            if content and label == "literal color":
                continue
            if rule.search(checked):
                print(f"{str(path).replace(root, '')}:{number}: {label} (use a ReleaseAppearance token)")
PY
)
    if [ -n "$out" ]; then echo "$out"; failed=1; fi
}

check_navigation() {
    # Every palette id the navigation map names is a PaletteCommand, no help text still points
    # into the old More submenus (KAN-129), and notebook Favorites are called Pinned (KAN-130).
    local out
    out=$(python3 -I - "$sources" "$root" <<'PY'
import pathlib, re, sys
sources, root = pathlib.Path(sys.argv[1]), sys.argv[2].rstrip("/") + "/"
exempt = {"app.palette"}
mapfile = sources / "Core/Domain/NavigationMap.swift"
wanted = re.findall(r'\("[^"]*",\s*[^,]+,\s*"([a-z][\w.-]*)"\)', mapfile.read_text(encoding="utf-8"))
defined, old = set(), []
pattern = re.compile(r"More › (Page|Tools|Grimoire|Work|Notebook|Correspondences|Actions)\b"
                     r"|Grimoire, Work and Notebook groups|shelf icon|place: \"More\"")
for path in sources.rglob("*.swift"):
    text = path.read_text(encoding="utf-8")
    defined.update(re.findall(r'PaletteCommand\(\s*"([^"]+)"', text))
    for number, line in enumerate(text.splitlines(), 1):
        if pattern.search(line):
            old.append(f"{str(path).replace(root, '')}:{number}: old More path (use the navigation map's path)")
# Notebook Favorites are Pinned, as on Home (KAN-130); the brush library keeps its Favorites.
pinned = re.compile(r'Add to Favorites|Remove from Favorites|"Favorites"|Favorites in the|plus Favorites')
for name in ("Features/Notebook/ReleaseGallery.swift", "Features/Notebook/HelpGuide.swift", "Core/Domain/FeatureTour.swift"):
    path = sources / name
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if pinned.search(line):
            old.append(f"{str(path).replace(root, '')}:{number}: notebook Favorites is now Pinned")
# KAN-132: UI tests use the same menu and sidebar labels as the shipped navigation map.
support = pathlib.Path(root) / "UITests/WorkspaceTestSupport.swift"
helpers = support.read_text(encoding="utf-8")
groups = {}
for placement, rows in re.findall(r'group\(\.(\w+)[^,]*, \[(.*?)\]\)', mapfile.read_text(encoding="utf-8"), re.S):
    groups.setdefault(placement, set()).update(re.findall(r'\("([^"]+)",', rows))
for variable, expected in [
    ("sidebarItems", (groups["shellPlace"] | groups["spacePlace"]) - {"Home", "Library"}),
    ("notebookMenuItems", groups["notebookMenu"]),
]:
    block = re.search(r'\b' + variable + r': Set<String> = \[(.*?)\]', helpers, re.S)
    actual = set(re.findall(r'"([^"]+)"', block.group(1))) if block else set()
    for label in sorted(expected ^ actual):
        print(f"UITests/WorkspaceTestSupport.swift: {variable} differs from NavigationMap for '{label}'")
for pid in sorted(set(wanted) - defined - exempt):
    print(f"{str(mapfile).replace(root, '')}: palette id '{pid}' has no PaletteCommand")
print("\n".join(old)) if old else None
PY
)
    if [ -n "$out" ]; then echo "$out"; failed=1; fi
}

check_widget() {
    local compiler="${SWIFTC:-swiftc}" files=() file out
    command -v "$compiler" >/dev/null || { echo "polish-lint: no swiftc, widget check skipped" >&2; return 0; }
    # The Swift files listed under GrimoireWidgets in project.yml.
    while IFS= read -r file; do
        if [[ "$file" == */Core/Domain/* ]]; then files+=("$root/$file")
        elif grep -nE 'ReleaseAppearance|grimoireSymbol|manuscriptList' "$root/$file" | sed "s|^|$file:|" | grep .; then
            echo "$file: the widget compiles this file without the app's own styles"; failed=1
        fi
    done < <(
        awk '/^  [A-Za-z]+:/ { inside = ($1 == "GrimoireWidgets:") } inside && $1 == "-" && $2 == "path:" && $3 ~ /\.swift$/ { print $3 }' "$root/project.yml")
    if [ ${#files[@]} -eq 0 ]; then echo "project.yml: no shared Swift files found for GrimoireWidgets"; failed=1; return 0; fi
    if ! out=$("$compiler" -swift-version 5 -typecheck -application-extension "${files[@]}" 2>&1); then
        grep -E '^/.*error:' <<<"$out" | sed "s|^$root/||" || echo "$out"
        echo "The widget cannot build these files without the rest of the app."
        failed=1
    fi
}

for check in "${checks[@]}"; do
    case "$check" in
        sliders) check_sliders ;;
        spelling) check_spelling ;;
        locales) check_locales ;;
        names) check_names ;;
        tokens) check_tokens ;;
        navigation) check_navigation ;;
        widget) check_widget ;;
        *) echo "polish-lint: unknown check '$check'" >&2; exit 2 ;;
    esac
done
exit $failed
