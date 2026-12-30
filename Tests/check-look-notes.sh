#!/usr/bin/env bash
# The owner's notes of 2026-12-22 (2А, 6В, 7А, 9Б, 10В, 12А): the redrawn screens keep every function and every hidden sum of
# the screens they replaced. The figures are checked in check-look.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
python3 - <<'PY'
import re
from pathlib import Path
def text(name): return Path('Finora/' + name).read_text(encoding='utf-8')
def part(source, start, end='\n}\n'):
    assert start in source, start
    return source.split(start, 1)[1].split(end, 1)[0]
def ok(name): print('PASS: ' + name)

restart = text("FinamiRestartViews.swift")
notice = "Деякі підсумки також залишаться прихованими."
assert restart.count(notice) == 1
kept = part(restart, 'Section("Залишиться") {', 'Section("Відновлення")')
assert notice in part(kept, 'if mode == .ledger {', '\n                }')
hidden = text("FinamiHiddenAmounts.swift")
assert "ForEach(hidden.payments)" in hidden and 'item.reveal(in: &$0)' in hidden and '.disabled(hidden.all)' in hidden
ok('ledger-only totals warning and individual payment controls')
payments, upcoming, accounts, visibility = text('FinamiPayments.swift'), text('FinamiUpcomingPaymentsView.swift'), text('FinamiAccountViews.swift'), text('FinamiAccountVisibility.swift')
new, money = text('FinamiLookPayments.swift'), text('FinamiLookAccountPages.swift')
for source, start, look in [
    (payments, 'struct FinamiPaymentDetails: View {', 'FinamiLookPaymentDetails(payment: payment)'),
    (upcoming, 'struct FinamiAllUpcomingPayments: View {', 'FinamiLookAllPayments(filter: filter, maskAmounts: maskAmounts)'),
    (accounts, 'struct Accounts: View {', 'FinamiLookAccountsPage()'),
    (visibility, 'struct FinamiAccountVisibilityView: View {', 'FinamiLookAccountVisibility()'),
]:
    body = part(source, start)
    assert look in body and ' else ' not in body, start
ok('every door opens the redrawn screen, there is no second one')

details = part(new, 'struct FinamiLookPaymentDetails: View {')
for needed in ['qa.payment.pay', 'qa.payment.amount', 'qa.installment.archive.details', 'FinamiPaymentCheckout(payment: $0', 'SubscriptionEditor(.saved($0))', 'ObligationEditor(.saved($0))',
               '.photosPicker(', 'paymentPhotos?.removeValue(forKey: payment.id)', '.removeObligation(contract.id, FinamiEditConflictGuard(saved: contract))', 'FinamiBankFactsView(facts: facts, masked: hidePayment)', 'lookReminderEdit(', 'if paymentSaved { dismiss() }']:
    assert needed in details, needed
assert 'maskAmounts || s.paymentMasked(payment.id)' in details
assert 'Text(money(payment.amount))' in details and 'money(remaining)' in details
card = part(payments, 'struct FinamiPaymentCard:View {')
assert 'masked || s.paymentMasked(payment.id)' in card
assert 'hidePayment ? "••••" : s.visibleMoney(payment.amount' in card and 'hidePayment ? "••••" : s.visibleMoney(remaining' in card
for line in new.splitlines():
    if 'finamiShortMoney(' in line: assert '••••' in line or 'private func money(' in line, 'a sum without its mask: ' + line.strip()
ok('details of a payment: every action of the earlier page, every sum behind its eye')
history = part(new, 'private struct FinamiLookPaymentHistory: View {')
assert 'qa.payment.history.amount.' in history and 's.paidRecordAmount(record, masked: masked)' in history and 'Пов’язану операцію видалено' in history and 'OpEditor(.saved($0))' in history
reminders = part(new, 'private struct FinamiLookPaymentReminders: View {')
assert 'ReminderEditor(.saved(' in reminders and '.removeReminders([' in reminders and 'hideDetails: true' in reminders
ok('history opens its operation; several reminders can be added, changed and removed')

