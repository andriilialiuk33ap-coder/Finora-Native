import Foundation

// Pure report preparation, shared by PDF, CSV and XLSX. Kept outside SwiftUI
// so the same implementation can be compiled and tested on every CI runner.
struct FinamiExportReport {
    let sheets: [FinamiExportSheet]
    let operationRows: [[FinamiExportCell]]

    init(operations: [Operation], account: String?, accountNames: [String: String], includeAmounts: Bool, includeNotes: Bool, now: Date? = nil, calendar: Calendar = .current) {
        func text(_ value: String) -> FinamiExportCell { FinamiExportCell(value) }
        func money(_ value: Int64) -> FinamiExportCell {
            includeAmounts ? FinamiExportCell(minor: value) : FinamiExportCell("—")
        }
        let header = [finamiExportDateTitle(calendar), "Тип", "Сума UAH", "Категорія", "Рахунок", "Куди", "Опис", "Комісія UAH", "Оригінальна сума", "Оригінальна валюта", "Курс", "Чисті витрати UAH"].map(text)
        // A later operation stays in the list but not in the sums: the report shows what has happened, like the app.
        let planFrom = now.map { finamiPlannedFrom($0, calendar: calendar) } ?? .distantFuture
        var total = FinamiReportTotals()
        var planned = FinamiReportTotals()
        var monthly: [String: FinamiReportTotals] = [:]
        var categories: [String: Int64] = [:]
        var netCategories: [String: Int64] = [:]
        var allRows = [header]
        var incomeRows = [header]
        var expenseRows = [header]
        for o in operations {
            guard account == nil || o.account == account || (o.kind == .transfer && o.destination == account) else { continue }
            let later = o.date >= planFrom
            if later { planned.add(o, account: account) } else {
                o.eachShare { netCategories[$0, default: 0] += $1 }
                total.add(o, account: account)
                monthly[String(finamiExportDate(o.date, calendar: calendar).prefix(7)), default: FinamiReportTotals()].add(o, account: account)
            }
            var row: [FinamiExportCell] = []
            row.append(FinamiExportCell(date: o.date, calendar: calendar))
            row.append(text((o.kind == .receipt ? o.displayKindTitle + " · " + (o.receiptTreatment ?? .pending).title : o.displayKindTitle) + (later ? " · заплановано" : "")))
            row.append(money(o.amount))
            row.append(text(o.categoryText(includeAmounts ? { FinamiExportCell(minor: $0).text } : nil)))
            row.append(text(accountNames[o.account] ?? "—"))
            row.append(text(accountNames[o.destination] ?? ""))
            row.append(text(includeNotes ? o.note : ""))
            row.append(money(o.bankFee ?? 0))
            row.append(o.originalMinor.map(money) ?? text(includeAmounts ? "невідомо" : "—"))
            row.append(text(o.originalCurrency ?? "UAH"))
            row.append(text(includeAmounts ? (o.exchangeRate ?? "") : ""))
            row.append(money(o.expenseValue))
            allRows.append(row)
            switch o.kind {
            case .income: incomeRows.append(row)
            case .receipt:
                if o.countsAsIncome { incomeRows.append(row) }
                if o.isReimbursement { expenseRows.append(row) }
            case .expense:
                expenseRows.append(row)
                if !later { o.eachShare { categories[$0, default: 0] += $1 } }
            case .refund: expenseRows.append(row)
            default:
                if o.neutralFee != 0 {
                    expenseRows.append(row)
                    if !later { o.eachShare { categories[$0, default: 0] += $1 } }
                }
            }
        }
        var summary: [[FinamiExportCell]] = [
            [text("Показник"), text("UAH")],
            [text("Доходи"), money(total.income)],
            [text("Надходження"), money(total.incoming)],
            [text("Чисті витрати"), money(total.expense)],
            [text("Чистий потік"), money(total.net)]
        ]
        if planned.count > 0 {
            summary.append([text("Заплановані витрати (ще не настали)"), money(planned.expense)])
            summary.append([text("Заплановані надходження (ще не настали)"), money(planned.incoming)])
        }
        var categoryRows = [[text("Категорія"), text("Витрати UAH (брутто)"), text("Чисті витрати UAH")]]
        for key in Set(categories.keys).union(netCategories.keys).sorted() {
            categoryRows.append([text(key), money(categories[key] ?? 0), money(netCategories[key] ?? 0)])
        }
        var monthRows = [[text("Місяць"), text("Доходи UAH"), text("Надходження UAH"), text("Витрати UAH"), text("Чистий потік UAH")]]
        for key in monthly.keys.sorted() {
            guard let t = monthly[key] else { continue }
            monthRows.append([text(key), money(t.income), money(t.incoming), money(t.expense), money(t.net)])
        }
        operationRows = allRows
        sheets = [
            FinamiExportSheet(name: "Підсумок", rows: summary),
            FinamiExportSheet(name: "Операції", rows: allRows),
            FinamiExportSheet(name: "Категорії", rows: categoryRows),
            FinamiExportSheet(name: "Доходи", rows: incomeRows),
            FinamiExportSheet(name: "Витрати", rows: expenseRows),
            FinamiExportSheet(name: "Місяці", rows: monthRows)
        ]
    }

    var csvData: Data {
        // «Курс» is a text cell of the workbook, but Excel reads it in a CSV as a number or a date too.
        let rate = operationRows.first?.firstIndex { $0.text == "Курс" }
        let lines = operationRows.map { row in
            row.enumerated().map { column, cell in cell.numeric || column == rate ? finamiCSVNumber(cell.text) : finamiCSVText(cell.text) }.joined(separator: ";")
        }
        return Data(("\u{FEFF}" + lines.joined(separator: "\r\n")).utf8)
    }
}
