#!/usr/bin/env bash
# The rules of the new look: stored home blocks, figures, «Ще», reports and the colours of the ready skins.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; sed -n '/^struct AppearancePreferences:/,/^struct IzanamiTheme:/p' Finora/IzanamiFeatures.swift | sed '$d'; sed -n '/^func finamiLeadingEmoji/,/^\/\/\/ The SF Symbol/p' Finora/IzanamiFeatures.swift; } > "$tmp/Preferences.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ value: @autoclosure () -> Bool, _ label: String) { precondition(value(), label); print("PASS: " + label) }
var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "UTC")!
func day(_ y: Int, _ m: Int, _ d: Int) -> Date { calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }

// Home blocks
var home = FinamiLookHomeLayout(stored: nil, compact: nil)
check(home.shown == [.balance, .attention, .reminders, .subscriptions, .toPay, .installments, .withDebts, .cashflow, .categories], "the approved order of a fresh home, with the installments (owner's note 9) and the category ring (А)")
check(home.compact == [.withDebts] && home.hiddenCount == 4, "one compact block; only blocks of the new look are offered")
let grouped = FinamiLookBlockGroup.all.flatMap(\.blocks)
check(grouped.count == FinamiLookBlock.allCases.count && Set(grouped).count == grouped.count, "every block is offered in exactly one group")
home.hide(.reminders); check(!home.shown.contains(.reminders) && home.hiddenGroups.first?.blocks == [.reminders], "a hidden main block can be added again")
home.show(.reminders); check(home.shown == FinamiLookBlock.main, "a main block returns to its place")
home.show(.accounts); home.show(.accounts); check(home.shown.last == .accounts && home.shown.count == 10, "another block goes to the end, once")
home.move(from: IndexSet(integer: 9), to: 0); check(home.shown.first == .accounts && home.shown.count == 10, "moved to the top")
home.move(from: IndexSet(integer: 0), to: 3); check(Array(home.shown.prefix(3)) == [.balance, .attention, .accounts], "moved down like a list does")
let before = home; home.move(from: IndexSet(integer: 40), to: 0); home.move(from: IndexSet(integer: 0), to: 99); check(home == before, "a move outside the list changes nothing")
home.step(.balance, by: -1); check(home == before, "the first block cannot go higher")
home.step(.accounts, by: -1); check(home.shown[1] == .accounts, "one step for VoiceOver")
home.setCompact(.balance, true); home.setCompact(.withDebts, false); check(home.storedCompact == ["balance"], "sizes")
let again = FinamiLookHomeLayout(stored: home.storedBlocks, compact: home.storedCompact); check(again == home, "the home survives saving")
let old = FinamiLookHomeLayout(stored: ["recurring", "obligations", "review", "attention", "fromTheFuture", "balance", "balance"], compact: ["fromTheFuture"])
check(old.shown == [.toPay, .attention, .balance], "repeated old blocks open as the ones that replaced them, without repeats")
check(FinamiLookHomeLayout(stored: ["balance", "installments"], compact: nil).shown == [.balance, .installments], "«Розстрочки» of an earlier home comes back in its place")
let own = FinamiLookHomeLayout(stored: ["cashflow", "balance"], compact: [])
check(own.shown == [.cashflow, .balance] && own.hiddenGroups.first!.blocks.contains(.installments), "a home arranged by hand stays as it was; the new block waits under «Додати»")

// «Ліміти категорій» (Л3, owner, 2026-12-23)
check(FinamiLookBlock.stored("categoryLimits") == .limits && !FinamiLookBlock.main.contains(.limits) && FinamiLookBlock.stored("budget") == nil, "the limits can be added and never appear by themselves")
let limits = ["Кафе": Int64(200_000), "Продукти": 800_000, "Транспорт": 150_000, "Подарунки": 0, "Одяг": 100_000]
let spent = ["Кафе": Int64(210_000), "Продукти": 640_000, "Транспорт": 60_000, "Одяг": -5_000]
let rings = finamiLookLimits(limits, masked: false) { spent[$0] ?? 0 }
check(rings.map(\.category) == ["Кафе", "Продукти", "Транспорт", "Одяг"], "the limit closest to its end comes first, a zero limit is no limit")
check(rings.map(\.level) == [.over, .near, .calm, .calm] && rings[0].left == -10_000 && rings[1].left == 160_000, "over, almost there and calm; what is left")
check(rings[0].share == 1 && rings[0].percent == 105 && rings[1].percent == 80 && rings[3].share == 0 && rings[3].percent == 0 && rings[3].left == 105_000, "the ring never leaves its circle, refunds never draw a negative one")
check(finamiLookLimits(["А": 100], masked: false) { _ in 100 }.first?.level == .near, "a limit spent exactly is not exceeded")
check(finamiLookLimits(limits, masked: true) { spent[$0] ?? 0 }.map(\.category) == ["Кафе", "Одяг", "Продукти", "Транспорт"], "with hidden sums the order is only the alphabet")
check(finamiLookLimits([:], masked: false) { _ in 0 }.isEmpty && finamiLookLimits(["А": .max], masked: false) { _ in .min }.first?.left == .max, "no limits and huge sums")

// «Перевірка платежу» (ПП3, owner, 2026-12-23): the button says what is still missing.
check(finamiCaptureBlock(unanswered: true, direction: false, amount: false, account: false, ready: false) == "Спершу дай відповідь", "the question about a similar purchase comes first")
check(finamiCaptureBlock(unanswered: false, direction: false, amount: false, account: false, ready: false) == "Вибери напрям", "then the direction")
check(finamiCaptureBlock(unanswered: false, direction: true, amount: false, account: false, ready: false) == "Введи суму", "then the sum")
check(finamiCaptureBlock(unanswered: false, direction: true, amount: true, account: false, ready: false) == "Вибери рахунок", "then the account")
check(finamiCaptureBlock(unanswered: false, direction: true, amount: true, account: true, ready: false) == "Перевір рахунок і курс", "an operation that cannot be made")
check(finamiCaptureBlock(unanswered: false, direction: true, amount: true, account: true, ready: true) == nil, "nothing is missing")

