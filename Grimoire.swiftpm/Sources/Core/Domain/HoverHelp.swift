import Foundation

/// Keep placement in display points, independent of page zoom and drawing coordinates.
enum HoverHelp {
    static let delayNanoseconds: UInt64 = 450_000_000
    static func frame(target: CGRect, available: CGSize) -> CGRect {
        let gap: CGFloat = 6
        guard available.width.isFinite, available.height.isFinite,
              available.width > 0, available.height > 0,
              target.midX.isFinite, target.midY.isFinite else { return .zero }
        let margin = min(8, available.width / 4, available.height / 4)
        let width = max(0, min(244, available.width - 2 * margin))
        let height = max(0, min(78, available.height - 2 * margin))
        let x = max(margin, min(available.width - margin - width, target.midX - width / 2))
        let below = target.maxY + gap
        let above = target.minY - gap - height
        let preferred = below + height <= available.height - margin ? below : above
        let y = max(margin, min(available.height - margin - height, preferred))
        return CGRect(x: x, y: y, width: width, height: height)
    }
    static func detail(_ title: String) -> String {
        if title.hasPrefix("Page PNG (") { return "Export the current page as a bitmap at the indicated resolution." }
        return descriptions[title] ?? ""
    }
    private static let descriptions: [String: String] = [
        "Library": "Return to your notebook collection.",
        "Notebook": "Document settings, import, export and backups.",
        "View": "Change page layout, zoom and workspace visibility.",
        "Knowledge": "Search, recognize handwriting and manage connections.",
        "Notebook, view and knowledge": "Open the categorized workspace actions.",
        "Pages": "Browse pages and change page settings.",
        "Page browser": "Open the current notebook's page list.",
        "Lasso": "Draw a loop to select and move artwork.",
        "Lasso selection": "Draw a loop to select and move artwork.",
        "Capture": "Write a thought on a fresh Inbox page; Done takes you back.",
        "Now": "Today's tasks and routines, and the next step of each.",
        "Focus timer": "A ring that shrinks as the time passes. Drag round it to set the minutes.",
        "Companion pad": "Buttons for your other hand: hold one and the Pencil does something else.",
        "Transform": "Move, scale or rotate the selected layer.",
        "Brushes": "Select paint mode and browse brushes.",
        "Brush tool": "Switch back to the painting tool.",
        "Brush library": "Choose a drawing brush or open Brush Studio.",
        "Smudge": "Blend paint on a compatible layer. Tap again for brushes.",
        "Eraser": "Remove marks. Tap again for compatible eraser brushes.",
        "Layers": "Manage layer order, visibility and properties.",
        "Colors": "Choose colors, recent swatches and palettes.",
        "Eyedropper": "Sample a color from the page.",
        "Undo": "Reverse the last edit.", "Redo": "Restore the last undone edit.",
        "Fit page": "Fit the page within the visible workspace.", "Fit canvas": "Fit the page within the visible workspace.",
        "Focus mode": "Hide workspace controls to focus on the page.", "Exit focus": "Restore workspace controls.",
        "New drawing layer": "Add a paint layer to the current page.", "Empty": "No action assigned to this shortcut.",
        "Tap areas…": "Links, website buttons and checkboxes you tap on this page.",
        "Page from template": "Add a page made from one of your templates.", "Page card": "Show or hide the panel with this page's template, fields, tags and backlinks.",
        "Read the book": "Open or close this notebook's book beside the page.",
        "Draw a command": "Draw a symbol with Apple Pencil, such as a square for a checkbox or one of your sigils, to run its command.",
        "Customize squeeze shortcuts": "Choose the six actions in your Pencil squeeze menu.",
        "Close notebook tab": "Close this tab without deleting the notebook.",
        "New notebook tab": "Create a notebook and open it in a new tab.",
        "Search notebooks": "Find notebook content, including indexed handwriting.", "Search all notebooks": "Find notebook content, including indexed handwriting.",
        "Single page view": "Return to the single-page workspace.", "Single page": "Return to the single-page workspace.",
        "Continuous notebook view": "Scroll vertically through notebook pages.", "Continuous scrolling": "Scroll vertically through notebook pages.",
        "Previous page": "Go to the preceding page.", "Next page": "Go to the following page.",
        "Add page": "Create a page using the current paper settings.",
        "Adjust page": "Zoom the notes page, change its paper and the size of its lines.",
        "Quotes on this page": "Go back to the place in the book that a quote on this page came from.",
        "Brush size": "Change the size of the active drawing tool.", "Brush opacity": "Change opacity or smudge strength for the active tool.",
        "Insert": "Add a drawing, handwriting, image, text or geometry layer.",
        "Close actions": "Dismiss the workspace actions panel.", "Close colors": "Dismiss the color panel.",
        "Create palette": "Save a new named color palette.", "Move sidebar": "Drag to move the drawing controls vertically.",
        "Use round eraser": "Switch from the textured eraser to a round tip.",
        "Close page thumbnails": "Hide the page thumbnail rail.", "Close pages": "Dismiss the page browser.",
        "Add layer": "Choose a layer type to insert.", "Close layers": "Dismiss the layer panel.",
        "Hide layer": "Hide this layer without deleting its artwork.", "Show layer": "Make this layer visible again.",
        "Layer actions": "Open properties, duplicate, reorder or delete this layer.",
        "Layer properties": "Show the selected layer's editable settings.",
        "Paint mask": "Edit a mask to control which parts of a layer are visible.",
        "Toggle alpha lock": "Restrict painting to existing opaque pixels on a compatible layer.",
        "Duplicate layer": "Create an independent copy of the selected layer.",
        "Writing magnification": "Adjust the zoom of the lower writing window.",
        "Previous writing region": "Move the writing window left.", "Next writing region": "Move the writing window right.",
        "Previous line": "Move the writing window up one line.",
        "Remove favorite": "Remove this brush from your favorites.", "Favorite brush": "Keep this brush in your favorites.",
        "Edit brush": "Open brush settings and the test drawing pad.",
        "Close brush library": "Dismiss the brush browser.", "Clear search": "Remove the current search filter.",
        "Import brushes": "Import a compatible brush preset or collection.",
        "Vector pen": "Draw scalable pressure-sensitive strokes instead of pixels.",
        "Return to notebook": "Close the library and return to the workspace.",
        "Sort notebooks": "Choose how notebook entries are ordered.", "Change gallery layout": "Switch between grid and list view.",
        "Import notebook": "Open a notebook or PDF from Files.", "Settings": "Configure appearance, drawing, Pencil and storage.",
        "Toggle favorite": "Pin or unpin this notebook; pinned notebooks show on Home.", "Notebook actions": "Manage the notebook's folder, cover and recovery.",
        "Expand folder": "Show this folder's subfolders.", "Collapse folder": "Hide this folder's subfolders.",
        "Remove link": "Remove this page connection without deleting its destination.", "Asset actions": "Manage the reusable asset.",
        "Pages and page settings": "Browse, rename, duplicate or configure notebook pages.",
        "New notebook": "Create a new notebook.", "Import notebook or PDF": "Open a notebook or PDF from Files.",
        "Save now": "Flush pending edits to notebook storage.", "Version history": "Inspect previously saved document revisions.",
        "Paper, tracing and geometry": "Configure paper, tracing and geometric objects.",
        "Notebook PDF": "Export the notebook pages as a PDF.", "Vector ink SVG (ink only)": "Export compatible vector ink paths; other artwork is excluded.",
        "Geometry SVG": "Export supported geometric objects as SVG.", "Editable notebook": "Export editable notebook data.",
        "Export portable backup": "Package notebooks, brushes, assets and preferences.", "Import portable backup": "Restore a previously exported backup.",
        "Two-page spread": "View facing pages side by side.", "Writing zoom": "Open the magnified handwriting window.",
        "Page overview": "Open the grid of page thumbnails.", "Hide page thumbnails": "Hide the left page navigation rail.",
        "Show page thumbnails": "Show the left page navigation rail.", "Recognize handwriting": "Recognize handwriting on the current page.",
        "Connections and tags": "Manage links, tags and the graph of linked pages.", "Reusable assets": "Browse and insert saved symbols and illustrations.",
        "Menu opacity": "Adjust floating panel backgrounds without fading their controls."
    ]
}
