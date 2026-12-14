import SwiftUI
import UIKit
import PencilKit
import PhotosUI
import UniformTypeIdentifiers
import CryptoKit

struct NotebookWorkspace: View {
    @ObservedObject var store: Store; @Environment(\.scenePhase) private var phase
    @State private var active = 0; @State private var fit = 0; @State private var photo: PhotosPickerItem?; @State private var exporting = false; @State private var importing = false; @State private var export = ExportFile(data:Data()); @State private var reload = UUID()
    let names = ["Paint","Vector","Ink","Image"]
    var index: Int { store.book.selected }
    var page: Page { store.book.pages[index] }
    func edit(_ action: (inout Page)->Void) { action(&store.book.pages[index]); store.journal() }
    var body: some View {
        VStack(spacing:8) {
            HStack { Text("Grimoire").foregroundStyle(GrimoireTheme.accent).font(.headline); Spacer(); Menu("Notebooks") { Button("New notebook") { store.newBook(); reload = UUID() }; ForEach(store.books,id:\.self) { id in Button(store.title(id)) { store.commit(); store.open(id); reload = UUID() } } }; Button("Save") { store.commit() }; Button("Fit") { fit += 1 } }
            HStack { TextField("Notebook name",text:Binding(get:{store.book.name},set:{store.book.name=$0;store.journal()})); Button("Export") { store.commit(); do { export = ExportFile(data:try store.bytes()); exporting=true } catch { store.status=error.localizedDescription } }; Button("Import") { importing=true }; Menu("History") { ForEach(store.history,id:\.self) { u in Button(u.deletingPathExtension().lastPathComponent) { store.restore(u); reload=UUID() } } } }
            HStack { Picker("Page",selection:Binding(get:{index},set:{store.book.selected=$0;store.journal();reload=UUID()})) { ForEach(store.book.pages.indices,id:\.self) { i in Text("\(i+1) · \(store.book.pages[i].name)").tag(i) } }; Button("Add page") { store.book.pages.append(Page());store.book.selected=store.book.pages.count-1;store.journal();reload=UUID() }; TextField("Page name",text:Binding(get:{page.name},set:{v in edit{$0.name=v}})) }
            Picker("Layer",selection:$active) { ForEach(0..<4) { i in Text(names[i]).tag(i) } }.pickerStyle(.segmented)
            PersistSurface(page:page, active:active,fit:fit,onPaint:{ id,d in if page.id == id { edit{$0.dabs=d} } },onInk:{id,d in if page.id == id { edit{$0.ink=d} } },onVector:{id,p in if page.id == id { edit{$0.vector=p} } }).id(reload).frame(maxWidth:.infinity,maxHeight:.infinity)
            HStack { ForEach(0..<4) { i in Button { edit{$0.visible[i].toggle()} } label:{ Image(systemName:page.visible[i] ? "eye":"eye.slash");Text(names[i]).font(.caption) } } }
            HStack { Button("Raise") { edit{p in if let i=p.order.firstIndex(of:active),i<3 {p.order.swapAt(i,i+1)} } }; Button("Lower") { edit{p in if let i=p.order.firstIndex(of:active),i>0 {p.order.swapAt(i,i-1)} } }; PhotosPicker("Image",selection:$photo,matching:.images); Button("Clear layer") { edit{p in if active==0 {p.dabs=[]}; if active==2 {p.ink=Data()}; if active==3 {p.image=nil} };reload=UUID() } }
            HStack { Text("Opacity"); Slider(value:Binding(get:{page.opacity[active]},set:{v in edit{$0.opacity[active]=v}}),in:0...1);Text("Size");Slider(value:Binding(get:{page.size},set:{v in edit{$0.size=v}}),in:2...80) }
            Toggle("Multiply vector",isOn:Binding(get:{page.multiply},set:{v in edit{$0.multiply=v}}))
            Text(store.status).font(.caption); Text("Pencil draws · two fingers navigate · completed strokes journaled").font(.caption2)
        }.padding().tint(GrimoireTheme.accent).preferredColorScheme(.dark).onAppear{store.prepare();reload=UUID()}.onChange(of:phase){_,p in if p != .active {store.commit()} }.onChange(of:photo){_,item in let id=page.id;Task { if let d=try? await item?.loadTransferable(type:Data.self), let img=UIImage(data:d),let data=img.pngData(),page.id==id {edit{$0.image=data}} }}.fileExporter(isPresented:$exporting,document:export,contentType:.json,defaultFilename:store.book.name+".grimoire"){r in if case .failure(let e)=r {store.status=e.localizedDescription}}.fileImporter(isPresented:$importing,allowedContentTypes:[.json,.data]){r in do {let u=try r.get();let access=u.startAccessingSecurityScopedResource();defer{if access{u.stopAccessingSecurityScopedResource()}};store.importBook(try Data(contentsOf:u));reload=UUID()}catch{store.status=error.localizedDescription}}
    }
}