// «Зберегти» at the bottom (З3, owner, 2026-12-23): beside it stands what is saved or what is still missing.
check(finamiFirstMissing([(true, "a"), (false, "b"), (false, "c")]) == "b", "the first thing that is missing")
check(finamiFirstMissing([(true, "a")]) == nil, "everything is there")
check(finamiFirstMissing([]) == nil, "nothing is asked")
check(finamiSaveLine(ready: true, missing: "b") == nil, "a window that can save asks for nothing")
check(finamiSaveLine(ready: false, missing: "b") == "b", "a window that cannot save says why")
check(finamiSaveLine(ready: false, missing: nil) == "Перевір поля", "a closed button is never without a reason")

// Regular payments on one page (РП2, owner, 2026-12-23)
check(FinamiRegularFilter.allCases.map(\.title) == ["Усі", "Підписки", "Розстрочки", "Інші"], "one page with four filters")
func filters(_ subscription: Bool, _ installment: Bool) -> [FinamiRegularFilter] { FinamiRegularFilter.allCases.filter { $0.keeps(subscription: subscription, installment: installment) } }
check(filters(true, false) == [.all, .subscriptions], "a subscription is under its own filter")
check(filters(false, true) == [.all, .installments], "an installment is under its own filter")
check(filters(false, false) == [.all, .other], "the rest is under «Інші»")
let nearest = day(2027, 1, 1), following = day(2027, 2, 1)
check(finamiOpensByItself(.overdue, first: nearest) && finamiOpensByItself(.month(nearest), first: nearest) && !finamiOpensByItself(.month(following), first: nearest) && !finamiOpensByItself(.later, first: nearest), "late payments and the nearest month are open, the rest is one row each")
let merged = FinamiLookMenuLayout(pins: ["commitments", "inbox", "recurring"], hidden: ["commitments"], toggled: nil)
check(merged.pins == [.recurring, .inbox] && merged.hidden.isEmpty, "a pinned «Зобов’язання» opens the page that took its place, a hidden one does not hide it")

// The window of an account (Р1, owner, 2026-12-23)
check(FinamiAccountFields(type: "cash", filled: false) == FinamiAccountFields(card: false, limit: false), "cash asks for no bank and no digits")
check(FinamiAccountFields(type: "cash", filled: true).card, "what is already written is never out of sight")
check(FinamiAccountFields(type: "credit", filled: false) == FinamiAccountFields(card: true, limit: true) && !FinamiAccountFields(type: "debit", filled: false).limit, "only a credit card has a limit")
check(finamiAccountVisibility(hidden: []) == "видно всюди" && finamiAccountVisibility(hidden: ["суми", "рахунки"]) == "сховано: суми, рахунки", "the folded row says what is hidden")

// «Цілі» (Ц1б, owner, 2026-12-23)
check(FinamiLookBlock.stored("goals") == .goals && !FinamiLookBlock.main.contains(.goals), "«Цілі» can be added, and an earlier home that had them gets them back")
check(finamiGoalPlan(remaining: 0, monthly: nil, day: "1 липня") == .done, "a finished goal asks for nothing")
check(finamiGoalPlan(remaining: 100, monthly: nil, day: "1 липня") == .late("1 липня"), "a date that has passed has no monthly sum")
check(finamiGoalPlan(remaining: 100, monthly: 50, day: "1 липня") == .monthly("1 липня", 50), "the hint: until when and how much a month")

