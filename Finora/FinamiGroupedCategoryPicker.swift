import SwiftUI

/// Select only existing category identities. Group headings are not financial categories.
struct FinamiGroupedCategoryPicker: View {
    let categories: [String]
    let parents: [String: String]
    let selection: String
    let choose: (String) -> Void
    var kind: Kind = .expense
    var navigate = false
    var identifier = "qa.editor.category"
    private func option(_ category: String) -> FinamiSelectionOption<String> {
        FinamiSelectionOption(id: category, title: category, icon: finamiCategoryDisplayIcon(category, kind: kind))
    }
    var body: some View {
        let grouped = FinamiCategoryHierarchy.sections(categories, parents: parents)
        // Standalone categories share one grid instead of wasting a whole row each.
        let standalone = grouped.filter { $0.categories.count == 1 && $0.categories.first == $0.name }.flatMap(\.categories)
        let sections = grouped.filter { !($0.categories.count == 1 && $0.categories.first == $0.name) }
        let groups = sections.map { group in
            FinamiSelectionGroup(id: "group:" + group.name, title: group.name, options: group.categories.map(option))
        } + (standalone.isEmpty ? [] : [FinamiSelectionGroup(id: "standalone", title: "Окремі категорії", options: standalone.map(option))])
        let selectedGroup = FinamiCategoryHierarchy.group(selection, parents: parents)
        FinamiOperationSelection(title: "Категорія", identifier: identifier, groups: groups, selection: Binding(get: { selection }, set: { value in if categories.contains(value) { choose(value) } }), searchable: true, selectionLabel: selectedGroup == selection ? selection : selectedGroup + " / " + selection, navigate: navigate, compactGrid: true)
    }
}
