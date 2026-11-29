import SwiftUI

struct FinamiGroupedCategoryPicker: View {
    let categories: [String]
    let parents: [String: String]
    let selection: String
    let choose: (String) -> Void
    @State private var showGroups = false
    @State private var showChildren = false
    private var groups: [String] { FinamiCategoryHierarchy.groups(categories, parents: parents) }
    private var selectedGroup: String { FinamiCategoryHierarchy.group(selection, parents: parents) }
    var body: some View {
        Button { showGroups = true } label: {
            HStack { Text("Категорія").foregroundStyle(.primary); Spacer(); Text(selectedGroup).foregroundStyle(Color.accentColor); Image(systemName: "chevron.up.chevron.down").font(.caption) }
        }.sheet(isPresented: $showGroups) {
            NavigationStack {
                List(groups, id: \.self) { group in
                    Button {
                        if children(group).contains(group) { choose(group) }
                        else if let first = children(group).first { choose(first) }
                        showGroups = false
                    } label: {
                        HStack { FinamiIconTile(icon:finamiCategoryDisplayIcon(group,kind:.expense),tint:.accentColor,side:40); Text(group).foregroundStyle(.primary); Spacer(); if group == selectedGroup { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor) } }
                    }
                }.navigationTitle("Категорії").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрити") { showGroups = false } } }
            }.presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        }
        if children(selectedGroup).count > 1 || !children(selectedGroup).contains(selectedGroup) {
            Button { showChildren = true } label: {
                HStack { Text("Підкатегорія").foregroundStyle(.primary); Spacer(); Text(selection == selectedGroup ? "Без підкатегорії" : selection).foregroundStyle(Color.accentColor); Image(systemName: "chevron.up.chevron.down").font(.caption) }
            }.sheet(isPresented: $showChildren) {
                NavigationStack {
                    List(children(selectedGroup), id: \.self) { child in
                        Button { choose(child); showChildren = false } label: {
                            HStack { FinamiIconTile(icon:finamiCategoryDisplayIcon(child,kind:.expense),tint:.accentColor,side:40); Text(child == selectedGroup ? "Без підкатегорії" : child).foregroundStyle(.primary); Spacer(); if child == selection { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor) } }
                        }
                    }.navigationTitle(selectedGroup).navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрити") { showChildren = false } } }
                }.presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
            }
        }
    }
    private func children(_ group: String) -> [String] { categories.filter { FinamiCategoryHierarchy.group($0, parents: parents) == group } }
}
