#!/usr/bin/env bash
# Step A (2026-12-09): statements as the banks issue them. All data below is invented; it only copies the layout.
# - a Privat statement PDF wrapped in a signature file (CMS) is unwrapped;
# - PUMB totals count only operations dated inside the period; untyped rows are decided only by those totals;
# - PUMB totals may sit on the second-to-last page;
# - OTP: the labelled account number is read and «Розстрочка (…)» is an installment payment.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ condition:@autoclosure ()->Bool,_ label:String){precondition(condition(),label);print("PASS: "+label)}

// MARK: signed PDF
func tlv(_ tag: UInt8, _ body: [UInt8]) -> [UInt8] {
    let n = body.count
    if n < 0x80 { return [tag, UInt8(n)] + body }
    if n < 0x100 { return [tag, 0x81, UInt8(n)] + body }
    return [tag, 0x82, UInt8(n >> 8), UInt8(n & 0xFF)] + body
}
let pdf = Array("%PDF-1.4\n1 0 obj << >> endobj\ntrailer << >>\n%%EOF\n".utf8)
let signedData: [UInt8] = [0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x07, 0x02]
let dataType: [UInt8] = [0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x07, 0x01]
let digests = tlv(0x31, tlv(0x30, [0x06, 0x05, 0x2B, 0x0E, 0x03, 0x02, 0x1A]))
let content = tlv(0x30, dataType + tlv(0xA0, tlv(0x04, pdf)))
let cms = tlv(0x30, signedData + tlv(0xA0, tlv(0x30, [0x02, 0x01, 0x01] + digests + content + tlv(0x31, []))))
check(bankUnwrapSignedPDF(Data(cms)) == Data(pdf), "the PDF inside a DER signature file")
// BER: indefinite lengths and the PDF split into octet-string chunks.
let half = pdf.count / 2
let chunked: [UInt8] = [0x24, 0x80] + tlv(0x04, Array(pdf[..<half])) + tlv(0x04, Array(pdf[half...])) + [0, 0]
let ber: [UInt8] = [0x30, 0x80] + signedData + [0xA0, 0x80, 0x30, 0x80, 0x02, 0x01, 0x01] + digests + [0x30, 0x80] + dataType + [0xA0, 0x80] + chunked + [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
check(bankUnwrapSignedPDF(Data(ber)) == Data(pdf), "the PDF split into chunks inside a BER signature file")
check(bankPDFData(Data(pdf)) == Data(pdf), "a plain PDF is read as it is")
check(bankPDFData(Data(cms)) == Data(pdf), "a signed PDF is unwrapped")
check(bankPDFData(Data(cms.prefix(cms.count - 10))) == nil, "a truncated signature file is not guessed")
check(bankPDFData(Data(repeating: 0x30, count: 64)) == nil && bankPDFData(Data("not a statement".utf8)) == nil, "other data is not a PDF")
check(bankUnwrapSignedPDF(Data(tlv(0x30, signedData + tlv(0xA0, tlv(0x04, Array("no pdf here".utf8)))))) == nil, "a signature file without a PDF")

// MARK: PUMB period and totals
let header = "Клієнт ТЕСТ За рахунком № UA00 0000 0000 0000 0000 0000 0000 1 За період з 01.11.2026 р. по 30.11.2026 р. У валюті UAH Інформація про рух коштів"
let period = pumbStatementPeriod(header)!
check(period.start == bankDate("01.11.2026") && period.end == bankDate("01.12.2026"), "the statement period, including its last day")
check(pumbStatementPeriod("Інформація про рух коштів з 01.11.2026 по 30.11.2026") == nil, "a period is read only from the header")
func pumb(_ date: String, _ amount: String, _ type: String, _ note: String = "Тестовий рядок") -> [String] {
    [date, amount + " UAH", amount + " UAH", "0.00 UAH", "", note, type]
}
let earlier = pumbRow(pumb("2026-10-31 19:00:00", "50.00", "Списання"))!
let bought = pumbRow(pumb("2026-11-15 11:00:00", "100.00", "Покупка", "TEST SHOP"))!
let received = pumbRow(pumb("2026-11-20 21:00:00", "200.00", "Надходження"))!
let lastDay = pumbRow(pumb("2026-11-30 19:00:00", "10.00", "Списання"))!
check(pumbRow(pumb("2026-11-16 09:00:00", "30.00", "")) == nil, "a blank direction is still not guessed by the row parser")
let blank = pumbUntypedRow(pumb("2026-11-16 09:00:00", "30.00", "", "TEST SHOP"))!
check(blank.signed == 3000 && blank.warning != nil, "an untyped row keeps only the magnitude")
check(pumbUntypedRow(pumb("2026-11-16 09:00:00", "30.00", "Покупка")) == nil, "a typed row is not untyped")
let rows = [earlier, bought, blank, received, lastDay]
let good = pumbFinishBatch(rows: rows, untyped: [blank.id], rejected: 0, period: period, debit: 11000, credit: 23000)
check(good.rows.count == 5 && good.rejected == 0, "every row is kept, the earlier one too")
check(good.rows[2].signed == 3000 && good.rows[2].warning?.contains("зарахування") == true, "the untyped row is a credit by the bank's totals")
check(good.reconciliation.hasPrefix("Суми рядків збігаються"), "totals by operation date inside the period")
check(good.reconciliation.contains("до початку періоду: 1") && good.reconciliation.contains("без типу від банку: 1"), "the owner is told about the earlier and the untyped rows")
let debitSide = pumbFinishBatch(rows: rows, untyped: [blank.id], rejected: 0, period: period, debit: 14000, credit: 20000)
check(debitSide.rows[2].signed == -3000 && debitSide.reconciliation.hasPrefix("Суми"), "or a debit, when that is the gap it closes")
let unclear = pumbFinishBatch(rows: rows, untyped: [blank.id], rejected: 0, period: period, debit: 11000, credit: 26000)
check(unclear.rows.count == 4 && unclear.rejected == 1 && unclear.reconciliation.hasPrefix("Увага"), "an untyped row that closes no gap exactly is skipped")
let noTotals = pumbFinishBatch(rows: rows, untyped: [blank.id], rejected: 0, period: period, debit: nil, credit: nil)
check(noTotals.rows.count == 4 && noTotals.rejected == 1, "without bank totals an untyped row is skipped")
let typedOnly = pumbFinishBatch(rows: [earlier, bought, received, lastDay], untyped: [], rejected: 0, period: nil, debit: 11000, credit: 20000)
check(typedOnly.reconciliation.hasPrefix("Увага"), "without a period every row is compared, as before")
check(pumbSummaryPage(["таблиця", "Баланс рахунку на кінець періоду 10.00", "Вклади гарантуються"]) == "Баланс рахунку на кінець періоду 10.00", "totals on the second-to-last page")
check(pumbSummaryPage(["таблиця", "Вклади"]) == "Вклади", "the last page when no page has totals")

// MARK: OTP
let iban = "UA" + String(repeating: "0", count: 26) + "7"
func line(_ cells: [String]) -> [String] { cells + Array(repeating: "", count: max(0, 22 - cells.count)) }
var head = line(["Дата та час проведення операції", "Поповнення або Списання"]); head[20] = "Статус"
var payment = line(["46365.5", "Списання", iban, "", "", "", "-371.8", "UAH", "-371.8", "UAH", "0.0", "UAH"])
payment[19] = "Розстрочка (регулярний платіж)"; payment[20] = "Підтверджено"
let otp = try! otpBatch([line(["Тест"]), line(["Номер рахунку", iban]), line(["Усього оборотів по дебету", "-371,80 UAH"]), line(["Усього оборотів по кредиту", "0,00 UAH"]), head, payment])
check(otp.statementIBAN == iban, "the OTP account number identifies the account")
check(otp.rows.count == 1 && otp.rows[0].signed == -37180 && otp.reconciliation?.hasPrefix("Суми") == true, "the OTP installment row and totals")
check(bankKind(signed: -37180, note: otp.rows[0].note, mcc: nil, operationType: otp.rows[0].operationType, creditAccount: false) == "creditRepayment", "«Розстрочка (регулярний платіж)» is an installment payment")
check(bankKind(signed: -44492, note: "Оплата частинами", mcc: nil, operationType: "Погашення кредиту", creditAccount: false) == "creditRepayment", "Privat «Оплата частинами» stays an installment payment")
check(bankKind(signed: -1000, note: "Магазин розстрочки", mcc: nil, operationType: "Покупка", creditAccount: false) == "expense", "a purchase that only mentions installments stays a purchase")
print("PASS: statements as the banks issue them")
SWIFT
swiftc -swift-version 5 -warnings-as-errors "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiStatementMatch.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiRecurrence.swift Finora/FinamiBalanceCore.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
