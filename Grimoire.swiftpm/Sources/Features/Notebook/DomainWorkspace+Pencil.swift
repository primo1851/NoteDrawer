import SwiftUI
import PhotosUI
import UIKit
import CryptoKit
import UniformTypeIdentifiers

// Apple Pencil squeeze and shortcuts, split from DomainWorkspace.swift.
extension DomainWorkspace {
    func squeeze(at windowPoint:CGPoint?){
        guard !focus,!library,!settingsOpen,!transforming else{return}
        switch squeezeAction {
        case "Quick actions":
            let next = !quickActions
            closePanels()
            if next {panelPlacement = .hover(quickMenuCoordinates.local(windowPoint));quickActions=true}
        case "Eraser":closePanels();toggleEraser()
        case "Brushes":
            let next = !studio
            closePanels()
            eraseInk = false
            smudgeInk = false
            if next { panelPlacement = .hover(quickMenuCoordinates.local(windowPoint)); studio = true }
        case "Undo":model.undo()
        default:let next = !colors;closePanels();if next {panelPlacement = .hover(quickMenuCoordinates.local(windowPoint));colors=true}
        }
    }
    func runShortcut(_ action:PencilShortcut){
        let nextPlacement=panelPlacement.afterSelecting(action)
        if action == .smudge { setToolMode(.draw) }
        closePanels()
        panelPlacement=nextPlacement
        switch action {
        case .brush:
            if toolMode == .write && activeWritingLayer == nil { activatePen() }
            else { eraseInk = false; smudgeInk = false }
        case .brushes:eraseInk=false;smudgeInk=false;studio=true
        case .eraser:smudgeInk=false;eraseInk=true
        case .smudge:
            if currentLayer?.kind == .raster && currentLayer?.brushDefinition != nil {eraseInk=false;smudgeInk=true}
            else {model.status="Select an advanced brush layer to smudge";statusAlert=true}
        case .colors:colors=true
        case .eyedropper:pickingColor = !precisionMode
        case .layers:layers=true
        case .pages:pages=true
        case .undo:model.undo()
        case .redo:model.redo()
        case .fit:fit += 1
        case .focus:focus.toggle()
        case .newLayer:add(toolMode == .write ? .vectorInk : .raster)
        case .none:break
        }
    }
    func shortcutEnabled(_ action:PencilShortcut)->Bool {
        switch action {
        case .none:return false
        case .undo:return model.history.canUndo
        case .redo:return model.history.canRedo
        default:return true
        }
    }
    var squeezeMenu:some View {
        VStack(alignment:.leading,spacing:7){
            HStack{Label("Quick actions",systemImage:"sparkles").font(.caption.weight(.semibold));Spacer(minLength:0);Button{closePanels();settingsOpen=true}label:{Image(systemName:"slider.horizontal.3").frame(width:32,height:32)}.buttonStyle(.plain).grimoireTip("Customize squeeze shortcuts")}
            ScrollView {
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:6),count:3),spacing:6){
                    ForEach(Array(PencilQuickMenu.decode(squeezeSlots).enumerated()),id:\.offset){ item in
                        Button{runShortcut(item.element)}label:{
                            VStack(spacing:4){Image(systemName:item.element.symbol).font(.system(size:19));Text(item.element.rawValue).font(.caption2).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)}
                                .frame(maxWidth:.infinity).frame(height:56)
                                .background(ReleaseAppearance.tile,in:RoundedRectangle(cornerRadius:9))
                        }.buttonStyle(.plain).disabled(!shortcutEnabled(item.element)).opacity(shortcutEnabled(item.element) ? 1 : 0.42).grimoireTip(item.element.rawValue, detail: HoverHelp.detail(item.element.rawValue))
                    }
                }
            }.scrollBounceBehavior(.basedOnSize)
        }.padding(10)
    }
    func slotBinding(_ index:Int)->Binding<PencilShortcut> {
        Binding(get:{PencilQuickMenu.decode(squeezeSlots)[index]},set:{squeezeSlots=PencilQuickMenu.replacing(squeezeSlots,slot:index,with:$0)})
    }
}
