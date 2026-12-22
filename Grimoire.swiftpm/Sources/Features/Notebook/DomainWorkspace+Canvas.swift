import SwiftUI
import PhotosUI
import UIKit
import CryptoKit
import UniformTypeIdentifiers

// Canvas, split from DomainWorkspace.swift.
extension DomainWorkspace {
    /// Continuous scrolling (KAN-21): a stroke written past the foot of `entry`, shown `width`
    /// points wide, goes on to the next page, or to a new page after the last. One undo removes both parts.
    func pageBreak(after entry: DomainPage, width: CGFloat) -> (gap: Double, scale: Double, carry: ([VectorInkStroke]) -> Void)? {
        guard width > 0, entry.width > 0, toolMode == .write, !transforming,
              let index = model.document.pages.firstIndex(where: { $0.id == entry.id }) else { return nil }
        let documentID = model.document.id
        let following = model.document.pages.indices.contains(index + 1) ? model.document.pages[index + 1] : nil
        let nextWidth = following?.width ?? model.document.newPage(following: entry, layers: []).page.width
        let gap = PageBreak.screenGap * entry.width / Double(width)
        return (gap, nextWidth / entry.width, { strokes in
            guard model.document.id == documentID,
                  let at = model.document.pages.firstIndex(where: { $0.id == entry.id }) else { return }
            let pages = model.document.pages
            if pages.indices.contains(at + 1) {
                model.amend([.replacePage(PageBreak.receive(strokes, on: pages[at + 1]))])
            } else {
                // The page waiting after the last one: written on, it becomes a real page.
                let created = model.document.newPage(following: pages[at], layers: writingLayersForNewPage())
                if let nib = created.setupNib { writingLayers[created.page.id] = nib }
                model.amend([.addPage(PageBreak.receive(strokes, on: created.page))])
            }
        })
    }

    func editableCanvas(_ entry: DomainPage, embedded: Bool, partner: Bool = false, displayWidth: CGFloat? = nil) -> some View {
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
            if updated.swatches != nil {
                // The entry for a new swatch is part of writing it, so Undo takes both back.
                let hand = eraseInk ? nil : InkSwatch.Hand(
                    profile: layer.vectorBrushProfile, width: partner ? layer.brushSize ?? sizeDraft : sizeDraft,
                    opacity: partner ? layer.vectorBrushProfile?.opacity ?? 1 : opacityDraft)
                updated = SwatchBook.refreshed(updated, hand: hand)
            }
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
            shapedEraser: eraseInk && activeEraserBrush != nil, knife: scraping, hoverEnabled: hoverOutline,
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
                inkColor = Color(uiColor: color) // content color
                rememberColor()
            },
            palmGuard: palmGuard,
            fingerMovesPage: single && fingerPages,
            neighbors: neighbors,
            back: model.document.otherSide(of: entry.id),
            onPageTap: entry.swatches?.isEmpty == false && !transforming ? { point in
                guard model.document.id == documentID else { return }
                pickUpSwatch(at: point, on: entry.id)
            } : nil,
            pageBreak: embedded && !partner ? displayWidth.flatMap { pageBreak(after: entry, width: $0) } : nil,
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
            ScrollView(.vertical){LazyVStack(spacing:PageBreak.pageSpacing){
                ForEach(model.document.pages){entry in
                    VStack(spacing:PageBreak.nameSpacing){
                        if entry.id==page.id {
                            editableCanvas(entry,embedded:true,displayWidth:width).frame(width:width,height:width*CGFloat(entry.height/entry.width))
                        }else{
                            Button{selectPage(entry.id);scrollPage=entry.id}label:{PagePreview23(page:entry,maxWidth:width,maxDimension:1024).frame(width:width,height:width*CGFloat(entry.height/entry.width))}.buttonStyle(.plain).accessibilityLabel("Edit \(entry.name)")
                        }
                        // A fixed height: a stroke across the gap below lands where it was written (KAN-21).
                        Text(entry.name).manuscriptText(.caption).lineLimit(1).minimumScaleFactor(0.6)
                            .frame(height:PageBreak.nameHeight)
                            .foregroundStyle(entry.id==page.id ? ReleaseAppearance.accent : ReleaseAppearance.inkMuted)
                    }.id(entry.id)
                }
                // A blank page always waits after the last (KAN-21). It is not a page until it is
                // used: tapped, or written onto from the page above.
                if let last = model.document.pages.last {
                    Button{newPage()}label:{
                        RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small)
                            .fill(Color(uiColor: UIColor(red:0.96,green:0.94,blue:0.89,alpha:1)).opacity(0.55)) // content color
                            .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small).strokeBorder(ReleaseAppearance.inkMuted.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [6, 5])))
                            .overlay(alignment: .top) {
                                Label("New page", systemImage: "plus").manuscriptText(.callout).foregroundStyle(ReleaseAppearance.inkMuted).padding(.top, ReleaseAppearance.Spacing.section)
                            }
                            .frame(width:width,height:width*CGFloat(last.height/last.width))
                    }.buttonStyle(.plain).accessibilityLabel("Add page")
                }
            }.scrollTargetLayout().padding(.vertical,ReleaseAppearance.Spacing.panel).frame(maxWidth:.infinity)}
            .scrollPosition(id:$scrollPage,anchor:.center)
            .onAppear{scrollPage=page.id}
            .onChange(of:scrollPage){_,id in if let id=id,id != page.id {selectPage(id)}}
            .onChange(of:page.id){_,id in if scrollPage != id {scrollPage=id}}
        }.id(model.document.id)
    }
}
