import SwiftUI

// «Архів розстрочок»: closed contracts by year, and the dates of all their payments. Changes go through the usual commands.

extension Store {
    var installmentArchive: FinamiInstallmentArchive {
        FinamiInstallmentArchive(obligations: db.obligations, removed: db.removedInstallments ?? [], records: db.paidRecords ?? [])
    }
}
struct FinamiLookInstallmentArchive: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    @Environment(\.finamiMask) private var mask
    private func hidden(_ entry: FinamiInstallmentArchive.Entry) -> Bool { mask || s.paymentMasked(entry.id) }
    private func month(_ date: Date) -> String { finamiLookMonthShort(date) }
    private func detail(_ entry: FinamiInstallmentArchive.Entry) -> String {
        var parts: [String] = []
        if let first = entry.first, let last = entry.last {
            parts.append(Calendar.current.isDate(first, equalTo: last, toGranularity: .month) ? month(last) : month(first) + " – " + month(last))
            parts.append("\(entry.records.count) " + finamiUkrainianCount(entry.records.count, "платіж", "платежі", "платежів"))
        }
        if entry.contract.remaining > 0 { parts.append("не доплачено") } else if entry.early { parts.append("достроково") }
        return parts.isEmpty ? "сплачено повністю" : parts.joined(separator: " · ")
    }
    private func row(_ entry: FinamiInstallmentArchive.Entry) -> some View {
        NavigationLink { FinamiLookArchivedInstallment(id: entry.id).environment(\.finamiMask, mask) } label: {
            HStack(spacing: 8) {
                FinamiLookLine(entry.contract.name, detail: detail(entry), value: hidden(entry) ? "••••" : finamiShortMoney(entry.contract.paid)) {
                    FinamiLookIcon(symbol: entry.contract.remaining > 0 ? "archivebox" : "checkmark", mark: entry.contract.remaining > 0 ? .blue : .green, side: 36, paid: entry.contract.remaining == 0)
                }
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(look.muted).accessibilityHidden(true)
            }.frame(minHeight: 60).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("qa.look.archive." + entry.id)
    }
    private func title(_ year: FinamiInstallmentArchive.Year) -> String {
        let name = year.year.map(String.init) ?? "Без дат оплат"
        let sum = year.entries.contains(where: hidden) ? "••••" : year.paid.map { finamiShortMoney($0) } ?? "недоступно"
        return name + " · сплачено " + sum
    }
    var body: some View {
        let archive = s.installmentArchive
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if archive.years.isEmpty { FinamiLookEmpty(text: "Закритих розстрочок ще немає.", icon: "archivebox") }
                ForEach(archive.years) { year in
                    Text(title(year)).font(.footnote).monospacedDigit().foregroundStyle(look.muted).padding(.top, 8).accessibilityAddTraits(.isHeader)
                    FinamiLookCard(padding: 0) {
                        VStack(spacing: 0) {
                            ForEach(year.entries) { entry in
                                if entry.id != year.entries.first?.id { Divider().overlay(look.line) }
                                row(entry)
                            }
                        }.padding(.horizontal, 14).padding(.vertical, 4)
                    }
                }
                if !archive.years.isEmpty { FinamiLookNote(text: "Натисни розстрочку, щоб побачити дати всіх оплат.") }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.bottom, 24)
        }.finamiPage().navigationTitle("Архів розстрочок").navigationBarTitleDisplayMode(.inline).accessibilityIdentifier("qa.look.archive")
    }
}
/// One closed contract. It shows the saved record, so a change made elsewhere is seen at once.
struct FinamiLookArchivedInstallment: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    @Environment(\.finamiMask) private var mask
    @Environment(\.dismiss) private var dismiss
    let id: String
    @State private var operation: Operation?
    @State private var edit: Obligation?
    @State private var removing: FinamiInstallmentArchive.Entry?
    @State private var saving = false
    private var hidden: Bool { mask || s.paymentMasked(id) }
    private func money(_ value: Int64) -> String { hidden ? "••••" : finamiShortMoney(value) }
    private func payment(_ record: FinamiPaidRecord) -> some View {
        let linked = record.operationID.flatMap { id in s.db.operations.first { $0.id == id } }
        let account = record.accountID.map { s.accountName($0) } ?? "Без списання"
        let face = FinamiLookLine(record.paidDate.formatted(FinamiDateText.day), detail: record.operationID != nil && linked == nil ? account + " · операцію видалено" : account,
                                  value: s.paidRecordAmount(record, masked: mask), valueColor: look.positive) {
            FinamiLookIcon(symbol: "checkmark", mark: .green, side: 32, paid: true)
        }.frame(minHeight: 56).contentShape(Rectangle())
        return Group {
            if let linked { Button { operation = linked } label: { face }.buttonStyle(.plain).accessibilityHint("Відкрити операцію") } else { face.accessibilityElement(children: .combine) }
        }
    }
    private func content(_ entry: FinamiInstallmentArchive.Entry) -> some View {
        let contract = entry.contract
        return VStack(alignment: .leading, spacing: 12) {
            FinamiLookCard(padding: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(contract.name).font(.headline).fixedSize(horizontal: false, vertical: true)
                    FinamiLookPair(money(contract.paid), weight: .semibold) { Text("Сплачено").foregroundStyle(look.muted) }.font(.subheadline)
                    if contract.remaining > 0 { FinamiLookPair(money(contract.remaining), color: look.warning) { Text("Не доплачено").foregroundStyle(look.muted) }.font(.subheadline) }
                }
            }
            FinamiLookCard(padding: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    FinamiLookHeading(title: "Оплати", value: entry.records.isEmpty ? nil : "\(entry.records.count)").frame(minHeight: 48)
                    if entry.records.isEmpty { Text("Дат немає: ці оплати були ще до того, як розстрочку додали.").font(.subheadline).foregroundStyle(look.muted).padding(.bottom, 14).fixedSize(horizontal: false, vertical: true) }
                    ForEach(entry.records) { record in
                        Divider().overlay(look.line)
                        payment(record)
                    }
                }.padding(.horizontal, 14).padding(.vertical, 2)
            }
            FinamiLookButtons {
                if entry.restorable { Button("Повернути") { restore(contract) }.buttonStyle(FinamiLookButtonStyle()).accessibilityIdentifier("qa.look.archive.restore") }
                if !entry.removed { Button("Змінити") { edit = contract }.buttonStyle(FinamiLookButtonStyle()) }
                Button("Видалити") { removing = entry }.buttonStyle(FinamiLookButtonStyle(role: .danger)).accessibilityIdentifier("qa.look.archive.delete")
            }.disabled(saving)
            if entry.restorable { FinamiLookNote(text: "Повернення відновить графік. Нагадування та прив’язку до партнерської групи налаштуй повторно.") }
        }
    }
    private func restore(_ contract: Obligation) {
        saving = s.perform(.restoreInstallment(contract)) { done in saving = false; if done { dismiss() } }
    }
    private func delete(_ entry: FinamiInstallmentArchive.Entry) {
        saving = s.perform(finamiDeleteArchived(entry), forceSnapshot: true) { done in saving = false; if done { dismiss() } }
    }
    var body: some View {
        let entry = s.installmentArchive.entry(id)
        ScrollView {
            Group { if let entry { content(entry) } else { FinamiLookEmpty(text: "Цієї розстрочки в архіві вже немає.", icon: "archivebox") } }
                .foregroundStyle(look.ink).padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
        }.finamiPage().navigationTitle("Розстрочка").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $operation) { OpEditor(.saved($0)).environment(\.finamiMask, mask).environmentObject(s) }
            .sheet(item: $edit) { ObligationEditor(.saved($0)).environment(\.finamiMask, mask).environmentObject(s) }
            .alert("Видалити розстрочку з архіву назавжди?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { entry in
                Button("Видалити назавжди", role: .destructive) { delete(entry) }
                Button("Скасувати", role: .cancel) {}
            } message: { _ in Text("Зникне лише запис розстрочки, повернути його не можна. Операції та баланси не зміняться.") }
    }
}
