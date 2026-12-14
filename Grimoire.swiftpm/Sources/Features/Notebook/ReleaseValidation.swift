import UIKit
import MetalKit

@MainActor enum ReleaseValidation {
    static func fixture(brush: NativeBrush?) throws -> DomainDocument {
        var document = DomainDocument()
        document.title = "Grimoire test notebook"
        var ordinary = DomainPage()
        ordinary.name = "Pencil and brush response"
        ordinary.layers = [try linework(rows: 12, samples: 120, page: ordinary)]
        ordinary.layers.append(.vectorInk())
        if let brush, AdvancedPaintView.sharedDevice != nil {
            let pad = AdvancedPaintView()
            guard pad.device != nil else { throw DomainError.invalid }
            pad.frame = CGRect(x: 0, y: 0, width: ordinary.width, height: ordinary.height)
            pad.configure(brush)
            pad.calibrate()
            var layer = DomainLayer(name: "Imported brush calibration", kind: .raster)
            layer.brushDefinition = try JSONEncoder().encode(brush)
            layer.payload = try JSONEncoder().encode(pad.artwork())
            ordinary.layers.insert(layer, at: 1)
        }

        var dense = DomainPage()
        dense.name = "Dense groups and export"
        dense.exportProfile = .displayP3
        var base = try linework(rows: 36, samples: 380, page: dense)
        base.name = "Clipping base"
        var overlay = try linework(rows: 20, samples: 220, page: dense)
        overlay.name = "Clipped multiply"
        overlay.clippedToBelow = true
        overlay.blendMode = "multiply"
        overlay.transform = LayerTransform(x: 28, y: 12, scale: 0.95, rotation: 8)
        var group = DomainLayer(name: "Masked group", kind: .group)
        group.vectorMask = VectorLayerMask(shape: .ellipse, x: 0.08, y: 0.05, width: 0.84, height: 0.9)
        group.children = [base, overlay]
        dense.layers = [group, .vectorInk()]
        document.pages = [ordinary, dense]
        document.selectedPageID = ordinary.id
        try document.validate()
        return document
    }

    private static func linework(rows: Int, samples: Int, page: DomainPage) throws -> DomainLayer {
        var ink = VectorInkArtwork()
        for row in 0..<rows {
            var stroke: [VectorInkSample] = []
            for index in 0..<samples {
                let position = Double(index) / Double(samples - 1)
                let x = (0.08 + position * 0.84) * page.width
                let y = Double(row + 1) * page.height / Double(rows + 1) + sin(position * 4 * .pi) * 8
                stroke.append(VectorInkSample(x: x, y: y, radius: 0.35 + position * 4, pressure: position))
            }
            let color = row.isMultiple(of: 2) ? [0.12, 0.09, 0.18, 1] : [0.5, 0.18, 0.62, 0.72]
            ink.strokes.append(VectorInkStroke(samples: stroke, rgba: color))
        }
        var layer = DomainLayer.vectorInk()
        layer.name = "Pressure ramps and fine lines"
        layer.payload = try JSONEncoder().encode(ink)
        return layer
    }
}
