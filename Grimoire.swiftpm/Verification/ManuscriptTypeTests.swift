import Foundation

/// The manuscript type scale (KAN-128): faces and sizes from the spec, the serif fallback when a
/// font is missing, and no drop capital at accessibility text sizes.
func manuscriptTypeTest() throws {
    let table: [(ManuscriptTextStyle, ManuscriptFace, Double, String)] = [
        (.display, .fellRoman, 44, "largeTitle"), (.title, .fellRoman, 30, "title"), (.title2, .fellRoman, 23, "title2"),
        (.headline, .garamond, 19, "headline"), (.body, .garamond, 19, "body"), (.callout, .garamond, 17, "callout"),
        (.subheadline, .garamond, 16, "subheadline"), (.footnote, .garamond, 15, "footnote"), (.caption, .garamond, 14, "caption"),
        (.rubric, .garamond, 16, "subheadline")]
    precondition(table.count == ManuscriptTextStyle.allCases.count)
    for (style, face, size, relative) in table {
        let spec = ManuscriptType.spec(style)
        precondition(spec.face == face && spec.size == size && spec.relativeTo == relative, "\(style)")
    }
    precondition(ManuscriptType.spec(.headline).weight == 600 && ManuscriptType.spec(.body).weight == 400)
    let rubric = ManuscriptType.spec(.rubric)
    precondition(rubric.weight == 600 && rubric.smallCaps && rubric.tracking == 0.06)
    precondition(ManuscriptTextStyle.allCases.allSatisfy { ManuscriptType.spec($0).size >= 14 })
    // IM Fell has no bold: display faces are never asked for one.
    precondition([ManuscriptTextStyle.display, .title, .title2].allSatisfy { ManuscriptType.spec($0).weight == 400 })
    precondition(ManuscriptType.dropCapScale == 1.35)
    // A present face resolves to its spec; a missing one to the system serif at the spec's own
    // size, weight and text style, never the text style's default size.
    precondition(ManuscriptType.resolve(.body, available: { $0 == "EBGaramond-Regular" }) == .face(ManuscriptType.spec(.body)))
    for style in ManuscriptTextStyle.allCases {
        precondition(ManuscriptType.resolve(style, available: { _ in false }) == .systemSerif(ManuscriptType.spec(style)), "\(style)")
    }
    precondition(ManuscriptType.resolve(.display, available: { $0 == "EBGaramond-Regular" }) == .systemSerif(ManuscriptType.spec(.display)))
    // No drop capital at accessibility sizes.
    precondition(ManuscriptType.showsDropCap(accessibilitySize: false) && !ManuscriptType.showsDropCap(accessibilitySize: true))
    print("PASS: manuscript type scale, fallbacks and drop capital")
}