// «Усі платежі» (owner's note 2, 2А)
struct Due: Equatable { let id: String; let on: Date }
let now = day(2026, 12, 22)
let due = [Due(id: "router", on: day(2026, 12, 8)), Due(id: "food", on: day(2026, 12, 24)), Due(id: "router", on: day(2027, 1, 8)), Due(id: "food", on: day(2026, 12, 22))]
let every = [Due(id: "router", on: day(2026, 12, 8)), Due(id: "food", on: day(2026, 12, 22)), Due(id: "domain", on: day(2027, 8, 1))]
let groups = finamiLookPaymentGroups(due, every: every, today: now, date: \.on, payment: \.id, calendar: calendar)
let december = calendar.dateInterval(of: .month, for: now)!.start, january = calendar.dateInterval(of: .month, for: day(2027, 1, 8))!.start
check(groups.map(\.period) == [.overdue, .month(december), .month(january), .later], "missed dates, then months, then the rest")
check(groups[0].rows == [due[0]] && groups[1].rows == [due[3], due[1]] && groups[2].rows == [due[2]], "a payment due today is not missed; every group is in the order of dates")
check(groups[3].rows == [every[2]], "a payment of a far month is listed once, and one that is listed above is not repeated")
check(finamiLookPaymentGroups([Due](), every: [], today: now, date: \.on, payment: \.id, calendar: calendar).isEmpty, "no payments, no groups")
check(finamiLookOverdueText(day(2026, 12, 21), now: now, calendar: calendar) == "вчора" && finamiLookOverdueText(day(2026, 12, 8), now: now, calendar: calendar) == "14 днів тому" && finamiLookOverdueText(day(2026, 12, 1), now: now, calendar: calendar) == "21 день тому" && finamiLookOverdueText(day(2026, 12, 20), now: now, calendar: calendar) == "2 дні тому", "how long ago it was missed")
check(finamiLookOverdueText(now, now: now, calendar: calendar) == "сьогодні", "today is not late")
check(finamiLookDueSummary(4, overdue: 1) == "4 платежі, один прострочений" && finamiLookDueSummary(5, overdue: 2) == "5 платежів, 2 прострочені" && finamiLookDueSummary(1, overdue: 0) == "1 платіж" && finamiLookDueSummary(0, overdue: 0) == "платежів немає" && finamiLookDueSummary(1, overdue: 1) == "1 платіж, прострочений", "the line under the sum")
check(old.storedBlocks == ["monthlyPayments", "attention", "balance", "fromTheFuture"], "a block of a newer version is kept")
var retired = FinamiLookHomeLayout(stored: ["goals", "creditDebt", "debt", "ownFunds", "budget", "uncategorized"], compact: ["ownFunds", "goals"])
check(retired.shown == [.goals, .balance, .withDebts, .attention] && retired.compact == [.goals], "the blocks of the old homes are not drawn; the new ones with the same figures open instead")
retired.hide(.balance); let reopened = FinamiLookHomeLayout(stored: retired.storedBlocks, compact: retired.storedCompact)
check(reopened.shown == [.goals, .withDebts, .attention] && reopened.storedBlocks.last == "budget", "a block hidden later stays hidden, and a name without a replacement is kept")
check(FinamiLookHomeLayout(stored: [], compact: nil).shown.isEmpty, "a home where everything is hidden stays empty")
var newer = FinamiLookHomeLayout(stored: ["balance", "fromTheFuture"], compact: ["fromTheFuture", "balance", "fromTheFuture"])
newer.setCompact(.withDebts, true)
check(newer.storedCompact == ["balance", "withDebts", "fromTheFuture"], "the size of a block of a newer version survives saving again")
check(FinamiLookHomeLayout(stored: nil, compact: ["fromTheFuture"]).storedCompact == ["fromTheFuture"], "also on a home that keeps the usual order")
// The ring of categories (А, 2026-12-23).
let ringRows: [(key: String, value: Int64)] = [("🛒 Продукти", 520_000), ("Дім", 360_000), ("Їжа", 290_000), ("Транспорт", 170_000), ("Кіно", 70_000), ("Одяг", 50_000)]
let ring = finamiLookCategoryShares(ringRows, limit: 4)!
check(ring.map(\.name) == ["🛒 Продукти", "Дім", "Їжа", "Транспорт", "Інші · 2"] && ring.last!.amount == 120_000 && ring.last!.isRest, "four largest categories and the rest together")
check(ring.map(\.percent) == ["36%", "25%", "20%", "12%", "8%"], "the same rounded shares as in Reports")
check(ring.first!.start == 0 && ring.last!.end == 1 && zip(ring, ring.dropFirst()).allSatisfy { $0.end == $1.start }, "the arcs close the ring without gaps or overlaps")
check(finamiLookCategoryShares(Array(ringRows.prefix(5)), limit: 4)!.map(\.name).last == "Кіно", "a single remaining category keeps its own name")
check(finamiLookCategoryShares([("А", 1_000_000), ("Б", 100)], limit: 4)!.map(\.percent) == ["100%", "<1%"], "a tiny share is not shown as zero")
check(finamiLookCategoryShares([], limit: 4)! .isEmpty && finamiLookCategoryShares([("А", -5), ("Б", 0)], limit: 4)!.isEmpty, "nothing spent, nothing to draw")
check(finamiLookCategoryShares([("А", .max), ("Б", .max)], limit: 4) == nil, "sums that cannot be added draw nothing")
check(finamiCategoryParts("🛒 Продукти").emoji == "🛒" && finamiCategoryParts("🛒 Продукти").name == "Продукти" && finamiCategoryParts(" Дім ").emoji == nil && finamiCategoryParts(" Дім ").name == "Дім", "the icon in a name is told apart from the name")
check(finamiCategoryParts("🏠").emoji == nil && finamiCategoryParts("🏠").name == "🏠", "a name of one icon stays a name")
home.reset(); check(home == FinamiLookHomeLayout(stored: nil, compact: nil), "reset")

// Attention
let attention = FinamiLookAttention(attention: ["a", "b", "c"], review: ["b", "b"], pending: 2, overdue: 1)
check(attention.incoming == 2 && attention.uncategorized == 2 && attention.review == 1 && attention.overdue == 1 && attention.operations == 5, "every operation is counted once")
check(attention.caption == "5 операцій" && !attention.isEmpty, "caption")
check(FinamiLookAttention(attention: [], review: [], pending: 0, overdue: 2).caption == "2 платежі", "only missed payments")
check(FinamiLookAttention(attention: [], review: [], pending: -4, overdue: -1).isEmpty, "nothing to do")
// 2026-12-21 (found by ChatGPT): the small block reaches every counted item
// ЧС1 (owner, 2026-12-23): one queue holds every kind, so the small block needs one row and nothing counted is out of reach.
check(attention.rows == [.overdue, .incoming, .review, .uncategorized] && attention.total == 6, "the queue: missed payments first, then what waits for an answer")
check(attention.rows.reduce(0) { $0 + attention.count($1) } == attention.total, "the number on the menu is the sum of the rows")
// ОП3 (owner, 2026-12-23): one payment is in one block of Home.
func due(_ id: String, _ day: Int) -> FinamiLookPaymentKey { .init(id: id, date: Date(timeIntervalSince1970: 1_796_000_000 + Double(day) * 86_400)) }
let music = due("music", 1), phone = due("phone", 4), web = due("web", 6), flat = due("flat", 7), musicLater = due("music", 31)
func places(_ shown: [FinamiLookBlock], compact: Set<FinamiLookBlock> = [], _ planned: [FinamiLookPaymentKey] = [music, phone, web]) -> FinamiLookPaymentPlaces {
    .init(shown: shown, compact: compact, subscriptions: [music], installments: [phone], planned: planned)
}
let three = places([.reminders, .subscriptions, .toPay, .installments])
check(three.toPay == [web] && three.elsewhere == 2 && three.more == 0 && three.ids == ["music", "phone", "web"], "a subscription and an installment stay in their own blocks")
check(places([.toPay]).toPay == [music, phone, web] && places([.toPay]).elsewhere == 0, "without those blocks «Що оплатити» shows all")
check(places([.toPay, .subscriptions, .installments], compact: [.subscriptions]).toPay == [music, web], "a small block of subscriptions names no payment; a small one of installments names its first")
check(places([.toPay, .subscriptions], [music, phone, web, flat, musicLater]).toPay == [phone, web, flat] && places([.toPay, .subscriptions], [music, phone, web, flat, musicLater]).more == 1, "another month of the same subscription is another payment")
check(places([.subscriptions, .toPay], compact: [.toPay]).ids == ["music"] && places([.reminders]).ids.isEmpty, "a reminder stays when no block names its payment")
let pairs = FinamiLookAttention(attention: [], review: [], pending: 0, overdue: 0, duplicates: 2)
check(pairs.rows == [.duplicates] && pairs.total == 2 && !pairs.isEmpty && pairs.operations == 0 && pairs.caption == "2 справи", "possible duplicates are a task, not two more operations")
check(FinamiLookAttention(attention: [], review: [], pending: 0, overdue: 2).rows == [.overdue], "only missed payments")
check(FinamiLookAttention(attention: ["a"], review: [], pending: 0, overdue: 0).rows == [.uncategorized], "only a category is missing")
check(FinamiLookAttention(attention: [], review: [], pending: 0, overdue: 0).rows.isEmpty, "nothing to open")
// 2026-12-21 (found by ChatGPT): the preview of «Дизайн» uses the theme the app will use
check(finamiAppliedDark(mode: "light", styleDark: true) == false, "a night style in the light theme is light, in the preview too")
check(finamiAppliedDark(mode: "dark", styleDark: nil) == true, "the dark theme wins over a light style")
check(finamiAppliedDark(mode: "preset", styleDark: true) == true && finamiAppliedDark(mode: "preset", styleDark: nil) == nil, "«як у стилі» takes the style's own theme")
check(finamiAppliedDark(mode: "system", styleDark: true) == nil && finamiAppliedDark(mode: nil, styleDark: true) == nil, "the system theme follows the phone")
check([1, 2, 5, 11, 12, 21, 22, 111, 0].map { finamiUkrainianCount($0, "a", "b", "c") } == ["a", "b", "c", "c", "c", "a", "b", "c", "c"], "Ukrainian plural forms")