listing = part(new, 'struct FinamiLookAllPayments: View {')
for needed in ['finamiLookPaymentGroups(', 'qa.upcoming.row.', 'qa.upcoming.count', '.searchable(', 'embedded: true', 'row.isFirstUnpaid', 'FinamiLookInstallmentArchive()', 'maskAmounts || s.aggregatesMasked', 'maskAmounts || s.paymentMasked(']:
    assert needed in listing, needed
assert 'group.period == .later ? nil' in listing, 'a list without every date must not show a sum'
ok('all payments: groups, calendar, search, archive; later months show no partial sum')
calendar = text('FinamiLookCalendar.swift')
assert 'let hidden = blockMask || s.privateAmounts || s.paymentMasked(item.payment.id)' in calendar and 'kinds?.contains(' in calendar
ok('the calendar inside the list keeps its filter and its eye')

page = part(money, 'struct FinamiLookAccountsPage: View {')
for needed in ['qa.accounts.own.total', 'qa.accounts.credit.total', '"qa.accounts." + (own ? "own" : "credit") + ".eye"', 'qa.accounts.visibility', 'FinamiOrderEditor(target: .accounts)', 'FinamiScanView(initialMode: .balance)', 'CreditImportCorrection()', 'FinamiAccountSettings()', 'AccountEditor(.new($0))',
               'FinamiConceptAccountDetails(', 's.plannedText(', 's.privacyPolicy.masksBalanceTotals', 's.otherMinusText(', 'allTotalsNeedRate', 'creditTotalsNeedRate', 'accountsShowHidden', 'qa.studio.account.']:
    assert needed in page, needed
ok('accounts: both totals with their eyes, planned operations, hidden accounts, every tool of the earlier page')
eye = part(money, 'struct FinamiLookAccountVisibility: View {')
for needed in ['\\.hiddenInOverview', '\\.hiddenInAccounts', '"qa.visibility.home."', '"qa.visibility.accounts."', 'qa.visibility.all', 'FinamiOrderEditor(target: .accounts, closeButton: false)', 'Операції, баланс і загальні суми не змінюються']:
    assert needed in eye, needed
ok('visibility: both places, show all, order and the explanation')

home = text('FinamiLookHome.swift')
notice = part(home, 'private func noticeRow(', '\n    }\n')
assert 'FinamiLookDateLeaf(date: date, soon: row.soon, late: row.late)' in notice
block = part(home, 'private func installments(', '\n    }\n')
assert 'o.remainingTermText' in block and 'FinamiLookSteps(' not in block and 'hidden || s.paymentMasked(o.id) ? "••••"' in block and 'window = .installments' in block
# ОП3: «Що оплатити» leaves this payment out, so its sum has to be here.
assert 'finamiShortMoney(o.nextCharge)' in block and 'named.contains(id)' in home and 'split.elsewhere' in home
windows = text('FinamiLookWindows.swift')
terms = part(windows, 'var remainingTermText: String?', '\n    }')
assert 'monthly > 0' in terms and 'remaining > 0' in terms and 'estimatedTerms' in terms and 'Лишилося внесків' in terms
assert 'remainingTermText' in listing and 'remainingTermText' in details and 'o.remainingTermText' in windows
bank = text('BankImport.swift')
assert 'after.remainingTermText' in part(bank, 'private func installmentEffect(')
assert 'remainingTermText' not in part(bank, 'private func installmentTitle(', 'private func installmentEffect(')
assert 'payment.requiresUpdatedSchedule(' in text('FinamiOperations.swift') and 'payment.requiresUpdatedSchedule(' in payments
assert all('.lookCount' not in screen for screen in [block, listing, details, windows])
ok('Home, calendar, contract and statement use remaining terms instead of inferring paid months')
PY
