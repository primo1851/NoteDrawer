import SwiftUI
import PhotosUI
import UIKit
import CryptoKit
import UniformTypeIdentifiers

// Canvas, split from DomainWorkspace.swift.
extension DomainWorkspace {
    func editableCanvas(_ entry: DomainPage, embedded: Bool, partner: Bool = false) -> some View {
        let layerID: UUID?
        if toolMode == .write && !transforming {
            layerID = partner ? WorkspaceToolMode.writingLayer(in: entry.layers, preferred: nil) : activeWritingLayer
        } else if partner {
            layerID = LayerTree.rows(entry.layers).first {
                [.raster, .ink, .vectorInk].contains($0.layer.kind) && $0.layer.assetID == nil &&
                LayerTree.isVisible(entry.layers, $0.id)
            }?.id
        } else {
            layerID = active
        }
        let documentID=model.document.id
        let pair = readingDesk == nil ? nil : readingSplit
        var display=entry
        if floatingReference { display.referenceImage = nil }
        if transforming && lassoMode,let region=lassoRegion,let original=lassoOriginal,LayerTree.find(entry.layers,original.id)==original,lassoTransform != LassoTransform(){
            if pixelMode,let source=pixelSource,let preview=PixelArtwork.moved(source,page:entry,region:region,transform:lassoTransform,preview:true){LayerTree.edit(&display.layers,original.id){$0.kind = .image;$0.payload=preview;$0.brushDefinition=nil}}
            else if !pixelMode,let artwork=try? LassoArtwork(layer:original,region:region),let preview=try? artwork.transformed(lassoTransform,region:region){LayerTree.edit(&display.layers,original.id){$0.payload=preview}}
        }
        if let soloLayer,entry.id==page.id{display.layers=LayerTree.solo(display.layers,id:soloLayer)}
        let advanceWriting: ((WritingViewport) -> Void)?
        if writingMode && writingAutoAdvance && !embedded && !transforming &&
            !eraseInk && !smudgeInk && !pickingColor {
            advanceWriting = { next in
                guard model.document.id == documentID, page.id == entry.id,
                      writingMode, writingAutoAdvance else { return }
                writingX = next.x
                writingY = next.y
            }
        } else {
            advanceWriting = nil
        }

        let single = !embedded && !partner && !writingMode
        let neighbors = neighborPages(of: entry.id)
        let saveTransform: (UUID, LayerTransform) -> Void = { id, transform in
            guard model.document.id == documentID,
                  var updated = model.document.pages.first(where: { $0.id == entry.id }),
                  LayerTree.edit(&updated.layers, id, { $0.transform = transform }) else { return }
            model.execute([.replacePage(updated)])
        }

        let saveArtwork: (UUID, UUID, Data) -> Void = { pid, lid, data in
            guard !transforming, model.document.id == documentID,
                  var updated = model.document.pages.first(where: { $0.id == pid }),
                  let layer = LayerTree.find(updated.layers, lid), layer.assetID == nil,
                  LayerTree.edit(&updated.layers, lid, { $0.payload = data }) else { return }
            let previousRevision = model.document.revision
            model.execute([.replacePage(updated)])
            guard model.document.revision != previousRevision else { return }
            eraseJoin.pageID = pid; eraseJoin.time = ProcessInfo.processInfo.systemUptime
            if partner {
                model.execute([.selectPage(pid)])
                DispatchQueue.main.async {
                    if page.id == pid {
                        selected = lid
                        syncToolControls()
                    }
                }
            }
            if automaticOCR && [.ink, .vectorInk, .raster].contains(layer.kind) {
                pendingRecognition = RecognitionRequest(notebookID: documentID, pageID: pid)
            }
            if !eraseInk && !smudgeInk { rememberColor() }
        }

        // A spread partner writes with its own stored brush, width and opacity.
        let partnerBrushLayer: DomainLayer? = toolMode == .write && partner
            ? LayerTree.find(entry.layers, layerID).flatMap { $0.isWritingBrushLayer ? $0 : nil } : nil
        let writingPartnerBrush = partnerBrushLayer?.brushDefinition.flatMap { try? NativeBrush.decode($0) }
        let usesPartnerStyle = partnerBrushLayer != nil && !eraseInk && !smudgeInk
        let canvasSize = usesPartnerStyle ? (partnerBrushLayer?.brushSize ?? writingPartnerBrush?.settings.size ?? toolSize) : toolSize
        let canvasOpacity = usesPartnerStyle ? (writingPartnerBrush?.settings.opacity ?? toolOpacity) : toolOpacity
        return NotebookCanvas(
            page: display, selected: layerID, fit: fit,
            eraseInk: eraseInk, smudgeInk: smudgeInk, liveSize: canvasSize, liveOpacity: canvasOpacity,
            liveColor: UIColor(inkColor), liveBrush: usesPartnerStyle ? writingPartnerBrush : toolBrush,
            shapedEraser: eraseInk && activeEraserBrush != nil, hoverEnabled: hoverOutline,
            tapShortcuts: touchUndo, pickingColor: pickingColor,
            onUndo: { model.undo() }, onRedo: { model.redo() }, onPickColor: { point in
                guard model.document.id == documentID else { return }
                pickColor(at: point, from: display)
            },
            transforming: transforming, wideGamut: wideGamut, liveMasks: liveMasks, embedded: embedded,
            writingWindow: !focus && writingMode && !embedded ? WritingViewport(x: writingX, y: writingY, zoom: writingZoom) : nil,
            onWritingAdvance: advanceWriting, lassoEnabled: transforming && lassoMode,
            lassoRegion: lassoRegion, lassoTransform: lassoTransform,
            onLasso: { captureLasso($0) }, onLassoMove: { lassoTransform = $0 },
            onTap: { pencilDoubleTap() }, onSqueeze: { squeeze(at: $0) }, onTransform: saveTransform,
            objectFocus: embedded ? nil : objectFocus, exitPageOnly: focus ? { focus = false } : nil,
            pageMenu: focus ? { pageOnlyMenu = true } : nil, readingPosition: partner ? nil : readingPosition,
            holdToPick: holdToPickColor && !partner,
            onHoldPickedColor: { color in
                guard model.document.id == documentID else { return }
                inkColor = Color(uiColor: color)
                rememberColor()
            },
            palmGuard: palmGuard,
            fingerMovesPage: single && fingerPages,
            neighbors: neighbors,
            onTurnPage: { offset in
                guard model.document.id == documentID else { return }
                turnPage(from: entry.id, by: offset)
            },
            ribbon: single && showRibbon ? ribbonPlacement(on: entry.id) : nil,
            onRibbon: { action in
                guard model.document.id == documentID else { return }
                handleRibbon(action, on: entry.id)
            },
            attachments: single ? entry.attachmentList : nil,
            onAttachment: { action in
                guard model.document.id == documentID else { return }
                handleAttachment(action, on: entry.id)
            },
            pageStack: single && showPageEdges ? pageStack(of: entry.id) : nil,
            riffle: single && fingerPages ? model.document.pages : [],
            onRiffle: { index in
                guard model.document.id == documentID, model.document.pages.indices.contains(index) else { return }
                selectPage(model.document.pages[index].id)
            },
            onEraseHighlights: { pid, path, radius in
                guard model.document.id == documentID else { return }
                eraseHighlights(on: pid, path: path, radius: radius)
            },
            onCircleSelect: single && !focus ? { pid, lid, stroke, region in
                guard model.document.id == documentID else { return }
                circleSelect(page: pid, layer: lid, stroke: stroke, region: region)
            } : nil,
            onPencilLift: { pid, y in
                if eraseInk { eraserLifted(); return }
                guard model.document.id == documentID,
                      let current = model.document.pages.first(where: { $0.id == pid }),
                      EndlessPage.shouldGrow(current, afterWritingAt: y) else { return }
                extendPage(pid, automatic: true)
            },
            onPencilHold: { gesture in
                guard model.document.id == documentID else { return }
                pencilHold(gesture, on: entry.id)
            },
            commandCapture: drawingCommand,
            flatPencilGuides: flatPencilGuides,
            airGestures: airGestures,
            onAirGesture: { gesture, windowPoint in
                guard model.document.id == documentID else { return }
                runAirGesture(gesture, at: windowPoint, on: entry.id)
            },
            onHoverPreview: hoverPreviews ? { fraction, windowPoint in
                guard model.document.id == documentID else { return }
                showHoverPreview(fraction, at: windowPoint, on: entry.id)
            } : nil,
            onCommandStroke: { points in
                guard model.document.id == documentID else { return }
                runCommandStroke(points, on: entry.id)
            },
            onCommandCancel: { drawingCommand = false },
            desk: readingDesk,
            split: pair,
            savePairZoom: { zoom in
                guard let pair, pair.book == readingBookID, documentID == model.document.id else { return }
                readingSplit.zoom = zoom
            },
            onWritingContact: { [toolContact, model] down in toolContact.send(down); model.penDown = down },
            changed: saveArtwork
        ).id(entry.id)
    }
    var continuousCanvas:some View {
        GeometryReader { proxy in
            let width=max(1,min(proxy.size.width-32,900))
            ScrollView(.vertical){LazyVStack(spacing:16){
                ForEach(model.document.pages){entry in
                    VStack(spacing:4){
                        if entry.id==page.id {
                            editableCanvas(entry,embedded:true).frame(width:width,height:width*CGFloat(entry.height/entry.width))
                        }else{
                            Button{selectPage(entry.id);scrollPage=entry.id}label:{PagePreview23(page:entry,maxWidth:width,maxDimension:1024).frame(width:width,height:width*CGFloat(entry.height/entry.width))}.buttonStyle(.plain).accessibilityLabel("Edit \(entry.name)")
                        }
                        Text(entry.name).font(.caption2).foregroundStyle(entry.id==page.id ? ReleaseAppearance.accent : Color.secondary)
                    }.id(entry.id)
                }
                Button{newPage()}label:{Label("Add page",systemImage:"plus.rectangle.on.rectangle").padding(12)}.buttonStyle(.bordered)
            }.scrollTargetLayout().padding(.vertical,12).frame(maxWidth:.infinity)}
            .scrollPosition(id:$scrollPage,anchor:.center)
            .onAppear{scrollPage=page.id}
            .onChange(of:scrollPage){_,id in if let id=id,id != page.id {selectPage(id)}}
            .onChange(of:page.id){_,id in if scrollPage != id {scrollPage=id}}
        }.id(model.document.id)
    }
}