// Month scale
check(finamiScaleFraction(day: 1, days: 31) == 0 && finamiScaleFraction(day: 31, days: 31) == 1 && finamiScaleFraction(day: 16, days: 31) == 0.5, "the ends and the middle of the scale")
check(finamiScaleFraction(day: 40, days: 30) == 1 && finamiScaleFraction(day: -3, days: 30) == 0 && finamiScaleFraction(day: 1, days: 0) == 0, "days outside the month")
check(finamiScaleMarks(days: [20, 3, 21, 28]) == [.init(day: 3, items: [1]), .init(day: 20, items: [0, 2]), .init(day: 28, items: [3])], "near days share a mark")
check(finamiScaleMarks(days: []).isEmpty, "no subscriptions, no marks")

// Sums
let debts = finamiWithDebts(own: 1_245_000, owed: [200_000], owe: [50_000])!
check(debts.total == 1_395_000 && debts.owed == 200_000 && debts.owe == 50_000, "together with debts")
check(finamiWithDebts(own: .max, owed: [1], owe: []) == nil && finamiWithDebts(own: 0, owed: [.max, 1], owe: []) == nil, "an overflow is not shown as a number")
// 2026-12-22 (owner's request, mock-up «Д3»): the balance card shows own funds, the credit limit or both
let card = FinamiLookBalanceFigures(own: 1_245_000, limit: 2_000_000, free: 1_770_000, used: 230_000)
check(card.value(.own) == 1_245_000 && card.value(.credit) == 2_000_000 && card.value(.together) == 3_015_000, "own funds, the whole limit, own funds with the free credit")
check(FinamiLookBalance.allCases.map(\.title) == ["Власні кошти", "Кредитний ліміт", "Власні + кредит"], "the name says which balance it is")
check(FinamiLookBalance.own.next == .credit && FinamiLookBalance.credit.next == .together && FinamiLookBalance.together.next == .own, "the round button goes through all three")
check(FinamiLookBalance.stored(nil, hasCredit: true) == .own && FinamiLookBalance.stored("fromTheFuture", hasCredit: true) == .own && FinamiLookBalance.stored("together", hasCredit: true) == .together, "stored choice; an unknown one opens own funds")
check(FinamiLookBalance.stored("credit", hasCredit: false) == .own, "without a credit card only own funds are left")
check(FinamiLookBalance.own.includes(.own) && !FinamiLookBalance.own.includes(.free) && FinamiLookBalance.credit.includes(.used) && !FinamiLookBalance.credit.includes(.own) && FinamiLookBalance.together.includes(.free) && !FinamiLookBalance.together.includes(.used), "the coloured parts are the parts of the chosen sum")
check(card.hasCredit && !FinamiLookBalanceFigures(own: 5, limit: 0, free: 0, used: 0).hasCredit, "a credit card is needed for the choice and the bar")
let noRate = FinamiLookBalanceFigures(own: nil, limit: 100, free: 60, used: 40)
check(noRate.value(.own) == nil && noRate.value(.together) == nil && noRate.value(.credit) == 100 && noRate.shares.isEmpty, "no rate: an unknown part is never counted as zero")
check(FinamiLookBalanceFigures(own: 5, limit: nil, free: nil, used: nil).hasCredit, "a credit card without a rate is still a credit card")
check(FinamiLookBalanceFigures(own: .max, limit: 1, free: 1, used: 0).value(.together) == nil, "an overflow is not shown as a number")
check(card.shares.map(\.part) == [.own, .free, .used] && abs(card.shares.reduce(0) { $0 + $1.share } - 1) < 0.000_001, "the bar is full and keeps its order")
let thin = FinamiLookBalanceFigures(own: 1, limit: 100_000_000, free: 100_000_000, used: 0)
check(thin.shares.map(\.part) == [.own, .free] && thin.shares[0].share > 0.01 && abs(thin.shares.reduce(0) { $0 + $1.share } - 1) < 0.000_001, "a tiny part stays visible, an empty one is left out")
check(FinamiLookBalanceFigures(own: 0, limit: 0, free: 0, used: 0).shares.isEmpty, "no money, no bar")
check(FinamiLookBalanceFigures(own: .max, limit: .max, free: .max, used: .max).shares.count == 3, "huge sums do not overflow the bar")
check(FinamiLookBalanceEye.tap(policy: true, card: false, shown: true) == .reasons && FinamiLookBalanceEye.tap(policy: true, card: true, shown: true) == .reasons, "hidden for another reason: the eye explains it")
check(FinamiLookBalanceEye.tap(policy: false, card: true, shown: true) == .show && FinamiLookBalanceEye.tap(policy: false, card: false, shown: false) == .hide && FinamiLookBalanceEye.tap(policy: false, card: false, shown: true) == .reasons, "the eye of the card hides and shows only this card")
var choice = AppearancePreferences(); choice.lookBalance = "together"
check(try! JSONDecoder().decode(AppearancePreferences.self, from: JSONEncoder().encode(choice)).lookBalance == "together", "the chosen balance survives saving")
check(finamiShare(5, of: 0) == 0 && finamiShare(-5, of: 10) == 0 && finamiShare(20, of: 10) == 1 && finamiShare(5, of: 10) == 0.5, "bars stay between 0 and 1")
check(finamiPercent(220_000, of: 200_000) == 110 && finamiPercent(1, of: 0) == nil, "an overrun keeps its percentage")

