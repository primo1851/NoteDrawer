import SwiftUI
import UIKit

enum InkPreviewAppearance {
    static func paper(for ink: UIColor, opacity: Double, darkMode: Bool) -> UIColor {
        let traits = UITraitCollection(userInterfaceStyle: darkMode ? .dark : .light)
        let resolved = ink.resolvedColor(with: traits)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        guard resolved.getRed(&r, green: &g, blue: &b, alpha: &a) else { return .white }
        let dark = InkPreviewContrast.darkPaper(red: Double(r), green: Double(g), blue: Double(b),
                                                opacity: opacity * Double(a))
        return dark ? UIColor(red: 0.14, green: 0.14, blue: 0.15, alpha: 1) : .white
    }
}
