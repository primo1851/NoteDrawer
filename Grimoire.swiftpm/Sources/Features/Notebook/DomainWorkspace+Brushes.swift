import SwiftUI
import PhotosUI
import UIKit
import CryptoKit
import UniformTypeIdentifiers

// Brushes and writing brushes, split from DomainWorkspace.swift.
extension DomainWorkspace {
    var selectionActions: some View {
        HStack(spacing: 8) {
            Button { copySelection() } label: { Label("Copy", systemImage: "doc.on.doc") }
                .accessibilityHint("Copies the selection to paste on any page, in any notebook or in another app.")
            Button { copySelection(cut: true) } label: { Label("Cut", systemImage: "scissors") }
            Button { duplicateSelection() } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
            Button(role: .destructive) { deleteSelection() } label: { Label("Delete", systemImage: "trash") }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.bordered)
        .disabled(!canEditSelection)
    }
    func useVectorPen(){selectedBrushKey="vector:pen";useVectorProfile(nil)}
    func useVectorProfile(_ profile:VectorBrushProfile?){
        eraseInk=false;smudgeInk=false;liveBrush=nil
        let size=profile?.size ?? 3
        if let id=(currentLayer?.kind == .vectorInk && LayerTree.isVisible(page.layers,active) ? active:LayerTree.topVisible(page.layers,kind:.vectorInk)){updateLayer(id){$0.vectorBrushProfile=profile;$0.brushSize=size};selected=id}
        else{var l=DomainLayer.vectorInk();l.vectorBrushProfile=profile;l.brushSize=size;model.execute([.addLayer(page.id,l)]);selected=l.id}
        sizeDraft=size;opacityDraft=profile?.opacity ?? 1
    }
    func useBrush(_ brush:NativeBrush){
        if brush.renderingMethod == .solidVector{useVectorProfile(brush.vectorProfile);return}
        liveBrush=brush;eraseInk=false;smudgeInk=false
        if let layer = currentLayer, layer.kind == .raster, layer.brushDefinition != nil,
           !layer.isWritingBrushLayer, layer.assetID == nil, LayerTree.isVisible(page.layers, layer.id) {sizeDraft=brush.settings.size;opacityDraft=brush.settings.opacity;if let id=active{updateLayer(id){$0.brushSize=brush.settings.size}};return}
        do {
            let definition=try JSONEncoder().encode(brush)
            var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=1
            if let space=CGColorSpace(name:CGColorSpace.sRGB),let color=UIColor(inkColor).cgColor.converted(to:space,intent:.relativeColorimetric,options:nil),let values=color.components,values.count==4 {r=values[0];g=values[1];b=values[2];a=values[3]} else {UIColor(inkColor).getRed(&r,green:&g,blue:&b,alpha:&a)}
            let target=page.brushTarget(preferred:active)
            if let id=target {
                updateLayer(id){$0.brushDefinition=definition;$0.inkRGBA=[Float(r),Float(g),Float(b),Float(a)];$0.brushSize=brush.settings.size}
                selected=id
            } else {
                var l=DomainLayer(name:"Drawing",kind:.raster);l.brushDefinition=definition;l.inkRGBA=[Float(r),Float(g),Float(b),Float(a)];l.brushSize=brush.settings.size
                model.execute([.addLayer(page.id,l)]);selected=l.id
            }
            sizeDraft=brush.settings.size;opacityDraft=brush.settings.opacity
        } catch {model.status=error.localizedDescription}
    }
    @discardableResult
    func useWritingBrush(_ source: NativeBrush, key: String?, width: Double? = nil) -> Bool {
        var brush = source
        brush.renderingMethod = .automatic
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            let definition = try encoder.encode(brush)
            let target = WorkspaceToolMode.writingLayer(in: page.layers, preferred: active, tool: .brush)
            let previousSize = LayerTree.find(page.layers, target)?.brushSize
            let range = brush.sizeRange
            let size = range.value(range.fraction(width ?? previousSize ?? min(6, brush.settings.size)))
            var next = page
            let id = next.applyWritingBrush(definition, size: size, color: nil, preferred: target)
            model.execute([.replacePage(next)])
            guard LayerTree.find(page.layers, id)?.brushDefinition == definition else {
                statusAlert = true
                return false
            }
            recentWritingBrushes.removeAll { $0.brush.id == brush.id || (key != nil && $0.key == key) }
            recentWritingBrushes.insert((brush, key), at: 0)
            if recentWritingBrushes.count > 4 { recentWritingBrushes.removeLast() }
            writingBrushCache = (definition, brush)
            writingBrushArchive = key.map { (definition, $0) }
            selected = id
            writingLayers[page.id] = id
            soloLayer = nil
            eraseInk = false
            smudgeInk = false
            sizeDraft = size
            opacityDraft = brush.settings.opacity
            closePanels()
            return true
        } catch {
            model.status = error.localizedDescription
            statusAlert = true
            return false
        }
    }

    var writingBrushSettings: some View {
        NavigationStack {
            Form {
                if let brush = activeBrush, let layerID = activeWritingLayer {
                    Section(brush.name) {
                        let range = brush.sizeRange
                        Slider(value: $sizeDraft, in: range.lower...range.upper, onEditingChanged: { editing in
                            if !editing { updateLayer(layerID) { $0.brushSize = sizeDraft } }
                        }) { Text("Brush size") }
                            .accessibilityValue("\(sizeDraft.formatted(.number.precision(.fractionLength(0...1)))) points")
                        Text("Size \(sizeDraft.formatted(.number.precision(.fractionLength(0...1)))) pt")
                        Slider(value: $opacityDraft, in: 0.05...1) { Text("Opacity") }
                        Text("Opacity \(Int(opacityDraft * 100))%")
                    }
                }
            }
            .scrollContentBackground(.hidden).grimoireSheetSurface()
            .navigationTitle("Writing brush")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { showWritingBrushSettings = false } }
        }.presentationDetents([.medium, .large])
    }

    var effectiveMenuOpacity:Double {ToolInteraction.menuOpacity(menuOpacity,reduceTransparency:reduceTransparency)}
    var menuOpacityBinding:Binding<Double> {Binding(get:{ToolInteraction.menuOpacity(menuOpacity,reduceTransparency:false)},set:{menuOpacity=ToolInteraction.menuOpacity($0,reduceTransparency:false)})}
}