check(finamiChangeMark(from: 10_000, to: 10_500)?.text == "↑5%" && finamiChangeMark(from: 10_000, to: 9_200)?.text == "↓8%", "more or less than before")
check(finamiChangeMark(from: 10_000, to: 10_500)?.more == true && finamiChangeMark(from: 10_000, to: 9_200)?.spoken == "на 8% менше, ніж у минулому періоді", "the arrow has words for VoiceOver")
check(finamiChangeMark(from: 0, to: 5) == nil && finamiChangeMark(from: -5, to: 5) == nil && finamiChangeMark(from: 10_000, to: 10_010) == nil, "no arrow without a sum before or without a visible change")

// Windows
// The last installment date now comes from the calendar's own dates (FinamiPayment.lastDate, check-build127).
// Report periods (ChatGPT, c946b99 №8–9)
check(finamiIsCurrentPeriod(start: calendar.dateInterval(of: .month, for: day(2026, 12, 20))!.start, unit: .month, now: day(2026, 12, 20), calendar: calendar), "this month is the current period")
for unit in [Calendar.Component.weekOfYear, .month, .year] {
    let now = calendar.dateInterval(of: unit, for: day(2026, 12, 20))!
    check(!finamiIsCurrentPeriod(start: now.end, unit: unit, now: day(2026, 12, 20), calendar: calendar), "one step ahead is not the current period: \(unit)")
    check(!finamiIsCurrentPeriod(start: calendar.dateInterval(of: unit, for: now.start.addingTimeInterval(-1))!.start, unit: unit, now: day(2026, 12, 20), calendar: calendar), "one step back is not the current period: \(unit)")
}
let march21 = day(2026, 3, 21)
let feb = finamiCustomRange(from: day(2026, 2, 1), to: day(2026, 2, 7), today: march21, calendar: calendar)
check(feb.from == day(2026, 2, 1) && feb.to == day(2026, 2, 7), "a valid custom period is kept")
check(finamiCustomEnd(afterFrom: day(2026, 2, 12), to: feb.to, calendar: calendar) == day(2026, 2, 12), "a later start moves the end with it")
check(finamiCustomEnd(afterFrom: day(2026, 2, 3), to: feb.to, calendar: calendar) == nil, "an earlier start keeps the end")
check(finamiCustomRange(from: day(2026, 2, 12), to: day(2026, 2, 12), today: march21, calendar: calendar).from == day(2026, 2, 12), "the moved pair stays in February, not this month")
let sameDay = calendar.date(from: DateComponents(year: 2026, month: 2, day: 12, hour: 9))!
check(finamiCustomRange(from: day(2026, 2, 12), to: sameDay, today: march21, calendar: calendar).to == sameDay, "the same day at an earlier hour is still a valid pair")
let fallback = finamiCustomRange(from: day(2026, 2, 12), to: day(2026, 2, 7), today: march21, calendar: calendar)
check(fallback.from == calendar.dateInterval(of: .month, for: march21)!.start && fallback.to == march21, "a pair the wrong way round falls back to this month so far")
check(finamiGoalMonthly(remaining: 100_001, until: day(2027, 2, 10), now: day(2026, 12, 20), calendar: calendar) == 50_001, "a goal is rounded up")
check(finamiGoalMonthly(remaining: 100, until: day(2026, 12, 28), now: day(2026, 12, 20), calendar: calendar) == 100, "a goal of this month needs all of it")
check(finamiGoalMonthly(remaining: 100, until: day(2026, 12, 1), now: day(2026, 12, 20), calendar: calendar) == nil && finamiGoalMonthly(remaining: 0, until: day(2027, 1, 1), now: day(2026, 12, 20), calendar: calendar) == nil, "a past or finished goal has no monthly sum")
check(finamiMonthlyPrice(120_000, perYear: 1) == 10_000 && finamiMonthlyPrice(1_000, perYear: 52) == 4_333 && finamiMonthlyPrice(.max, perYear: 52) == nil, "monthly price")

// «Ще»
let inMenu = FinamiLookPlaceGroup.menu.flatMap(\.places) + FinamiLookPlaceGroup.settings.flatMap(\.places) + FinamiLookPlace.checkPages + FinamiLookPlace.innerPages
check(FinamiLookPlace.checkPages == [.reconcile, .review, .quality, .health, .diagnostics] && FinamiLookPlaceGroup.menu.flatMap(\.places).filter { $0 == .checks }.count == 1, "«Перевірка даних» is one list of five checks")
check(FinamiLookPlace.quality.menuPlace == .checks && FinamiLookPlace.reconcile.menuPlace == .checks && finamiLookSearch("звірка") == [.reconcile] && FinamiLookPlace.goals.menuPlace == .goals && finamiLookSearch("якість") == [.quality] && finamiLookSearch("перевірка даних") == [.checks], "a tab is still found and pinned by its own name")
check(FinamiLookPlace(rawValue: "exchange") == nil && FinamiLookMenuLayout(pins: ["exchange", "debts"], hidden: ["exchange"], toggled: nil).pins == [.debts], "the removed USDT journal: a stored pin is skipped, the others stay")
check(Set(inMenu) == Set(FinamiLookPlace.allCases) && inMenu.count == FinamiLookPlace.allCases.count, "every destination has exactly one place")
var menu = FinamiLookMenuLayout(pins: nil, hidden: nil, toggled: nil)
check(menu.pins == [.inbox, .calendar, .statements, .debts], "usual pins")
menu.togglePin(.debts); menu.togglePin(.goals); menu.movePin(.goals, by: -1); check(menu.pins == [.inbox, .calendar, .goals, .statements], "pins")
for place in FinamiLookPlace.allCases { if !menu.pins.contains(place) { menu.togglePin(place) } }
check(menu.pins.count == FinamiLookMenuLayout.mostPins && !menu.canPin, "no more than eight pins")
let payments = FinamiLookPlaceGroup.menu[0], data = FinamiLookPlaceGroup.menu[3]
check(menu.isOpen(payments) && !menu.isOpen(data), "usual groups"); menu.toggle(data); menu.toggle(payments); check(!menu.isOpen(payments) && menu.isOpen(data), "opened and closed")
menu.toggleHidden(.reminders); check(!menu.visible(payments).contains(.reminders) && finamiLookSearch("нагад") == [.reminders], "a hidden place is still found")
check(FinamiLookMenuLayout(pins: menu.storedPins, hidden: menu.storedHidden, toggled: menu.storedToggled) == menu, "«Ще» survives saving")
check(FinamiLookMenuLayout(pins: ["later", "goals", "goals"], hidden: ["later"], toggled: nil).pins == [.goals], "unknown and repeated names are left out")
check(finamiLookSearch("  ").isEmpty && finamiLookSearch("зобов'язання") == [.recurring] && finamiLookSearch("тема") == [.design], "search")

