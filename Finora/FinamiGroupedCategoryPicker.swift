import SwiftUI

/// Select only existing category identities. Group headings are not financial categories.
struct FinamiGroupedCategoryPicker: View {
    let categories: [String]
    let parents: [String: String]
    let selection: String
    let choose: (String) -> Void
    var kind: Kind = .expense
    var navigate = false
    var body: some View {
        let grouped = FinamiCategoryHierarchy.sections(categories, parents: parents)
        let groups = grouped.map { group in
            FinamiSelectionGroup(id: group.name, title: group.name, options: group.categories.map { category in
                FinamiSelectionOption(id: category, title: category, icon: finamiCategoryDisplayIcon(category, kind: kind))
            })
        }
        let selectedGroup = FinamiCategoryHierarchy.group(selection, parents: parents)
        FinamiOperationSelection(title: "Категорія", identifier: "qa.editor.category", groups: groups, selection: Binding(get: { selection }, set: { value in if categories.contains(value) { choose(value) } }), searchable: true, selectionLabel: selectedGroup == selection ? selection : selectedGroup + " / " + selection, navigate: navigate)
    }
}
