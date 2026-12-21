import Foundation

/// Sorting the notebooks an update finds without a space (KAN-122).
func notebookSortingTest() {
    func notebook(_ title: String, space: String? = nil, pages: Int = 1, book: UUID? = nil) -> NotebookSummary {
        NotebookSummary(id: UUID(), revision: 1, title: title, pageCount: pages, tags: [], hasCustomCover: false,
                        space: space, bookID: book)
    }
    var list = SpaceList()
    let garden = list.add("Garden", symbol: "leaf")!
    let zinnia = notebook("Zinnia"), apple = notebook("apple", pages: 12, book: UUID()), moon = notebook("Moon")
    let filed = notebook("Meetings"), restored = notebook("Restored", space: "Reading")
    let orphan = notebook("Orphan", space: "Attic"), relabeled = notebook("Relabeled")
    let all = [zinnia, apple, moon, filed, restored, orphan, relabeled]
    let stored = LibrarySpace.assigning(
        LibrarySpace.assigning("{}", id: filed.id, to: .work), id: relabeled.id, to: LibrarySpace(key: "Attic"))

    // A label here or inside the notebook counts as sorted. One for a space this iPad lacks does not.
    var sorting = NotebookSorting(notebooks: all, stored: stored, list: list,
                                  recent: ["not an id", moon.id.uuidString, filed.id.uuidString, zinnia.id.uuidString, moon.id.uuidString])
    precondition(sorting.entries.map(\.title) == ["Moon", "Zinnia", "apple", "Orphan", "Relabeled"],
                 "recently opened first, then by title")
    precondition(sorting.entries[2].detail == "12 pages · notes beside a book" && sorting.entries[0].detail == "1 page")
    precondition(sorting.choices.isEmpty && sorting.remaining == 5 && sorting.progress == "None sorted yet",
                 "nothing is chosen for the owner")

    // Choices can change or be taken back, and the rest go in without touching them.
    sorting.choose(.grimoire, for: moon.id)
    sorting.choose(.work, for: moon.id)
    sorting.choose(garden, for: zinnia.id)
    sorting.choose(.reading, for: apple.id)
    sorting.choose(nil, for: apple.id)
    sorting.choose(.work, for: filed.id)
    precondition(sorting.choices == [moon.id: .work, zinnia.id: garden] && sorting.remaining == 3)
    precondition(sorting.progress == "2 of 5 sorted")
    sorting.putRest(in: .grimoire)
    precondition(sorting.remaining == 0 && sorting.choices[moon.id] == .work && sorting.choices[zinnia.id] == garden)
    precondition(sorting.choices[apple.id] == .grimoire && sorting.choices[filed.id] == nil)

    // Once saved, only the notebooks left alone are still unsorted, and other labels are untouched.
    let saved = LibrarySpace.assigning(stored, to: [moon.id: .work, zinnia.id: garden])
    let after = NotebookSorting(notebooks: all, stored: saved, list: list, recent: [])
    precondition(after.entries.map(\.title) == ["apple", "Orphan", "Relabeled"])
    let decoded = LibrarySpace.decode(saved, in: list)
    precondition(decoded[filed.id] == .work && decoded[zinnia.id] == garden && saved.contains("Attic"))
    precondition(LibrarySpace.assigning(stored, to: [:]) == stored, "saving no choices changes nothing")

    // It is offered once, to a library already in use.
    precondition(NotebookSorting.offers(alreadyOffered: false, welcomed: true, notebooks: 1))
    precondition(NotebookSorting.offers(alreadyOffered: false, welcomed: false, notebooks: 4))
    precondition(!NotebookSorting.offers(alreadyOffered: false, welcomed: false, notebooks: 1), "a new library")
    precondition(!NotebookSorting.offers(alreadyOffered: true, welcomed: true, notebooks: 9))
    print("PASS: notebooks without a space are listed once, and only the chosen ones are filed")
}