// М2 (owner, 2026-12-26): one thing has one row
check(FinamiLookPlaceGroup.menu.map(\.title) == ["Платежі", "Гроші", "План", "Дані"] && FinamiLookPlaceGroup.menu.flatMap(\.places).count == 15, "four groups, fifteen rows")
check(FinamiLookPlace.recurring.menuPlace == .calendar && FinamiLookPlace.statements.menuPlace == .importHub && FinamiLookPlace.applePay.menuPlace == .importHub && FinamiLookPlace.accountSettings.menuPlace == .accounts && FinamiLookPlace.currencySettings.menuPlace == .currency, "every joined page knows its row")
check(FinamiLookPlace.innerPages.allSatisfy { place in finamiLookSearch(place.title).contains(place) }, "a joined page is still found by its name")
check(FinamiLookPlace.accounts.inside == nil && FinamiLookPlace.allCases.filter { $0.inside != nil } == [.calendar, .currency, .budgets, .importHub], "no note under «Рахунки»")
check(finamiLookSearch("кредитні картки") == [.accounts] && finamiLookSearch("ліміти категорій") == [.budgets], "removed doubles are found by their old names")
let joined = FinamiLookMenuLayout(pins: ["credits", "envelopes", "commitments", "statements", "accounts"], hidden: ["credits", "envelopes", "statements", "goals"], toggled: ["Інше"])
check(joined.pins == [.accounts, .budgets, .recurring, .statements], "stored pins open the page that took the place, without repeats")
check(joined.hidden == [.goals], "a hidden double does not hide the row it moved into")

// Reports
check(finamiSpendingSentence(current: 88, previous: 100, period: "1–17 листопада") == "Витрати на 12% менші, ніж за 1–17 листопада.", "less")
check(finamiSpendingSentence(current: 150, previous: 100, period: "листопад") == "Витрати на 50% більші, ніж за листопад.", "more")
check(finamiSpendingSentence(current: 100, previous: 100, period: "листопад") == "Витрати майже такі самі, як за листопад.", "the same")
check(finamiSpendingSentence(current: 100, previous: 0, period: "листопад") == nil, "nothing to compare with")
let shifts = finamiCategoryShifts(current: ["Кафе": 300, "Таксі": 100, "Дім": 50], previous: ["Кафе": 100, "Таксі": 100, "Одяг": 500])
check(shifts.map(\.category) == ["Одяг", "Кафе", "Дім"] && shifts[0].percent == -100 && shifts[1].percent == 200 && shifts[2].percent == nil, "what changed most")

let instrumental = (1...12).map { finamiLookMonthInstrumental(day(2026, $0, 15), calendar: calendar) }
check(instrumental.first == "січнем" && instrumental[10] == "листопадом" && instrumental.last == "груднем" && Set(instrumental).count == 12, "«з листопадом»: every month in its own form")

// Limits
let parse: (String) -> Int64? = { Int64($0).map { $0 * 100 } }
check(finamiLimitInput("", masked: true, parse: parse) == .keep && finamiLimitInput("  ", masked: true, parse: parse) == .keep, "hidden amounts: an empty field keeps the limit")
check(finamiLimitInput("", masked: false, parse: parse) == .set(0), "visible amounts: an empty field removes the limit, as before")
check(finamiLimitInput("0", masked: true, parse: parse) == .set(0) && finamiLimitInput(" 250 ", masked: true, parse: parse) == .set(25_000), "a typed sum is saved either way")
check(finamiLimitInput("abc", masked: false, parse: parse) == .invalid && finamiLimitInput("-5", masked: true, parse: parse) == .invalid, "not a sum")

// Bars around zero
let refund = finamiSignedBars([100, -30])!
check(abs(refund.above - 100.0 / 130) < 1e-9 && abs(refund.heights[1] + 30.0 / 130) < 1e-9 && refund.hasNegative, "a refund day goes below the line")
let onlyRefunds = finamiSignedBars([0, -30])!
check(onlyRefunds.above == 0 && onlyRefunds.heights == [0, -1], "only refunds: everything below the line")
check(finamiSignedBars([0, 0]) == nil && finamiSignedBars([]) == nil, "nothing to draw")
check(finamiSignedBars([10, 40])!.heights == [0.25, 1] && !finamiSignedBars([10, 40])!.hasNegative, "spending only")
let extreme = finamiSignedBars([Int64.max, Int64.min])!
check(extreme.above > 0.49 && extreme.above < 0.51, "the widest range does not overflow")

