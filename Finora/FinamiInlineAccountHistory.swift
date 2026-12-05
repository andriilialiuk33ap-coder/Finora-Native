import SwiftUI

struct FinamiInlineAccountHistory: View {
    @EnvironmentObject private var s: Store
    let accountID: String
    let blockMasked: Bool
    @State private var search = ""
    @State private var kind = "all"
    @State private var category = "all"
    @State private var pageSize = 30
    @State private var monthOnly = false
    @State private var edit: FinamiEdit<Operation>?
    private var account: Account? { s.db.accounts.first { $0.id == accountID } }
    private var calendar: Calendar { Calendar.current }
    private var rows: [Operation] {
        s.queryHistory(.init(kind: kind, account: accountID, category: category, search: search, sort: .newest, hideAmounts: blockMasked || s.privateAmounts, from: monthOnly ? calendar.dateInterval(of: .month, for: Date())?.start : nil, until: monthOnly ? calendar.dateInterval(of: .month, for: Date())?.end : nil))
    }
    private var groups: [Date] { Array(Set(rows.prefix(pageSize).map { calendar.startOfDay(for: $0.date) })).sorted(by: >) }
    private func signed(_ o: Operation) -> Int64 { o.kind == .transfer && o.destination == accountID ? (o.destinationMinor ?? o.amount) : o.signedNative }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Транзакції рахунку").font(.headline)
                Spacer()
                Menu {
                    ForEach([Kind.expense, .income, .transfer], id: \.self) { type in
                        Button(type.title) { if let a = account { edit = .new(Operation(kind: type, category: "Без категорії", account: a.id, entryCurrency: a.code)) } }
                    }
                } label: { Image(systemName: "plus.circle.fill").font(.title2) }.accessibilityLabel("Додати операцію рахунку")
            }
            TextField("Пошук операцій", text: $search).textFieldStyle(.roundedBorder)
            Picker("Тип", selection: $kind) {
                Text("Усі").tag("all"); Text("Витрати").tag("expense"); Text("Доходи").tag("income"); Text("Перекази").tag("transfer")
            }.pickerStyle(.segmented)
            Toggle("Лише поточний місяць", isOn: $monthOnly)
            Picker("Категорія", selection: $category) {
                Text("Усі").tag("all")
                ForEach(Array(Set(s.historyForAccount(accountID).map(\.category))).sorted(), id: \.self) { Text($0).tag($0) }
            }
            if let a = account {
                if rows.isEmpty { Text("Немає операцій").foregroundStyle(.secondary) }
                let visible = Array(rows.prefix(pageSize))
                ForEach(groups, id: \.self) { day in
                    Text(day.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: Locale(identifier: "uk_UA")))).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(visible.filter { calendar.isDate($0.date, inSameDayAs: day) }) { o in
                        Button { edit = .saved(o) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(o.note.isEmpty ? o.category : o.note).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                                    Text(o.displayKindTitle + " · " + o.date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: Locale(identifier: "uk_UA")))).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 6)
                                Text(blockMasked || s.operationAmountsMasked(o) || a.hideAmounts == true ? "••••" : currencyMoney(signed(o), a.code)).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.primary)
                            }.frame(minHeight: 44)
                        }.buttonStyle(.plain)
                        Divider()
                    }
                }
                if rows.count > pageSize { Button("Показати ще") { pageSize += 30 } }
            }
        }.padding(14).modifier(FinamiCardStyle(tint: .teal))
            .sheet(item: $edit) { OpEditor($0, preserveAccount: true) }
    }
}
