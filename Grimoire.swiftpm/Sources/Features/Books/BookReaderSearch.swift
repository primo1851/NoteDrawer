import SwiftUI
import UIKit

// The search-in-book sheet, split from BookReader.swift.
extension BookReaderView {
    var searchSheet: some View {
        NavigationStack {
            List {
                if searchText.trimmingCharacters(in: .whitespaces).count < 2 || (searchHits.isEmpty && !searching) {
                    EmptyView() // The empty state over the list says why.
                } else if searching && searchHits.isEmpty {
                    HStack { ProgressView(); Text("Searching…").foregroundStyle(chrome.secondary) }
                        .listRowBackground(chrome.background)
                } else {
                    let groups = searchGroups
                    ForEach(groups, id: \.chapter) { group in
                        Section("\(group.title) · \(group.hits.count)") {
                            ForEach(group.hits) { hit in
                                Button { openSearchHit(hit) } label: { searchRow(hit) }.buttonStyle(.plain)
                                    .listRowBackground(chrome.background)
                            }
                        }
                    }
                    if searchHits.count >= BookSearch.maxHits {
                        Text("Showing the first \(BookSearch.maxHits) places. Search for more words to narrow it down.")
                            .manuscriptText(.caption).foregroundStyle(chrome.secondary)
                            .listRowBackground(chrome.background)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .overlay {
                if searchText.trimmingCharacters(in: .whitespaces).count < 2 {
                    ManuscriptEmptyState("Search this book", symbol: "magnifyingglass", note: "Type at least two letters. Case and accents are ignored.")
                } else if searchHits.isEmpty && !searching {
                    ManuscriptEmptyState("No results for “\(searchText)”", symbol: "magnifyingglass", note: "Check the spelling or try another word.")
                }
            }
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search this book")
            .task(id: searchText) { await runSearch() }
            .navigationTitle(searchHits.isEmpty ? "Search" : "\(searchHits.count) found")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { showingSearch = false } }
        }
        .readerSheet(chrome)
    }

    struct SearchGroup {
        var chapter: Int
        var title: String
        var hits: [BookSearchHit]
    }

    var searchGroups: [SearchGroup] {
        var groups: [SearchGroup] = []
        for hit in searchHits {
            if groups.last?.chapter == hit.start.chapter { groups[groups.count - 1].hits.append(hit) }
            else { groups.append(SearchGroup(chapter: hit.start.chapter, title: hit.chapterTitle, hits: [hit])) }
        }
        return groups
    }

    func searchRow(_ hit: BookSearchHit) -> some View {
        let line = Text(hit.before) + Text(hit.match).bold().foregroundColor(chrome.text) + Text(hit.after)
        return VStack(alignment: .leading, spacing: 3) {
            line.manuscriptText(.callout).lineLimit(3)
            if let book, book.source == .pdf, let page = book.sourcePage(at: hit.start) {
                Text("Page \(page)").manuscriptText(.caption).foregroundStyle(chrome.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    func runSearch() async {
        let query = searchText
        guard let book, query.trimmingCharacters(in: .whitespaces).count >= 2 else { searchHits = []; searching = false; return }
        searching = true
        try? await Task.sleep(nanoseconds: 250_000_000)
        guard !Task.isCancelled else { return }
        let found = await Task.detached(priority: .userInitiated) { BookSearch.hits(in: book, for: query) }.value
        guard !Task.isCancelled else { return }
        searchHits = found
        searching = false
    }

    func openSearchHit(_ hit: BookSearchHit) {
        showingSearch = false
        go(to: hit.start, remember: true)
        guard !showsOriginal, let layout, let range = layout.range(from: hit.start, to: hit.end) else { return }
        target = (range.location, range.length, UUID())
    }
}