// Choosing a skin keeps the person's settings
var chosen = AppearancePreferences()
chosen.selectStudioLayout("Finami Accent")
chosen.font = "rounded"; chosen.designAccent = "rose"; chosen.designLayout = "grid"; chosen.modernAccountGrid = true
chosen.simpleHome = true; chosen.mode = "dark"; chosen.hideAmounts = true; chosen.noCharts = true
chosen.setDesignStyle("minimal", for: "editor")
check(chosen.chooseLook("Finami Night") && chosen.design == "Finami Night", "the skin changes")
check(chosen.font == "rounded" && chosen.designAccent == "rose" && chosen.designLayout == "grid" && chosen.modernAccountGrid == true, "font, accent and layout stay")
check(chosen.simpleHome == true && chosen.mode == "dark" && chosen.hideAmounts == true && chosen.noCharts == true, "simple home, theme, hidden amounts and charts stay")
check(chosen.designStyle(for: "editor") == "minimal", "a chosen screen layout stays")
check(!chosen.chooseLook("Finami Night") && !chosen.chooseLook("Ivory Ledger"), "the same skin or an older style is not a skin choice")
for name in ["Finami Premium", "Finami Hybrid"] { check(chosen.chooseLook(name) && chosen.design == name && FinamiDesignPolicy.currentDesign(name) == name, "owner's note 3: \(name) can be chosen and stays") }
check(chosen.font == "rounded" && chosen.mode == "dark" && chosen.hideAmounts == true, "settings stay after Premium and Hybrid too")

// ChatGPT's four skins (mock-up v9) live on keys of their own; the eight earlier styles stay as they were
check(FinamiLookPlace.currency.title == "Валюта" && finamiLookSearch("валюта") == [.currency] && finamiLookSearch("конвертер") == [.currency], "«Валюта» holds the converter and the rates, and is found by both words")
check(finamiConverterRate(app: "41.5", own: "39") == "41.5" && finamiConverterRate(app: nil, own: "39") == "39" && finamiConverterRate(app: " ", own: "39") == "39", "the converter starts with the rate of the app, else with the last typed one")
check(finamiConverterRate(app: "0", own: "39") == "39" && finamiConverterRate(app: "abc", own: "") == "", "a rate that cannot be used is not offered")
check(FinamiDesignPolicy.gptLooks.count == 4 && FinamiDesignPolicy.gptLooks.allSatisfy { FinamiDesignPolicy.readyLooks.contains($0) && FinamiDesignPolicy.looks.contains($0) }, "ChatGPT's four skins can be chosen")
let removedStyles = ["Ivory Ledger", "Nordic Slate", "Metro Glass", "Ink Balance", "Studio Orbit", "Studio Pulse", "Studio Atlas", "Studio Prism"]
check(Set(FinamiDesignPolicy.gptLooks).isDisjoint(with: removedStyles) && Set(FinamiDesignPolicy.gptLooks).isDisjoint(with: FinamiDesignPolicy.claudeLooks), "ChatGPT's keys are new, not the earlier eight or Claude's")
check(removedStyles.allSatisfy { FinamiDesignPolicy.currentDesign($0) == "Finami Accent" && FinamiStudioTokens.resolve($0, dark: true) == nil && FinamiStudioTokens.shown($0, dark: true) == FinamiStudioTokens.resolve("Finami Accent", dark: true) }, "the eight earlier styles are removed and open Accent with its colours")
check(FinamiDesignPolicy.looks == FinamiDesignPolicy.claudeLooks + FinamiDesignPolicy.gptLooks, "Claude's four first, then ChatGPT's")
check(FinamiStudioTokens.resolve("Finami GPT Night", dark: true)!.background == 0x0B0C10 && FinamiStudioTokens.resolve("Finami GPT Night", dark: true)!.accent == 0x2EE6C5, "ChatGPT's night keeps the colours of its mock-up")
check(FinamiStudioTokens.resolve("Finami GPT Accent", dark: false)!.accent == 0x155CAA && FinamiStudioTokens.resolve("Finami GPT Premium", dark: true)!.background == 0x08142B && FinamiStudioTokens.resolve("Finami GPT Hybrid", dark: false)!.accent == 0x534797, "colours taken from the mock-up")
var gptChoice = AppearancePreferences()
gptChoice.selectStudioLayout("Finami Night")
gptChoice.font = "rounded"; gptChoice.mode = "light"; gptChoice.hideAmounts = true; gptChoice.simpleHome = true
check(gptChoice.chooseLook("Finami GPT Hybrid") && gptChoice.design == "Finami GPT Hybrid" && gptChoice.font == "rounded" && gptChoice.mode == "light" && gptChoice.hideAmounts == true && gptChoice.simpleHome == true, "a ChatGPT skin is chosen like Claude's, settings stay")
let gptStored = try! JSONDecoder().decode(AppearancePreferences.self, from: JSONEncoder().encode(gptChoice))
check(gptStored.design == "Finami GPT Hybrid" && FinamiDesignPolicy.currentDesign(gptStored.design) == "Finami GPT Hybrid", "a ChatGPT skin survives saving")

