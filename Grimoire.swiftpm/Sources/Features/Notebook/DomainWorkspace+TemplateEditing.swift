import SwiftUI

// Editing a template's own page in place (E8), split from DomainWorkspace.swift.
extension DomainWorkspace {
    /// Opens the template's page after the current one, placeholders as typed, to edit like any page.
    func editTemplate(_ template: PageTemplate) {
        if editingTemplate != nil { finishTemplateEdit(save: false) }
        var made = template.editingPage()
        made.sectionID = page.sectionID
        var scaffold: [DomainLayer] = []
        let drawable = LayerTree.rows(made.layers).contains { row in
            [.ink, .vectorInk, .raster].contains(row.layer.kind) && row.layer.assetID == nil
        }
        if !drawable {
            scaffold = writingLayersForNewPage()
            made.layers.append(contentsOf: scaffold)
        }
        model.execute([.insertPage(made, after: page.id), .selectPage(made.id)])
        model.synchronizeAssets()
        editingTemplate = template
        editingTemplatePageID = made.id
        editingTemplateScaffold = scaffold
        templateEditData = TemplateEditRecord(templateID: template.id, notebookID: model.document.id,
                                              pageID: made.id, scaffold: scaffold).encoded
        closePanels()
        Haptics.tap()
    }

    /// Saves the edited page over the template, or drops the changes; the page leaves the notebook either way.
    func finishTemplateEdit(save: Bool) {
        guard let template = editingTemplate, let id = editingTemplatePageID else { return }
        let edited = model.document.pages.first { $0.id == id }
        var saved: PageTemplate?
        if save, let edited {
            let updated = template.edited(from: edited, dropping: editingTemplateScaffold)
            do { try templateLibrary.save(updated); saved = updated }
            catch {
                model.status = "The template could not be saved. A page over 40 MB cannot be a template."
                statusAlert = true
                return
            }
        }
        if edited != nil, model.document.pages.count > 1 { model.execute([.removePage(id)]) }
        editingTemplate = nil
        editingTemplatePageID = nil
        editingTemplateScaffold = []
        templateEditData = ""
        if let saved {
            showToast("“\(saved.name)” saved", symbol: "doc.on.doc")
            offeringTemplateUpdate = saved
        }
    }

    /// Exports the template as its page looks now, saved or not.
    func exportEditedTemplate() {
        guard let template = editingTemplate, let edited = model.document.pages.first(where: { $0.id == editingTemplatePageID }),
              let data = try? TemplateFile.encode(template.edited(from: edited, dropping: editingTemplateScaffold)) else {
            model.status = "The template could not be exported."
            statusAlert = true
            return
        }
        exportType = .json
        exportName = TemplateFile.fileName(for: template)
        export = ExportFile(data: data)
        exporting = true
    }

    /// Picks a template edit back up when its notebook is open: after the app quit part way
    /// through, or on coming back from another notebook. The banner hides elsewhere.
    func resumeTemplateEdit(announce: Bool) {
        guard let record = TemplateEditRecord.decode(templateEditData) else {
            if !templateEditData.isEmpty { templateEditData = "" }
            return
        }
        let template = templateLibrary.load().first { $0.id == record.templateID }
            ?? StarterTemplates.all.first { $0.id == record.templateID }
        switch TemplateEditRecord.resume(record, openNotebook: model.document.id, notebooks: model.books,
                                         pages: model.document.pages.map(\.id), templateExists: template != nil) {
        case .elsewhere:
            editingTemplate = nil
            editingTemplatePageID = nil
            editingTemplateScaffold = []
        case .abandon:
            editingTemplate = nil
            editingTemplatePageID = nil
            editingTemplateScaffold = []
            templateEditData = ""
        case .resume:
            guard let template, editingTemplatePageID != record.pageID else { return }
            editingTemplate = template
            editingTemplatePageID = record.pageID
            editingTemplateScaffold = record.scaffold
            if announce {
                showToast("Still editing “\(template.name)”", symbol: "doc.badge.gearshape")
            }
        }
    }

    var templateEditBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "doc.badge.gearshape").foregroundStyle(ReleaseAppearance.accent)
            VStack(alignment: .leading, spacing: 1) {
                Text("Editing “\(editingTemplate?.name ?? "")”").manuscriptText(.headline).lineLimit(1)
                Text("Write {{Name}} for a field. Changes apply to new pages.").manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted).lineLimit(1)
            }
            Spacer(minLength: 8)
            if let id = editingTemplatePageID, page.id != id, model.document.pages.contains(where: { $0.id == id }) {
                Button("Show page") { model.execute([.selectPage(id)]) }.manuscriptText(.callout)
            }
            Menu {
                Button("Export…", systemImage: "square.and.arrow.up") { exportEditedTemplate() }
            } label: {
                Image(systemName: "ellipsis.circle").font(.grimoireSymbol(.body))
                    .frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget).contentShape(Rectangle())
            }
            .accessibilityLabel("Template actions")
            .disabled(!model.document.pages.contains { $0.id == editingTemplatePageID })
            Button("Cancel") { finishTemplateEdit(save: false) }.manuscriptText(.callout)
            Button("Save template") { finishTemplateEdit(save: true) }.manuscriptText(.callout).fontWeight(.semibold)
                .disabled(!model.document.pages.contains { $0.id == editingTemplatePageID })
        }
        .padding(ReleaseAppearance.Spacing.panel)
        .frame(maxWidth: 620)
        .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card, style: .continuous))
        .shadow(color: ReleaseAppearance.ink.opacity(0.14), radius: 14, y: 4)
        .padding(.horizontal, ReleaseAppearance.Spacing.inset).padding(.top, ReleaseAppearance.Spacing.control)
    }
}