// Skins
check(FinamiDesignPolicy.readyLooks == FinamiDesignPolicy.looks && FinamiDesignPolicy.readyLooks.allSatisfy { FinamiDesignPolicy.currentDesign($0) == $0 }, "all eight skins can be chosen")
let premium = FinamiStudioTokens.resolve("Finami Premium", dark: true)!, hybrid = FinamiStudioTokens.resolve("Finami Hybrid", dark: true)!
check(premium.background == 0x0C0C0E && premium.surface == 0x1B1B1F && premium.accent == 0xE3C078, "Premium: black and gold, as approved (3А)")
check(hybrid.background == 0x12151C && hybrid.surface == 0x1F242E && hybrid.accent == 0x7FB0FF, "Hybrid: graphite and blue, as approved (3В)")
// The quiet fill of rows and buttons (FinamiLook.wash) and the texts that keep their meaning, in the light theme.
for (name, wash) in [("Finami Premium", UInt32(0xF7F7F6)), ("Finami Hybrid", 0xE9EEF6)] {
    let t = FinamiStudioTokens.resolve(name, dark: false)!
    for page in [wash, t.background, t.surface, t.soft] { check([t.ink, t.muted, t.accent, 0x0A6C46, 0x9C4F0A, 0xB3262E].allSatisfy { FinamiStudioTokens.contrast($0, page) >= 4.5 }, "\(name) light: every text on \(String(page, radix: 16))") }
}
let whiteGold = FinamiStudioTokens.resolve("Finami Premium", dark: false)!
check(whiteGold.background == 0xF7F7F6 && whiteGold.line == 0xECEBE8 && FinamiStudioTokens.contrast(0x271B04, 0xE3C078) >= 4.5, "Premium light: white with a gold button, as approved (Б)")
check([whiteGold.ink, whiteGold.muted, whiteGold.accent, 0xB3262E].allSatisfy { FinamiStudioTokens.contrast($0, 0xF0EFEC) >= 4.5 }, "and its quiet buttons are readable")
for name in FinamiDesignPolicy.looks where !FinamiDesignPolicy.readyLooks.contains(name) { check(FinamiDesignPolicy.currentDesign(name) == "Finami Accent", "a skin without colours opens the main one: " + name) }
for name in FinamiDesignPolicy.readyLooks { for dark in [false, true] {
    let t = FinamiStudioTokens.resolve(name, dark: dark)!
    let pairs = [(t.ink, t.background), (t.ink, t.surface), (t.muted, t.background), (t.muted, t.surface), (t.accent, t.surface), (t.accent, t.background), (t.onAccent, t.accent), (t.onSoft, t.soft)]
    check(pairs.allSatisfy { FinamiStudioTokens.contrast($0.0, $0.1) >= 4.5 }, "text contrast " + name + (dark ? " dark" : " light"))
} }
SWIFT
swiftc -warnings-as-errors WidgetShared/FinamiStudioTokens.swift Finora/FinamiDesignPolicy.swift Finora/FinamiLookCore.swift Finora/MoneyCore.swift "$tmp/Preferences.swift" "$tmp/main.swift" -o "$tmp/test" 2>"$tmp/errors" || { cat "$tmp/errors" >&2; exit 1; }
"$tmp/test"

# ChatGPT's review of c946b99: wiring that the pure checks above cannot reach (source checks).
python3 - <<'PY'
from pathlib import Path
def text(name): return Path('Finora/' + name).read_text(encoding='utf-8')
calendar, payments, reports, parts, windows = text('FinamiLookCalendar.swift'), text('FinamiPayments.swift'), text('FinamiLookReports.swift'), text('FinamiLookParts.swift'), text('FinamiLookWindows.swift')
checks = {
    "the gold button of the light Premium is wired": '(finamiPaletteColor(0xE3C078), finamiPaletteColor(0x271B04)) : (accent, onAccent)' in parts and 'finamiPaletteColor(0xF0EFEC)' in parts and 'Circle().fill(look.filled.fill)' in text('FinamiFusionCrystal.swift'),
    "the light colours checked above are the ones in use": all(c in parts for c in ('shade(0x28272C, 0xF7F7F6)', 'shade(0x2B323F, 0xE9EEF6)', 'shade(0x8FF0C4, 0x0A6C46)', 'shade(0xFFD2A6, 0x9C4F0A)', 'shade(0xFFB0B4, 0xB3262E)')),
    "a calendar row never opens another payment date": 'upcomingPayments.first(where: { $0.id == event.paymentID })' not in calendar and 'if let target = event.payment {' in calendar,
    "a paid calendar date opens its operation": 'event.operationID' in calendar and '.sheet(item: $operation) { OpEditor(.saved($0))' in calendar and 'operationID: r.operationID' in text('FinamiIntelligence.swift'),
    "a remainder the app filled in is hidden with the account": 'hidePayment && amountFilledByApp' in payments and payments.count('filledAmount = enteredAmount') == 2,
    "report rows keep their own order when sums are hidden": reports.count('finamiBreakdown(') == 2 and 'fixed: s.db.accounts.map(\\.id)' in reports and 'masked ? group.categories.sorted' in reports,
    "refund rows stay in the breakdown": 'groups.refunded' in reports and 'rows.refunded' in reports and '.filter { $0.amount > 0 }' not in reports and '$0.value.expense > 0 }' not in reports,
    "the current period is compared half-open": 'finamiIsCurrentPeriod(' in reports and '.contains(interval.start)' not in reports,
    "a new start reads the end first": 'finamiCustomEnd(afterFrom:' in reports and 'finamiCustomRange(' in reports,
    "a paid-off ring says so": '"Погашено"' in parts,
    "the last installment date is the calendar's": '?.lastDate' in windows,
    "a later missed or planned date opens nothing": 'if item.isFirstUnpaid { Button { payment = item.payment }' in calendar and 'Button { payment = item.payment } label: {\n' not in calendar and text('FinamiLookHome.swift').count('if row.isFirstUnpaid {') == 3,
    "the editor never shows a hidden sum in its field, its pad or its bar": 'let hidden = editorMasked || s.operationAmountsMasked(o)\n    return FinamiLookAmount(text: amount, hidden: hidden,' in text('FinamiOperations.swift') and 'openPad: { padDraft = hidden ? "" : amount; numberPad = true }' in text('FinamiOperations.swift') and 'if editorMasked || s.operationAmountsMasked(o) { return "••••" }' in text('FinamiOperations.swift'),
}
home, money = text('FinamiLookHome.swift'), text('FinamiLookMoney.swift')
checks.update({
    "the balance card hides its bar together with any of its sums": 'charts && !ownHidden && !creditHidden { balanceBar(' in home,
    "accounts on Home have the same line as in their window": 'case .accounts: accounts(' in home and 's.lookAccountLine(' in home and 's.lookAccountLine(' in money,
    "a hidden account or block hides its line on Home": 'masked: hidden || s.accountMasked(account.id)' in home,
    "the category ring follows its eye, the private mode and the switch of charts": 'case .categories: categories(compact, hidden: isHidden([.categories], stored))' in home and 'if hidden || s.aggregatesMasked { Text(finamiHiddenCategoriesText)' in home and 'if charts { FinamiLookCategoryRing(' in home,
    "one icon for one category on Home": 'finamiCategoryParts(' in home,
    "the calendar on Home is the calendar of the screen and follows the eye of its block": 'FinamiLookCalendar(home: true, compact: compact).environment(\\.finamiMask, hidden)' in home and 'blockMask || s.privateAmounts || s.paymentMasked(event.paymentID)' in calendar,
})
for name, ok in checks.items():
    assert ok, name
    print('PASS: ' + name)
PY
