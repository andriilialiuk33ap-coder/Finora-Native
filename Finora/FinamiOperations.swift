import SwiftUI
import UIKit

struct OperationRow: View {
  @EnvironmentObject var s: Store
  @Environment(\.finamiMask) private var masked
  var o: Operation
  private var amountsMasked:Bool { masked || s.operationAmountsMasked(o) }
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  private var style: String { s.db.preferences?.designStyle(for: "operations") ?? (FinamiDesignPolicy.activeDesigns.contains(s.db.preferences?.design ?? "") ? "compactLedger" : "classicPremium") }
  private var size: String { s.db.preferences?.designSize(for: "operations") ?? "M" }
  private var tint: Color {
    // 2026-12-10 (approved mock-up): on a Studio page an expense keeps its category colour.
    if studioRow && o.kind == .expense { return finamiCategoryTint(o.category) }
    return (o.kind == .income || o.kind == .receipt) ? .green : o.kind == .expense ? .orange : .blue
  }
  private var studioRow: Bool { FinamiDesign(rawValue: s.db.preferences?.design ?? "")?.isStudio == true }
  /// The day is the section title and the sign is in the amount, so a Studio row says only the category and the account.
  private var subtitle: String {
    if studioRow && o.kind == .transfer && !o.destination.isEmpty {
      return s.accountName(o.account) + " → " + s.accountName(o.destination)
    }
    if studioRow && merchantTitle == o.category && o.splitParts.isEmpty { return s.accountName(o.account) }
    return studioRow ? (o.kind == .transfer ? "Переказ" : o.categoryLabel) + " · " + s.accountName(o.account)
      : "\(o.displayKindTitle) · \(s.accountName(o.account)) · \(o.date.formatted(.finamiDate.day().month(.abbreviated).year().locale(Locale(identifier: "uk_UA"))))"
  }
  private var emoji: String? { studioRow && o.kind == .expense ? finamiLeadingEmoji(o.category) : nil }
  private var merchantTitle: String {
    let text = o.note.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty || text.lowercased() == "bank message" {
      return o.kind == .transfer ? "Переказ" : o.category == "Без категорії" ? o.displayKindTitle : o.category
    }
    return finamiMerchantDisplay(text)
  }
  private var details: some View {
    VStack(alignment:.leading,spacing:3) {
      Text(merchantTitle).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
      Text(subtitle)
        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      if !studioRow && style != "compactLedger" && size != "S" { Text(o.sourceLabel).font(.caption2).foregroundStyle(.secondary) }
    }.frame(maxWidth:.infinity,alignment:.leading)
  }
  private var amounts: some View {
    VStack(alignment:.trailing,spacing:2) {
      Text(amountsMasked ? "••••" : (o.kind == .transfer ? "" : o.kind.incoming ? "+" : "−") + money(o.amount))
        .font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle((o.kind == .income || o.kind == .receipt) ? Color.finamiPositive : Color.primary)
        .lineLimit(dynamicTypeSize >= .xxLarge ? nil : 1).minimumScaleFactor(0.85)
      if let n=o.originalAmount, let code=o.originalCurrency, code != "UAH" { Text(amountsMasked ? "••••" : s.visibleMoney(n,code)).font(.caption).foregroundStyle(.secondary) }
    }
  }
  private var tileSize: CGFloat {
    if style == "compactLedger" || size == "S" { return 32 }
    if style == "merchantCards" || size == "L" { return 48 }
    return s.db.preferences?.modernCompactSpacing == true ? 36 : 42
  }
  private var standard: some View {
    HStack(alignment: .center, spacing: style == "compactLedger" ? 7 : 10) {
      FinamiBrandTile(name: o.note, icon: finamiOperationIcon(o), tint: tint, side: tileSize, merchantsOnly: true, emoji: emoji)
      if dynamicTypeSize >= .xxLarge {
        VStack(alignment: .leading, spacing: 8) { details; amounts.frame(maxWidth: .infinity, alignment: .leading) }
      } else {
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 8) { details; amounts.layoutPriority(1).fixedSize(horizontal: true, vertical: false) }
          VStack(alignment: .leading, spacing: 6) { details; amounts.frame(maxWidth: .infinity, alignment: .leading) }
        }
      }
    }
  }
  @ViewBuilder var body: some View {
    Group {
      if let design = FinamiDesign(rawValue: s.db.preferences?.design ?? ""), design.usesConceptLayout && !design.isStudio {
        FinamiConceptJournalRow(operation:o,design:design,pro:s.db.preferences?.designDashboard == "analytics")
      } else {
      switch style {
      case "merchantCards":
        VStack(alignment: .leading, spacing: 8) {
          HStack { FinamiBrandTile(name: o.note, icon: finamiOperationIcon(o), tint: tint, side: tileSize, merchantsOnly: true); details }
          Divider()
          amounts.frame(maxWidth: .infinity, alignment: .trailing)
        }.padding(10).background(tint.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
      case "dailyJournal":
        HStack(alignment: .center, spacing: 8) {
          Capsule().fill(tint.opacity(0.5)).frame(width: 2).accessibilityHidden(true)
          standard
        }.fixedSize(horizontal: false, vertical: true)
      default: standard
      }
      }
    }.frame(minHeight: 44)
  }
}
struct Operations: View {
  @EnvironmentObject var s: Store
  @Environment(\.finamiLook) private var skin
  @State private var search = ""
  @State private var settledSearch = ""
  /// The new look keeps the search behind its icon.
  @State private var searching = false
  @FocusState private var searchFocused: Bool
  @Environment(\.dynamicTypeSize) private var typeSize
  @State private var edit: FinamiEdit<Operation>?
  @State private var operationSettings = false
  @State private var inspectedRecord: FinamiOperationLine?
  @State private var pendingEditor: FinamiEdit<Operation>?
  @State private var batchCategories = false
  @State private var choosing = false
  @State private var chosen = FinamiChosenOperations()
  var filter: String { s.db.preferences?.operationsFilter ?? "all" }
  var sort: OperationSort { OperationSort(rawValue:s.db.preferences?.operationsSort ?? "") ?? .newest }
  var filterBinding:Binding<String>{Binding(get:{filter},set:{v in s.changeAppearance { p in p.operationsFilter=v }})}
  var sortBinding:Binding<OperationSort>{Binding(get:{sort},set:{v in s.changeAppearance { p in p.operationsSort=v.rawValue }})}
  @State private var voice = false
  @State private var scan = false
  // C1: the account is shared with Home and Reports. O3: the shared month fills the period only while «Обмежити період» is on.
  private var accountFilter: String { s.focusAccount }
  private var accountBinding: Binding<String> { Binding(get: { s.focusAccount }, set: { s.setFocusAccount($0) }) }
  @AppStorage(FinamiFocusMonth.key) private var focusMonth = ""
  /// The shared month the dates were last taken from. Dates the user picks by hand stay until the shared month changes.
  @State private var periodMonth: String?
  @State private var categoryFilter = "all"
  @State private var pageSize = 150
  @State private var usePeriod = false
  @State private var dateFrom = Calendar.current.date(byAdding:.month,value:-1,to:Date()) ?? Date()
  @State private var dateTo = Date()
  /// O3: fills the period from the shared month. Does nothing while the period filter is off.
  private func syncPeriod(force: Bool = false) {
    guard usePeriod, force || periodMonth != focusMonth,
          let bounds = FinamiFocusMonth.bounds(FinamiFocusMonth.resolve(focusMonth)) else { return }
    dateFrom = bounds.from; dateTo = bounds.to; periodMonth = focusMonth
  }
  @State private var minimum = ""
  @State private var maximum = ""
  @State private var reviewOnly = false
  @State private var bankFilter = "all"
  var filtered: [Operation] {
    let from = usePeriod ? Calendar.current.startOfDay(for:min(dateFrom,dateTo)) : nil
    let end = usePeriod ? Calendar.current.date(byAdding:.day,value:1,to:Calendar.current.startOfDay(for:max(dateFrom,dateTo))) : nil
    return s.queryHistory(.init(kind:filter,account:accountFilter,category:categoryFilter,search:settledSearch,sort:sort,hideAmounts:s.privateAmounts,from:from,until:end,minimum:bankMinor(minimum),maximum:bankMinor(maximum),reviewOnly:reviewOnly,sourceBank:bankFilter == "all" ? nil : bankFilter))
  }
  var chronological: Bool { sort == .newest || sort == .oldest }
  private var searchTerm: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }
  private var searchPending: Bool { searchTerm != settledSearch }
  private var activeFilters: Int {
    [filter != "all", accountFilter != "all", categoryFilter != "all", usePeriod,
     !s.privateAmounts && (!minimum.isEmpty || !maximum.isEmpty), reviewOnly, bankFilter != "all"].filter { $0 }.count
  }
  private func resetFilters() {
    if filter != "all" || sort != .newest {
      s.changeAppearance { $0.operationsFilter = "all"; $0.operationsSort = OperationSort.newest.rawValue }
    }
    // The account is shared, so resetting it here shows all accounts on Home and Reports too.
    s.setFocusAccount("all"); categoryFilter = "all"; search = ""; settledSearch = ""
    usePeriod = false; periodMonth = nil; minimum = ""; maximum = ""; reviewOnly = false; bankFilter = "all"; pageSize = 150
  }

  func action(_ kind: Kind, _ title: String, _ icon: String, _ tint: Color) -> some View {
    Button { edit = .new(Operation(kind: kind, account: s.db.accounts.first?.id ?? cash)) } label: {
      VStack(spacing: 6) { FinamiIconTile(icon: icon, tint: tint, side: 40); Text(title).font(.caption.weight(.medium)) }.frame(maxWidth: .infinity).padding(.vertical, 6)
    }.buttonStyle(.plain)
  }
  private func presentEditor(_ value: FinamiEdit<Operation>) {
    pendingEditor = value
    inspectedRecord = nil
  }
  private func operationDetails(_ operation: Operation) -> some View {
    NavigationStack {
      ScrollView {
        if let live = s.db.operations.first(where: { $0.id == operation.id }) {
          VStack(alignment: .leading, spacing: 14) {
            OperationRow(o: live)
            Divider()
            LabeledContent("Дата й час", value: live.date.formatted(FinamiDateText.dayTime))
            LabeledContent("Тип", value: live.displayKindTitle)
            LabeledContent("Рахунок", value: s.accountName(live.account))
            if live.kind == .transfer {
              LabeledContent("Куди", value: s.accountName(live.destination))
            } else if live.kind.isReportCategory {
              LabeledContent("Категорія", value: live.category)
            }
            Divider()
            Button { presentEditor(.saved(live)) } label: {
              Label("Редагувати", systemImage: "pencil").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            if let copy = FinamiRepeatDraft.make(live, accounts: s.db.accounts, masked: s.operationAmountsMasked(live)) {
              Button { presentEditor(.new(copy)) } label: {
                Label("Створити копію", systemImage: "doc.on.doc").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
              }
              Menu {
                ForEach([1, 7, 14, 30], id: \.self) { days in
                  if let day = Calendar.current.date(byAdding: .day, value: days, to: copy.date) {
                    Button(day.formatted(FinamiDateText.dayTime)) {
                      var dated = copy
                      dated.date = day
                      presentEditor(.new(dated))
                    }
                  }
                }
              } label: {
                Label("Повторити на дату", systemImage: "calendar.badge.plus").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
              }
              Text("Відкриється нова чернетка. Перевір дату й суму перед збереженням.")
                .font(.caption).foregroundStyle(.secondary)
            }
          }.padding(18)
        } else { Text("Запис більше недоступний").padding() }
      }.finamiPage().navigationTitle("Деталі операції").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Закрити") { inspectedRecord = nil } }
    }.presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
  }
  func operationList(_ values: [Operation]) -> some View {
    let style = s.db.preferences?.designStyle(for: "operations") ?? (FinamiDesignPolicy.activeDesigns.contains(s.db.preferences?.design ?? "") ? "compactLedger" : "classicPremium")
    return LazyVStack(spacing: style == "merchantCards" ? 6 : 0) {
      ForEach(values) { o in
        HStack(spacing: 0) {
        Button { edit = .saved(o) } label: { OperationRow(o: o).padding(.vertical, style == "compactLedger" ? 4 : s.db.preferences?.modernCompactSpacing == true ? 7 : 12).padding(.horizontal, 12).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityIdentifier("qa.operations.record." + o.id)
          .contextMenu {
            if let draft = FinamiRepeatDraft.make(o, accounts: s.db.accounts, masked: s.operationAmountsMasked(o)) {
              Button { edit = .new(draft) } label: { Label("Повторити операцію", systemImage: "doc.on.doc") }
            }
            Button { edit = .saved(o) } label: { Label("Редагувати", systemImage: "pencil") }
          }
        if studio {
          Button { inspectedRecord = FinamiOperationLine(main: o) } label: {
            Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle())
          }.buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Деталі операції")
            .accessibilityIdentifier("qa.operations.details." + o.id)
        }
        }
        if o.id != values.last?.id && style != "merchantCards" { Divider().padding(.leading, 62) }
      }
    }.modifier(FinamiCardStyle(tint:.teal))
  }
  // The same total as on the home screen: new events and saved operations that still need an answer.
  private var incomingSummary: String {
    let saved = s.savedAttentionCount
    var parts: [String] = []
    if !s.capturePending.isEmpty { parts.append("нові: \(s.capturePending.count)") }
    if saved > 0 { parts.append("уточнити збережені: \(saved)") }
    return parts.isEmpty ? "Усе перевірено" : parts.joined(separator: " · ")
  }
  private var incomingCount: Int { s.attentionCount }
  /// 2026-12-10: «25 нових, 3 уточнити» under «Вхідні · 28».
  private var incomingShort: String {
    let saved = s.savedAttentionCount
    var parts: [String] = []
    if !s.capturePending.isEmpty { parts.append("\(s.capturePending.count) нових") }
    if saved > 0 { parts.append("\(saved) уточнити") }
    return parts.isEmpty ? "Усе перевірено" : parts.joined(separator: ", ")
  }
  private var incomingSection: some View {
    let count = incomingCount
    return NavigationLink {
      FinamiReportReviewList(ids: [], account: nil, maskAmounts: s.privateAmounts, inboxOnly: true)
    } label: {
      HStack(spacing: 12) {
        FinamiIconTile(icon: "tray.and.arrow.down.fill", tint: .orange, side: 40)
        VStack(alignment: .leading, spacing: 4) {
          Text("Вхідні операції").font(.headline)
          Text(incomingSummary).font(.caption).foregroundStyle(.secondary)
          if s.captureWarning != nil { Text("Є попередження черги").font(.caption).foregroundStyle(Color.finamiWarning) }
        }
        Spacer(minLength: 0)
        Text(String(count)).font(.headline.monospacedDigit()).foregroundStyle(count == 0 ? Color.secondary : Color.finamiWarning)
        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
      }.padding(12).frame(minHeight: 44).contentShape(Rectangle())
    }.buttonStyle(.plain).modifier(FinamiCardStyle(tint: .orange))
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("qa.operations.inbox")
      .accessibilityValue(String(count))
  }
  private var studio: Bool { FinamiDesign(rawValue: s.db.preferences?.design ?? "")?.isStudio == true }
  private var searchField: some View {
    HStack {
      Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
      TextField("Магазин, категорія, сума", text: $search).focused($searchFocused).accessibilityIdentifier("qa.operations.search")
      if !search.isEmpty { Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).accessibilityLabel("Очистити пошук") }
    }.padding(12).modifier(FinamiCardStyle(tint: .teal))
  }
  /// The new look finds every transfer, also the ones that a statement recorded on one side.
  private var typeTags: [String] { ["all", Kind.expense.rawValue, Kind.income.rawValue, newLook ? FinamiHistoryQuery.movements : Kind.transfer.rawValue] }
  private var newLook: Bool { FinamiDesign(rawValue: s.db.preferences?.design ?? "")?.isLook == true }
  @ViewBuilder private func inspected(_ line: FinamiOperationLine) -> some View {
    if newLook { FinamiLookOperationWindow(line: line, edit: presentEditor) } else { operationDetails(line.main) }
  }
  private func choose(_ line: FinamiOperationLine) {
    if !choosing { choosing = true; chosen = FinamiChosenOperations() }
    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    chosen.toggle(line)
  }
  private func stopChoosing() { choosing = false; chosen = FinamiChosenOperations() }
  private func lookRow(_ line: FinamiOperationLine) -> some View {
    // A button would also open the window when the finger is lifted after a long press. Copying and editing are in the window.
    let marked = choosing && chosen.contains(line), paint = skin.action(.green).fill
    return FinamiLookOperationRow(line: line).padding(.horizontal, 12)
      .background(marked ? paint.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
      .overlay { if marked { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(paint, lineWidth: 1.5).allowsHitTesting(false) } }
      .onTapGesture { if choosing { chosen.toggle(line) } else { inspectedRecord = line } }
      .onLongPressGesture(minimumDuration: 0.4) { choose(line) }
      .accessibilityAddTraits(marked ? [.isButton, .isSelected] : .isButton)
      .accessibilityAction { if choosing { chosen.toggle(line) } else { inspectedRecord = line } }
      .accessibilityAction(named: Text("Вибрати")) { choose(line) }
      .accessibilityIdentifier("qa.operations.record." + line.id)
  }
  private func lookList(_ values: [Operation]) -> some View {
    let lines = finamiOperationLines(values, accounts: s.db.accounts, masked: s.operationAmountsMasked)
    return FinamiLookCard(padding: 0) {
      LazyVStack(spacing: 0) {
        ForEach(lines) { line in
          lookRow(line)
          if line.id != lines.last?.id { Rectangle().fill(skin.line).frame(height: 1).padding(.leading, 61) }
        }
      }
    }
  }
  private func monthTitle(_ month: Date) -> String {
    let calendar = Calendar.current
    return finamiMonthName(month) + (calendar.isDate(month, equalTo: Date(), toGranularity: .year) ? "" : " \(calendar.component(.year, from: month))")
  }
  private func chooseMonth(_ month: Date) {
    focusMonth = FinamiFocusMonth.stored(month)
    usePeriod = true
    // Also when nothing above changed: dates picked by hand give way to the month that was tapped.
    if let bounds = FinamiFocusMonth.bounds(month) { dateFrom = bounds.from; dateTo = bounds.to; periodMonth = focusMonth }
  }
  /// The month when the dates are exactly one, otherwise the dates.
  private var periodTitle: String {
    let calendar = Calendar.current, from = calendar.startOfDay(for: min(dateFrom, dateTo)), to = calendar.startOfDay(for: max(dateFrom, dateTo))
    if let bounds = FinamiFocusMonth.bounds(from), calendar.isDate(bounds.from, inSameDayAs: from), calendar.isDate(bounds.to, inSameDayAs: to) { return monthTitle(from) }
    return finamiLookDay(from) + " – " + finamiLookDay(to)
  }
  /// Ф2 (owner, 2026-12-23): month, type, account and category in four equal lists, as in the calendar of payments.
  /// The month is chosen here as well: earlier the button only repeated the month of Reports.
  private var lookFilters: some View {
    let single = typeSize.isAccessibilitySize
    let row = single ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 8))
    let account = s.db.accounts.first { $0.id == accountFilter }
    return VStack(spacing: 0) {
      row {
        FinamiLookFilterMenu(name: "Період", title: usePeriod ? periodTitle : "Увесь час", active: usePeriod, id: "qa.operations.quick.month", font: .subheadline) {
          Button { usePeriod = false } label: { choice("Увесь час", !usePeriod) }
          ForEach(finamiMonthChoices(today: Date(), chosen: FinamiFocusMonth.resolve(focusMonth)), id: \.self) { month in
            Button { chooseMonth(month) } label: { choice(monthTitle(month), usePeriod && periodTitle == monthTitle(month)) }
          }
          Button { usePeriod = true; operationSettings = true } label: { Label("Обрати дати…", systemImage: "calendar") }
        }
        FinamiLookFilterMenu(name: "Тип", title: filter == "all" ? "Усі типи" : typeTitle, active: filter != "all", id: "qa.operations.quick.type", font: .subheadline) {
          Picker("Тип", selection: filterBinding) {
            Text("Усі типи").tag("all")
            ForEach(typeTags.filter { $0 != "all" }, id: \.self) { Text(Self.typeTitles[$0] ?? $0).tag($0) }
            ForEach(Kind.allCases.filter { !typeTags.contains($0.rawValue) && $0 != .transfer }) { Text($0.title).tag($0.rawValue) }
            Text("Зняття готівки").tag("cashWithdrawal")
          }
        }
      }
      row {
        FinamiLookFilterMenu(name: "Рахунок", title: account?.name ?? "Усі рахунки", active: account != nil, id: "qa.operations.quick.account", font: .subheadline) {
          Picker("Рахунок", selection: accountBinding) {
            Text("Усі рахунки").tag("all")
            ForEach(finamiOrderedAccounts(s.db.accounts)) { Text($0.name).tag($0.id) }
          }
        }
        FinamiLookFilterMenu(name: "Категорія", title: categoryFilter == "all" ? "Усі категорії" : categoryFilter, active: categoryFilter != "all", id: "qa.operations.quick.category", font: .subheadline) {
          Picker("Категорія", selection: $categoryFilter) {
            Text("Усі категорії").tag("all"); Text("Без категорії").tag("Без категорії")
            ForEach(finamiFilterCategories(s.db.operations).filter { $0 != "Без категорії" }, id: \.self) { Text($0).tag($0) }
          }
        }
      }
    }
  }
  @ViewBuilder private func choice(_ title: String, _ chosen: Bool) -> some View {
    if chosen { Label(title, systemImage: "checkmark") } else { Text(title) }
  }
  /// Dates, sums, the bank and the order are asked for rarely, so they wait beside the opened search.
  private var lookSearch: some View {
    HStack(spacing: 8) {
      searchField
      Button { operationSettings = true } label: { FinamiLookRound(symbol: "slider.horizontal.3") }
        .buttonStyle(.plain).accessibilityLabel("Дати, сума, банк і порядок").accessibilityIdentifier("qa.operations.filters")
    }.onAppear { searchFocused = true }
  }
  private func toggleSearch() {
    if searching { search = "" }
    searching.toggle()
  }
  /// With a category filter a split purchase counts only with its part of that category, as in Reports.
  private var shareCategory: String? { categoryFilter == "all" ? nil : categoryFilter }
  private func lookHidden(_ rows: [Operation]) -> Bool { s.privacyPolicy.masksAggregates || rows.contains(where: s.operationAmountsMasked) }
  private func lookDaySum(_ rows: [Operation]) -> String? {
    guard !rows.isEmpty else { return nil }
    return lookHidden(rows) ? "••••" : FinamiOperationTotals(rows, category: shareCategory)?.dayText { finamiShortMoney($0) }
  }
  private func lookDayTitle(_ day: Date) -> String {
    let calendar = Calendar.current
    let date = calendar.isDate(day, equalTo: Date(), toGranularity: .year) ? finamiLookDay(day) : day.formatted(.finamiDate.day().month(.abbreviated).year().locale(Locale(identifier: "uk_UA")))
    if calendar.isDateInToday(day) { return "Сьогодні, " + date }
    if calendar.isDateInYesterday(day) { return "Вчора, " + date }
    return day.formatted(.finamiDate.weekday(.abbreviated).locale(Locale(identifier: "uk_UA"))).capitalized + ", " + date
  }
  /// The chosen dates, or this month while the whole time is listed. The sums follow the search and every filter.
  private func lookPeriod(_ values: [Operation]) -> (title: String, rows: [Operation]) {
    let calendar = Calendar.current, month = Date()
    guard usePeriod else {
      guard let interval = calendar.dateInterval(of: .month, for: month) else { return (finamiMonthName(month), []) }
      return (finamiMonthName(month), values.filter { $0.date >= interval.start && $0.date < interval.end })
    }
    return (periodTitle, values)
  }
  private func lookSummary(_ values: [Operation]) -> some View {
    let period = lookPeriod(values), hidden = lookHidden(period.rows), totals = FinamiOperationTotals(period.rows, category: shareCategory, before: finamiPlannedFrom(Date()))
    return FinamiLookCard(.balance) {
      VStack(alignment: .leading, spacing: 10) {
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 8) { Text(period.title).font(.headline).lineLimit(1); Spacer(minLength: 8); lookSums(totals, hidden: hidden).lineLimit(1) }
          VStack(alignment: .leading, spacing: 4) { Text(period.title).font(.headline); lookSums(totals, hidden: hidden) }
        }.accessibilityElement(children: .combine).accessibilityIdentifier("qa.operations.summary")
        lookInbox
      }
    }
  }
  @ViewBuilder private func lookSums(_ totals: FinamiOperationTotals?, hidden: Bool) -> some View {
    if searchPending { Text("Пошук…").font(.subheadline).foregroundStyle(skin.muted) }
    else if hidden { Text("••••").font(.subheadline) }
    else if let totals {
      if totals.expense == 0 && totals.income == 0 { Text("без витрат і доходів").font(.subheadline).foregroundStyle(skin.muted) }
      else {
        HStack(spacing: 6) {
          if totals.expense != 0 {
            Text((totals.expense > 0 ? "−" : "+") + finamiShortMoney(abs(totals.expense))).foregroundStyle(totals.expense > 0 ? skin.warning : skin.positive)
              .accessibilityLabel((totals.expense > 0 ? "Витрати " : "Повернення ") + finamiShortMoney(abs(totals.expense)))
          }
          if totals.expense != 0 && totals.income != 0 { Text("·").foregroundStyle(skin.muted).accessibilityHidden(true) }
          if totals.income != 0 { Text("+" + finamiShortMoney(totals.income)).foregroundStyle(skin.positive).accessibilityLabel("Доходи " + finamiShortMoney(totals.income)) }
        }.font(.subheadline).monospacedDigit()
      }
    } else { Text("Сума завелика").font(.subheadline).foregroundStyle(skin.warning) }
  }
  private var lookIncoming: String {
    let new = s.capturePending.count
    return new > 0 && s.savedAttentionCount == 0 ? "\(new) " + finamiUkrainianCount(new, "нова операція", "нові операції", "нових операцій") : incomingShort
  }
  /// The same inbox and the same count as before. The number is said once.
  private var lookInbox: some View {
    let count = incomingCount
    return NavigationLink {
      FinamiReportReviewList(ids: [], account: nil, maskAmounts: s.privateAmounts, inboxOnly: true)
    } label: {
      HStack(spacing: 8) {
        VStack(alignment: .leading, spacing: 2) {
          Text(lookIncoming).font(.subheadline.weight(count == 0 ? .regular : .semibold))
          if s.captureWarning != nil { Text("Є попередження черги").font(.caption).foregroundStyle(skin.warning) }
        }.frame(maxWidth: .infinity, alignment: .leading)
        Text(count == 0 ? "Вхідні" : "Переглянути").font(.subheadline)
        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).accessibilityHidden(true)
      }.foregroundStyle(skin.ink).padding(.horizontal, 12).padding(.vertical, 8).frame(minHeight: 44)
        .background(skin.row, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityElement(children: .combine)
      .accessibilityIdentifier("qa.operations.inbox").accessibilityValue(String(count))
  }
  private static let typeTitles = ["all": "Усі", Kind.expense.rawValue: "Витрати", Kind.income.rawValue: "Доходи", Kind.transfer.rawValue: "Перекази", FinamiHistoryQuery.movements: "Перекази"]
  private var typeTitle: String { filter == "cashWithdrawal" ? "Зняття готівки" : Self.typeTitles[filter] ?? Kind(rawValue: filter)?.title ?? filter }
  private func capsule(_ title: String, selected: Bool) -> some View {
    Text(title).font(.subheadline.weight(.medium)).padding(.horizontal, 14).frame(minHeight: 36)
      .foregroundStyle(selected ? Color(uiColor: .systemBackground) : Color.primary)
      .background(selected ? Color.primary : Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
      .frame(minHeight: 44).contentShape(Rectangle())
  }
  @ViewBuilder private var journalSearch: some View {
    HStack(spacing: 8) {
      searchField
      Button { operationSettings = true } label: {
        Image(systemName: "slider.horizontal.3").font(.headline)
          .frame(width: 46, height: 46)
          .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
          .overlay(alignment: .topTrailing) {
            if activeFilters > 0 {
              Text(String(activeFilters)).font(.caption2.bold()).padding(4)
                .background(Color.accentColor, in: Circle()).foregroundStyle(Color(uiColor: .systemBackground))
            }
          }
      }.buttonStyle(.plain).accessibilityLabel("Фільтри").accessibilityValue(String(activeFilters))
        .accessibilityIdentifier("qa.operations.filters")
    }
    if filter != "all" {
      Button { filterBinding.wrappedValue = "all" } label: {
        Label(typeTitle, systemImage: "xmark.circle.fill").font(.subheadline).frame(minHeight: 44)
      }.accessibilityLabel("Прибрати фільтр " + typeTitle).accessibilityIdentifier("qa.operations.type.clear")
    }
  }
  private var studioFilters: some View {
    NavigationStack {
      FinamiForm {
        if !newLook {
          Section("Тип") {
            ScrollView(.horizontal, showsIndicators: false) {
              HStack(spacing: 8) {
                ForEach(typeTags, id: \.self) { tag in
                  Button { if filter != tag { filterBinding.wrappedValue = tag } } label: { capsule(Self.typeTitles[tag] ?? tag, selected: filter == tag) }
                    .buttonStyle(.plain).accessibilityAddTraits(filter == tag ? .isSelected : []).accessibilityIdentifier("qa.operations.type." + tag)
                }
                Menu {
                  ForEach(Kind.allCases.filter { !typeTags.contains($0.rawValue) }) { kind in Button(kind.title) { filterBinding.wrappedValue = kind.rawValue } }
                  Button("Зняття готівки") { filterBinding.wrappedValue = "cashWithdrawal" }
                } label: { capsule(typeTags.contains(filter) ? "Інші" : typeTitle, selected: !typeTags.contains(filter)) }
              }.padding(.vertical, 2)
            }
          }
        }
        Section("Період") {
          Picker("Період", selection: $usePeriod) { Text("Увесь час").tag(false); Text("Обрати дати").tag(true) }.pickerStyle(.segmented)
          if usePeriod {
            DatePicker("Від", selection: $dateFrom, displayedComponents: .date)
            DatePicker("До", selection: $dateTo, displayedComponents: .date)
            Text("Спочатку — місяць зі Звітів: " + finamiMonthName(FinamiFocusMonth.resolve(focusMonth)) + ".").font(.caption).foregroundStyle(.secondary)
          }
        }
        Section {
          if !newLook {
            Picker("Рахунок", selection: accountBinding) { Text("Усі").tag("all"); ForEach(s.db.accounts) { Text($0.name).tag($0.id) } }
            Picker("Категорія", selection: $categoryFilter) { Text("Усі").tag("all"); ForEach(finamiFilterCategories(s.db.operations), id: \.self) { Text($0).tag($0) } }
          }
          Toggle("Лише непереглянуті", isOn: $reviewOnly)
        }
        Section("Більше") {
          Picker("Сортування", selection: sortBinding) { ForEach(OperationSort.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
          Picker("Банк джерела", selection: $bankFilter) { Text("Усі").tag("all"); ForEach(Array(Set(s.db.operations.compactMap(\.sourceBank))).sorted(), id: \.self) { Text($0).tag($0) } }
          if !s.privateAmounts { FinamiField("Сума від, ₴", text: $minimum, keyboard: .decimalPad); FinamiField("Сума до, ₴", text: $maximum, keyboard: .decimalPad) }
          FinamiComponentStylePicker(component: "operations", title: "Стиль операцій")
        }
        Button { pageSize = 150; operationSettings = false } label: {
          Text(searchPending ? "Показати" : "Показати операції: \(filtered.count)").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
        }.buttonStyle(.borderedProminent).accessibilityIdentifier("qa.operations.filters.apply")
      }.finamiPage().navigationTitle(newLook ? "Дати, сума, банк" : "Фільтри").navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) { Button("Скинути") { resetFilters() }.disabled(activeFilters == 0 && sort == .newest) }
          ToolbarItem(placement: .confirmationAction) { Button("Готово") { pageSize = 150; operationSettings = false } }
        }
    }.presentationDetents([.medium, .large])
  }
  /// Operations A: the inbox as one strip with the same count and route as before.
  private var studioInbox: some View {
    let count = incomingCount
    return NavigationLink {
      FinamiReportReviewList(ids: [], account: nil, maskAmounts: s.privateAmounts, inboxOnly: true)
    } label: {
      HStack(spacing: 10) {
        Image(systemName: "tray.and.arrow.down.fill").foregroundStyle(count == 0 ? Color.secondary : Color.finamiWarning).accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text("Вхідні · \(count)").font(.subheadline.weight(.semibold))
          Text(incomingShort).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
          if s.captureWarning != nil { Text("Є попередження черги").font(.caption).foregroundStyle(Color.finamiWarning) }
        }
        Spacer(minLength: 0)
        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
      }.padding(.horizontal, 12).padding(.vertical, 8).frame(minHeight: 44).contentShape(Rectangle())
        .background(Color.orange.opacity(count == 0 ? 0.06 : 0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }.buttonStyle(.plain)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("qa.operations.inbox")
      .accessibilityValue(String(count))
  }
  private func dayTitle(_ day: Date) -> String {
    let calendar = Calendar.current
    if calendar.isDateInToday(day) { return "Сьогодні" }
    if calendar.isDateInYesterday(day) { return "Вчора" }
    return day.formatted(.finamiDate.weekday(.wide).day().month(.wide).locale(Locale(identifier: "uk_UA")))
  }
  /// Income minus expense of the shown operations of one day, in hryvnias: `amount` is the hryvnia value also for a USD
  /// account (the dollars are in sourceMinor), the same values as Reports. nil when a sum overflows; masked when any
  /// record is private or aggregates are hidden.
  private func daySum(_ rows: [Operation]) -> String? {
    guard !rows.isEmpty else { return nil }
    if s.privacyPolicy.masksAggregates || rows.contains(where: s.operationAmountsMasked) { return "••••" }
    var net: Int64 = 0
    for row in rows {
      let (step, overflow) = row.incomeValue.subtractingReportingOverflow(row.expenseValue)
      guard !overflow else { return nil }
      let (sum, more) = net.addingReportingOverflow(step)
      guard !more else { return nil }
      net = sum
    }
    // 2026-12-10: the same «−» and kopecks as the rows.
    guard net != Int64.min else { return nil }
    return (net > 0 ? "+" : net < 0 ? "−" : "") + finamiExactMoney(abs(net))
  }
  var body: some View {
    let values: [Operation] = searchPending ? [] : filtered
    let displayedValues = Array(values.prefix(pageSize))
    let grouped = Dictionary(grouping: displayedValues) { Calendar.current.startOfDay(for: $0.date) }
    let days = grouped.keys.sorted { sort == .oldest ? $0 < $1 : $0 > $1 }
    ScrollView {
      LazyVStack(alignment: .leading, spacing: (s.db.preferences ?? .init()).finamiInterfaceSpacing) {
        if newLook {
          if searching { lookSearch }
          lookFilters
          lookSummary(values)
        } else if studio {
          // 2026-12-09 · Operations A: search first, type capsules, the inbox as one strip, days with their sums.
          // The card «Журнал» with its add buttons was removed: the round «+» of the bottom menu adds (voice and screenshot too).
          journalSearch
          studioInbox
        } else {
        VStack(alignment: .leading, spacing: 12) {
          FinamiSectionTitle(title: "Журнал операцій", subtitle: searchPending ? "Пошук…" : "\(values.count) записів за вибраними фільтрами", icon: "list.bullet.rectangle.portrait", tint: .teal)
          HStack { action(.expense,"Витрата","minus",.orange); action(.income,"Дохід","plus",.green); action(.transfer,"Переказ","arrow.left.arrow.right",.blue) }
          HStack {
            Button { voice = true } label: { Label("Голос", systemImage: "mic.fill").frame(maxWidth: .infinity).padding(.vertical, 5) }.buttonStyle(.bordered)
            Button { scan = true } label: { Label("Скриншот", systemImage: "doc.viewfinder").frame(maxWidth: .infinity).padding(.vertical, 5) }.buttonStyle(.bordered)
          }
        }.padding(16).modifier(FinamiCardStyle(tint: .teal))
        searchField
        incomingSection
        HStack {
          Picker("Тип", selection: filterBinding) { Text("Усі типи").tag("all"); ForEach(Kind.allCases) { Text($0.title).tag($0.rawValue) }; Text("Зняття готівки").tag("cashWithdrawal") }.pickerStyle(.menu)
          Spacer(minLength: 0)
          Button { operationSettings = true } label: { Label(activeFilters == 0 ? "Фільтри" : "Фільтри (\(activeFilters))", systemImage: "line.3.horizontal.decrease.circle") }.buttonStyle(.bordered)
        }
        }
        // C1: the account can come from Home or Reports, so say which one filters the list.
        if !newLook, let chosen = s.db.accounts.first(where: { $0.id == accountFilter }) {
          Label("Рахунок: " + chosen.name, systemImage: "creditcard").font(.subheadline).foregroundStyle(.secondary)
            .lineLimit(2).accessibilityIdentifier("qa.operations.sharedAccount")
        }
        if activeFilters > 0 || !searchTerm.isEmpty {
          Button { resetFilters() } label: { Label("Очистити пошук і фільтри", systemImage: "xmark.circle") }
            .font(.subheadline).buttonStyle(.bordered).accessibilityIdentifier("qa.operations.clearFilters")
        }
        if searchPending { ProgressView("Пошук…").frame(maxWidth: .infinity).padding(.vertical, 24) }
        else if values.isEmpty { FinamiEmptyCard(title: "Немає операцій", detail: "Додай запис або зміни фільтри пошуку.", icon: "tray") }
        else if chronological {
          // A day cut by «Показати ще» would show only part of its sum, so it shows none.
          let cutDay = values.count > displayedValues.count ? Calendar.current.startOfDay(for: values[displayedValues.count].date) : nil
          ForEach(days, id: \.self) { day in
            VStack(alignment: .leading, spacing: 8) {
              HStack(alignment: .firstTextBaseline) {
                Text(newLook ? lookDayTitle(day) : studio ? dayTitle(day) : day.formatted(.finamiDate.day().month(.wide).year().locale(Locale(identifier: "uk_UA")))).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Spacer(minLength: 8)
                if newLook {
                  if day != cutDay, let sum = lookDaySum(grouped[day] ?? []) {
                    Text(sum).font(.footnote).monospacedDigit().foregroundStyle(.secondary).accessibilityLabel("За день: " + sum)
                  }
                } else if studio, day != cutDay, let sum = daySum(grouped[day] ?? []) {
                  Text(sum).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary).accessibilityLabel("Разом за день " + sum)
                }
              }
              if newLook { lookList(grouped[day] ?? []) } else { operationList(grouped[day] ?? []) }
            }
          }
        } else if newLook { lookList(displayedValues) } else { operationList(displayedValues) }
        if values.count > displayedValues.count {
          Button("Показати ще (\(values.count - displayedValues.count))") { pageSize += 150 }.frame(maxWidth: .infinity).buttonStyle(.bordered)
        }
      }.padding()
    }.modifier(FinamiLookChoiceFrame(active: choosing && newLook, rows: choosing ? chosen.rows(values) : [], cancel: stopChoosing, receipts: { batchCategories = true }))
      .background(finamiScreenBackground(s.db.preferences)).finamiPage().navigationTitle("Операції")
      .onChange(of: newLook) { _ in stopChoosing() }
      .task(id: searchTerm) {
        let term = searchTerm
        if !term.isEmpty {
          do { try await Task.sleep(nanoseconds: 200_000_000) } catch { return }
        }
        guard !Task.isCancelled, term == searchTerm else { return }
        settledSearch = term; pageSize = 150
      }
      .onChange(of: filter) { _ in pageSize = 150 }
      .onChange(of: sort) { _ in pageSize = 150 }
      .onChange(of: accountFilter) { _ in pageSize = 150 }
      .onChange(of: categoryFilter) { _ in pageSize = 150 }
      .onChange(of: usePeriod) { on in pageSize = 150; if on { syncPeriod(force: true) } else { periodMonth = nil } }
      .onChange(of: focusMonth) { _ in syncPeriod() }
      .onAppear { syncPeriod() }
      .onChange(of: dateFrom) { _ in pageSize = 150 }
      .onChange(of: dateTo) { _ in pageSize = 150 }
      .onChange(of: minimum) { _ in pageSize = 150 }
      .onChange(of: maximum) { _ in pageSize = 150 }
      .onChange(of: reviewOnly) { _ in pageSize = 150 }
      .onChange(of: bankFilter) { _ in pageSize = 150 }
      .toolbar {
        if newLook {
          Button(action: toggleSearch) { Image(systemName: searching ? "xmark" : "magnifyingglass") }
            .accessibilityLabel(searching ? "Закрити пошук" : "Пошук").accessibilityIdentifier("qa.operations.search.toggle")
          Button(choosing ? "Готово" : "Вибрати") { if choosing { stopChoosing() } else { choosing = true } }.accessibilityIdentifier("qa.operations.choose")
        } else {
          Button { batchCategories = true } label: { Image(systemName: "checklist") }.accessibilityLabel("Масове уточнення")
        }
        // 2026-12-10: on a Studio page «Фільтри» is the capsule and «+» is the round button of the bottom menu.
        if !studio {
          Button { operationSettings = true } label: { Image(systemName: "slider.horizontal.3") }.accessibilityLabel("Налаштування операцій")
          Button { edit = .new(Operation(account: s.db.accounts.first?.id ?? cash)) } label: { Image(systemName: "plus.circle.fill") }.accessibilityLabel("Додати операцію")
        }
      }.sheet(item: $edit) { OpEditor($0) }
      .sheet(item: $inspectedRecord, onDismiss: {
        if let next = pendingEditor { pendingEditor = nil; edit = next }
      }) { inspected($0) }
      .sheet(isPresented: $batchCategories) { FinamiBatchCategoriesView() }
      .sheet(isPresented: $voice) { FinamiVoice() }
      .sheet(isPresented: $scan) { FinamiScanView().finamiInSheet("Закрити") { scan = false } }
      .sheet(isPresented: $operationSettings) {
        if studio { studioFilters } else {
        NavigationStack { FinamiForm {
          FinamiComponentStylePicker(component: "operations", title: "Стиль операцій")
          Picker("Тип", selection: filterBinding) { Text("Усі").tag("all"); ForEach(Kind.allCases) { Text($0.title).tag($0.rawValue) }; Text("Зняття готівки").tag("cashWithdrawal") }
          Picker("Рахунок", selection: accountBinding) { Text("Усі").tag("all"); ForEach(s.db.accounts) { Text($0.name).tag($0.id) } }
          Picker("Категорія", selection: $categoryFilter) { Text("Усі").tag("all"); ForEach(finamiFilterCategories(s.db.operations), id: \.self) { Text($0).tag($0) } }
          Toggle("Потребують уточнення",isOn:$reviewOnly)
          Picker("Банк джерела",selection:$bankFilter){Text("Усі").tag("all");ForEach(Array(Set(s.db.operations.compactMap(\.sourceBank))).sorted(),id:\.self){Text($0).tag($0)}}
          Toggle("Обмежити період",isOn:$usePeriod)
          if usePeriod { Text("Спочатку — місяць зі Звітів: " + finamiMonthName(FinamiFocusMonth.resolve(focusMonth)) + ". Дати можна змінити.").font(.caption).foregroundStyle(.secondary) }
          if usePeriod { DatePicker("Від",selection:$dateFrom,displayedComponents:.date);DatePicker("До",selection:$dateTo,displayedComponents:.date) }
          if !s.privateAmounts { FinamiField("Сума від, ₴",text:$minimum,keyboard:.decimalPad);FinamiField("Сума до, ₴",text:$maximum,keyboard:.decimalPad) }
          Picker("Сортування", selection: sortBinding) { ForEach(OperationSort.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
          Button("Скинути фільтри") { resetFilters() }
        }.finamiPage().navigationTitle("Фільтри операцій").toolbar { Button("Готово") { pageSize=150;operationSettings = false } } }
        }
      }
  }
}
struct OpEditor: View {
  @EnvironmentObject var s: Store
  @Environment(\.dismiss) var dismiss
  @State var o: Operation
  private let bankIncoming: Bool?
  @State var amount: String
  @Environment(\.finamiMask) private var editorMasked
  @State private var confirm = false
  @State private var learnRule = true
  /// Said when the button has nothing to suggest.
  @State private var compensationSearch = ""
  @State private var selectedLearningCategory: String? = nil
  @State private var entryCurrency = "UAH"
  @State private var rate = ""
  @State private var exactReceived = ""
  @State private var entryFee = ""
  @State private var linkedPaymentID = ""
  @State private var restored: FinamiOperationDraft.Fields?
  // The similar records that the person has called different payments.
  @State private var acceptedSimilar: Set<FinamiSimilarRecord> = []
  @State private var tagsText = ""
  @State private var confirmSave = false
  @State private var savingOperation = false
  @State private var extraExpanded = false
  @State private var initialConfigured = false
  @State private var calculator = false
  @State private var numberPad = false
  @State private var padDraft = ""
  @State private var calculatorInput = ""
  @State private var calculatorMode = "+"
  private var repeatCandidate: Operation? {
    let privacy = s.privacyPolicy
    let payments = s.paymentLookup
    let kind = o.kind, account = o.account
    // Short steps: one long condition is too slow for the compiler to type-check.
    func repeatable(_ row: Operation) -> Bool {
      guard row.kind == kind, row.account == account, row.kind == .expense || row.kind == .income else { return false }
      guard row.captureSource == nil, row.sourceBank == nil, row.bankKey == nil, row.importBatch == nil else { return false }
      guard row.matchedCaptureSources?.isEmpty != false, row.groupedBankParts == nil else { return false }
      guard row.scanImageID == nil, row.scanFingerprint == nil else { return false }
      guard row.entryCurrency != "USD", row.originalCurrency != "USD", row.amount > 0 else { return false }
      guard row.refundOriginalID == nil, row.bankFee == nil else { return false }
      return !privacy.masks(row) && payments.record(for: row.id) == nil
    }
    return s.historyForAccount(account).filter(repeatable).max { $0.date < $1.date }
  }

  @State private var matchingExpenses: [Operation] = []
  @State private var reviewExpense = false
  @State private var inspectedExpense: Operation?
  @State private var reviewedDraft: Operation?

  // Typed separately: the modifier chain of this editor is already long for the compiler.
  private var draft: FinamiEditorDraft<Operation> {
    FinamiEditorDraft(value: o, fields: [amount, entryCurrency, rate, exactReceived, entryFee, linkedPaymentID, tagsText, acceptedSimilar.isEmpty ? "0" : "1"])
  }
  private var linkedRecord: FinamiPaidRecord? { s.paymentLookup.record(for: o.id) }
  private var financialLocked: Bool {linkedRecord != nil || o.groupedBankParts != nil}
  private var savedOperation: Bool { s.db.operations.contains { $0.id == o.id } }
  private var paymentChoices: [FinamiPayment] {
    let choices=s.upcomingPayments.filter { $0.currency == sourceCode && $0.amount > 0 }
    let contract=FinamiContractIdentity(bank:o.sourceBank,suffix:o.creditContractSuffix)
    guard !contract.suffix.isEmpty else{return choices}
    let ids=Set(s.db.obligations.filter{$0.creditContractSuffix==contract.suffix && FinamiContractIdentity(bank:$0.creditBank,suffix:$0.creditContractSuffix).relation(to:contract) != .different}.map(\.id))
    return choices.filter{ids.contains($0.id)} + choices.filter{!ids.contains($0.id)}
  }
  private var selectedPayment: FinamiPayment? { paymentChoices.first { $0.id == linkedPaymentID } }
  private var nativeAmount: Int64? { sourceCode == "USD" ? netEntry : converted }
  // Payments of the chosen contract that were only marked as paid and can be this operation.
  @State private var markedAnswer: FinamiMarkedAnswer?
  private var markedPayments: [FinamiPaidRecord] {
    guard linkedRecord == nil, let payment = selectedPayment, !payment.subscription, let amount = nativeAmount else { return [] }
    return finamiMarkedPayments(payment.id, currency: payment.currency, amount: amount, date: o.date, records: s.db.paidRecords ?? [])
  }
  private var markedSettled: Bool {
    finamiMarkedSettled(markedAnswer, markedPayments)
  }
  private var sameAsMarked: Bool {
    guard case .same? = markedAnswer else { return false }
    return markedSettled
  }
  @ViewBuilder private func markedQuestion(_ payment: FinamiPayment) -> some View {
    let found = markedPayments
    if !found.isEmpty || !markedSettled {
      FinamiMarkedQuestion(found: found, amount: nativeAmount ?? payment.amount,
                           money: { s.privacyPolicy.masksAggregates || s.paymentMasked(payment.id) ? "••••" : s.visibleMoney($0, payment.currency) },
                           answer: $markedAnswer)
    }
  }
  /// This saved operation, when the editor of the chosen contract may have counted it already.
  private var countedOperation: Operation? {
    guard !sameAsMarked, let payment = selectedPayment, let saved = s.db.operations.first(where: { $0.id == o.id }), finamiMaybeCounted(saved, for: payment, in: s.db) else { return nil }
    return saved
  }
  // Typed separately: the form of this editor is already long for the compiler.
  @ViewBuilder private var similarQuestion: some View {
    if countedOperation != nil {
      Toggle(FinamiCountedText.notCounted, isOn: separatePayment).accessibilityIdentifier("qa.operation.notCounted")
      Text(FinamiCountedText.detail).font(.caption).foregroundStyle(Color.finamiWarning)
    } else if !similarPayments.isEmpty {
      Toggle("Це окрема нова оплата", isOn: separatePayment)
      Text("Є схожа або вже записана оплата. Підтвердь лише якщо це інший платіж.").font(.caption).foregroundStyle(Color.finamiWarning)
    }
  }
  // Everything that looks like this payment now. A saved operation does not look like itself.
  private var similarPayments: Set<FinamiSimilarRecord> {
    guard let payment = selectedPayment else { return [] }
    var found = Set<FinamiSimilarRecord>()
    if !savedOperation {
      let operations = s.paymentLookup.matches(account: o.account, currency: payment.currency, amount: nativeAmount ?? payment.amount, date: o.date, used: false)
      found.formUnion(operations.map { FinamiSimilarRecord($0) })
    }
    if let countedOperation { found.insert(FinamiSimilarRecord(countedOperation)) }
    if payment.subscription, let amount = nativeAmount {
      // A payment only marked as paid is answered by the question below (same or different), not by this switch,
      // as in the payment sheet and in finamiConfirmPayment (ChatGPT, 16.12).
      let asked = finamiAskedMarkedRecords(subscription: payment.id, currency: payment.currency, amount: amount, date: o.date, in: s.db)
      let records = s.paymentLookup.recent(paymentID: payment.id, currency: payment.currency, amount: amount, date: o.date, days: payment.repeatDays)
      found.formUnion(records.filter { !asked.contains($0.id) }.map { FinamiSimilarRecord($0) })
    }
    return found
  }
  // It switches itself off when something new and similar appears.
  private var separatePayment: Binding<Bool> {
    Binding(get: { !similarPayments.isEmpty && similarPayments.isSubset(of: acceptedSimilar) },
            set: { value in acceptedSimilar = value ? similarPayments : [] })
  }
  // Payments of the chosen subscription that were written by hand and can be this operation.
  @State private var unlinkedAnswer: FinamiUnlinkedAnswer?
  private var unlinkedPayments: [SubscriptionPayment] {
    guard linkedRecord == nil, let payment = selectedPayment, payment.subscription, let amount = nativeAmount, amount == payment.amount else { return [] }
    return finamiUnlinkedPayments(subscription: payment.id, currency: payment.currency, amount: amount, date: o.date, in: s.db)
  }
  private var unlinkedSettled: Bool {
    let found = unlinkedPayments
    return found.isEmpty || unlinkedAnswer?.settles(found) == true
  }
  @ViewBuilder private func unlinkedQuestion(_ payment: FinamiPayment) -> some View {
    let found = unlinkedPayments
    if !found.isEmpty {
      FinamiUnlinkedQuestion(found: found, amount: s.privacyPolicy.masksAggregates || s.paymentMasked(payment.id) ? "••••" : s.visibleMoney(payment.amount, payment.currency),
                             next: payment.date, after: FinamiUnlinkedText.after(payment), answer: $unlinkedAnswer)
    }
  }
  private var paymentSelectionValid: Bool {
    linkedPaymentID.isEmpty || (editorChoice != .withdrawal && linkedRecord == nil && finamiPaymentDebitKind(o.kind) && selectedPayment.map { p in if let amount=nativeAmount { return amount > 0 && (p.kind == "Розстрочка" ? amount <= (p.remaining ?? 0) : amount == p.amount) };return false } == true && o.date <= Date() && similarPayments.isSubset(of: acceptedSimilar))
  }
  private let preserveAccount: Bool
  private let categoryNavigation: Bool
  @State private var conflicts: FinamiEditConflictGuard<Operation>
  init(_ edit: FinamiEdit<Operation>, preserveAccount: Bool = false, categoryNavigation: Bool = false) {
    let original = edit.record
    self.preserveAccount = preserveAccount
    self.categoryNavigation = categoryNavigation
    _conflicts = State(initialValue: FinamiEditConflictGuard(edit))
    _o = State(initialValue: original)
    bankIncoming = (original.sourceBank != nil || original.captureSource != nil || original.scanFingerprint != nil) && original.kind != .transfer ? original.kind.incoming : nil
    _tagsText = State(initialValue: (original.tags ?? []).joined(separator:", "))
    let input = original.entryCurrency == "USD" ? (original.originalAmount ?? original.sourceMinor ?? original.amount) : original.amount
    _amount = State(initialValue: input == 0 ? "" : amountText(input))
    _entryCurrency = State(initialValue: original.entryCurrency ?? "UAH")
    _rate = State(initialValue: original.exchangeRate ?? "")
    _entryFee = State(initialValue: original.entryFee.map(amountText) ?? "")
    _exactReceived = State(initialValue: original.entryCurrency == "USD" && original.kind == .transfer && original.destinationMinor != nil ? amountText(original.destinationMinor ?? 0) : ((original.kind == .income || original.kind == .receipt) && original.entryCurrency == "USD" && original.originalCurrency == "USD" ? amountText(original.amount):""))
  }
  var categories: [String] { if o.kind == .receipt { return Array(Set(s.db.availableReceiptCategories + [o.category])).sorted() }; let list = o.kind == .income ? s.db.incomeCategories : s.db.expenseCategories; let hidden = o.kind == .income ? (s.db.hiddenIncomeCategories ?? []) : (s.db.hiddenExpenseCategories ?? []); let available = list.filter { !hidden.contains($0) || $0 == o.category }; return Array(Set(available + ["Без категорії",o.category])).sorted() }
  private var editorChoice: FinamiOperationChoice { .current(o.kind, withdrawal: o.cashWithdrawal == true) }
  private var cashAccounts: [Account] { s.db.accounts.filter { ($0.id == cash || $0.accountType == "cash") && $0.id != o.account } }
  private var choiceBinding: Binding<FinamiOperationChoice> {
    Binding(get: { editorChoice }, set: { choice in
      guard choice != editorChoice else { return }
      let previous = o.kind
      let next = choice.ledgerKind(bankIncoming: bankIncoming, existing: previous)
      o.kind = next
      if next != previous {
        if previous == .receipt { o.refundOriginalID = nil; o.receiptExpenseCategory = nil }
        o.receiptTreatment = next == .receipt ? .pending : nil
      }
      o.cashWithdrawal = choice == .withdrawal ? true : nil
      if choice == .withdrawal && next == .transfer { o.destination = cashAccounts.first(where: { $0.code == sourceCode })?.id ?? cashAccounts.first?.id ?? "" }
      if next != .transfer { o.destination = "" }
      if next != previous {
        o.category = FinamiCategoryCore.categoryAfterTypeChange(o.category, from: previous, to: next, database: s.db, note: o.note)
        selectedLearningCategory = nil
      }
      if next == .transfer { entryCurrency = sourceCode }
      linkedPaymentID = ""; acceptedSimilar = []
    })
  }
  private var allowedChoices: [FinamiOperationChoice] {
    let choices = FinamiOperationChoice.options(bankIncoming: bankIncoming, current: editorChoice)
    // Do not repurpose a matched two-bank transfer as a cash withdrawal.
    return choices.filter { $0 != .withdrawal || o.destinationBankKey == nil || editorChoice == .withdrawal }
  }
  var sourceCode:String { s.db.accounts.first(where:{$0.id==o.account})?.code ?? "UAH" }
  var destinationCode:String { s.db.accounts.first(where:{$0.id==o.destination})?.code ?? "UAH" }
  private var supportsExactUAH:Bool {o.sourceBank == nil && ((o.kind == .transfer && !o.destination.isEmpty && sourceCode == "USD" && destinationCode == "UAH") || ((o.kind == .income || o.kind == .receipt) && sourceCode == "UAH" && entryCurrency == "USD"))}
  // Money received in dollars can lose a fee on the way.
  private var supportsFee: Bool { o.sourceBank == nil && entryCurrency == "USD" && (o.kind == .income || o.kind == .receipt) }
  private var feeMinor: Int64? { !supportsFee || entryFee.trimmingCharacters(in: .whitespaces).isEmpty ? 0 : bankMinor(entryFee) }
  private var netEntry: Int64? {
    guard let n = bankMinor(amount) else { return nil }
    guard supportsFee else { return n }
    guard let fee = feeMinor, fee >= 0, n > fee else { return nil }
    return n - fee
  }
  private var exactMode:Bool {supportsExactUAH && !exactReceived.isEmpty}
  var requiresRate:Bool { entryCurrency == "USD" || (o.kind == .transfer && destinationCode == "USD") }
  var usedRate:Decimal? {if exactMode,let n=netEntry,n>0,let actual=bankMinor(exactReceived),actual>0{return Decimal(actual)/Decimal(n)};return fxRate(rate)}
  var converted:Int64? {
    guard let n=netEntry, n>0 else{return nil}
    if exactMode {guard let actual=bankMinor(exactReceived),actual>0 else{return nil};return actual}
    if entryCurrency == "USD" {guard let r=usedRate else{return nil};return fxMinor(n,rate:r)}
    return n
  }
  var received:Int64? {
    guard let uah=converted else{return nil}
    if destinationCode == "USD" {if sourceCode == "USD" {return bankMinor(amount)};guard let r=usedRate else{return nil};return fxMinor(uah,rate:r,divide:true)}
    return uah
  }
  private var compensationDraft: Operation {
    var draft = o; draft.amount = converted ?? 0; draft.sourceMinor = nativeAmount; draft.entryCurrency = entryCurrency
    return draft
  }
  private var compensationChoices: [Operation] {
    guard o.kind == .receipt, o.receiptTreatment == .reimbursement else { return [] }
    return finamiCompensationChoices(compensationDraft, operations: s.db.operations, accounts: s.db.accounts)
  }
  private var compensationValid: Bool {
    o.kind != .receipt || o.receiptTreatment != .reimbursement || compensationChoices.contains { $0.id == o.refundOriginalID }
  }
  private func setTreatment(_ treatment: FinamiReceiptTreatment) {
    o.receiptTreatment = treatment
    if treatment != .reimbursement { o.refundOriginalID = nil; o.receiptExpenseCategory = nil }
  }
  var valid: Bool {
    guard unlinkedSettled, markedSettled else { return false }
    return compensationValid && paymentSelectionValid && (converted ?? 0)>0 && s.db.accounts.contains { $0.id == o.account } && (!requiresRate || usedRate.map{fxRate(finamiFXRateText($0)) != nil} == true)
      && (sourceCode != "USD" || entryCurrency == "USD")
      && (editorChoice != .withdrawal || o.kind != .transfer || cashAccounts.contains { $0.id == o.destination })
      && (o.kind != .transfer || (o.account != o.destination && s.db.accounts.contains { $0.id == o.destination } && (received ?? 0)>0 && entryCurrency == sourceCode))
  }
  private var editorStyle: String {
    if let choice = s.db.preferences?.designStyle(for: "editor") { return choice }
    return FinamiDesign(rawValue: s.db.preferences?.design ?? "")?.isStudio == true ? "bankingPro" : "original"
  }
  private func rememberAccount() { if s.db.preferences?.designEditorLastAccountEnabled == true && o.sourceBank == nil { s.changeAppearance { $0.designEditorLastAccount = o.account } } }
  private func selectCategory(_ category: String) {
    o.category = category; selectedLearningCategory = category
    if o.kind == .receipt && o.receiptTreatment != .reimbursement { setTreatment(FinamiReceiptTreatment.suggestion(category)) }
  }
  private func saveOperation(separate: Set<FinamiSimilarRecord> = []) {
            guard !savingOperation else { return }
            if self.o.groupedBankParts != nil { saveGroupedNote(); return }
            guard let n=converted, let entered=bankMinor(amount), valid else {return}
            // Only this copy changes. After a failed save, the editor still has what the user entered.
            var o = self.o
            o.amount=n
            if o.sourceBank != nil {o.classificationReviewed=true}
            if !o.kind.isReportCategory {o.category="Без категорії"}
            if o.kind != .receipt { o.receiptTreatment = nil; o.receiptExpenseCategory = nil }
            o.split = o.splitSettled
            o.sourceMinor=sourceCode == "USD" ? netEntry ?? entered : n
            o.destinationMinor=o.kind == .transfer ? received : nil
            o.entryCurrency=entryCurrency
            o.exchangeRate=requiresRate ? (exactMode ? usedRate.map{finamiFXRateText($0)}:rate) : nil
            o.entryFee=supportsFee ? feeMinor.flatMap { $0 > 0 ? $0 : nil } : nil
            if o.sourceBank == nil {o.originalAmount=entered;o.originalCurrency=entryCurrency}
            let operation = o
            let shouldLearn = learnRule && selectedLearningCategory == operation.category && operation.category != "Без категорії" && (operation.kind == .expense || operation.kind == .income || operation.kind == .receipt) && !operation.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            // The amounts above are calculated for exactly these currencies.
            var currencies = [operation.account: sourceCode]
            if operation.kind == .transfer { currencies[operation.destination] = destinationCode }
            let command: FinamiCommand
            if linkedPaymentID.isEmpty && conflicts.opened == nil && operation.kind == .expense {
              let matches = s.captureIndex.manualMatches(operation)
              if !matches.isEmpty && (reviewedDraft != operation || !matches.allSatisfy({ separate.contains(FinamiSimilarRecord($0)) })) {
                matchingExpenses = matches
                reviewedDraft = operation
                reviewExpense = true
                return
              }
              command = .saveManualExpense(operation, currency: sourceCode, learn: shouldLearn, separate: separate)
            } else if linkedPaymentID.isEmpty {
              command = .saveOperation(operation, currencies: currencies, learn: shouldLearn, conflicts)
            } else {
              guard let payment = selectedPayment else { return }
              let request = FinamiPaymentRequest(payment: payment, mode: .newOperation, paidDate: operation.date, accountID: operation.account,
                                                 kind: operation.kind, amount: operation.sourceMinor ?? operation.amount,
                                                 separate: acceptedSimilar, unlinked: unlinkedPayments.isEmpty ? nil : unlinkedAnswer, draft: operation, learnCategory: shouldLearn,
                                                 marked: markedAnswer)
              command = .linkPayment(request, currencies: currencies, conflicts)
            }
            savingOperation = s.perform(command) { saved in
              savingOperation = false
              if saved { rememberAccount(); s.dropDraft(operation.id); dismiss() }
            }
  }
  // Only the note and the tags of a grouped transfer can be changed.
  private func saveGroupedNote() {
    guard var grouped = conflicts.opened else { s.error = FinamiEditConflict.removed.localizedDescription; return }
    grouped.note = o.note
    grouped.tags = o.tags
    savingOperation = s.perform(.saveOperation(grouped, currencies: [:], learn: false, conflicts)) { saved in
      savingOperation = false
      if saved { dismiss() }
    }
  }
  private func removeOperation() {
    guard !financialLocked else { return }
    guard !savingOperation else { return }
    savingOperation = s.removeOperation(o, conflicts) { removed in
      savingOperation = false
      if removed { dismiss() }
    }
  }
  @ViewBuilder private var editorHeaderFields: some View {
    if editorStyle != "original" {
      VStack(alignment: .leading, spacing: 8) {
        Text(o.displayKindTitle).font(.caption).foregroundStyle(.secondary)
        Button {
          padDraft = (editorMasked || s.operationAmountsMasked(o)) ? "" : amount
          numberPad = true
        } label: {
          HStack {
            Text((editorMasked || s.operationAmountsMasked(o)) ? "••••" : amount.isEmpty ? "0" : amount)
              .font(.largeTitle.bold()).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
            Text(entryCurrency).font(.headline).foregroundStyle(.secondary)
            if !financialLocked { Image(systemName: "number.square").foregroundStyle(Color.accentColor) }
          }.frame(minHeight: 48)
        }.buttonStyle(.plain).disabled(financialLocked).accessibilityIdentifier("qa.editor.amount.pad")
        if editorStyle == "bankingPro" { Label(s.accountName(o.account), systemImage: "wallet.pass") }
        if editorStyle == "smartEntry" { Label("Категорія: " + s.smartCategory(o.note, kind: o.kind), systemImage: "sparkles").font(.caption) }
      }.frame(maxWidth: .infinity, alignment: editorStyle == "minimal" ? .leading : .center).padding(8)
    }
    FinamiOperationSelection(title: "Тип", identifier: "qa.editor.kind", groups: [FinamiSelectionGroup(id: "types", title: "", options: allowedChoices.map { FinamiSelectionOption(id: $0, title: $0.title, icon: $0.selectionIcon, tint: $0.selectionTint) })], selection: choiceBinding).disabled(financialLocked)
    editorTypeNotes
  }
  @ViewBuilder private var editorTypeNotes: some View {
    if editorChoice == .legacy { Text("Збережений тип: " + o.kind.title + ". Облік не зміниться, якщо залишити цей тип.").font(.caption).foregroundStyle(.secondary) }
    if editorChoice == .income { Text("Зарплата, кешбек та інші надходження — категорії одного типу «Дохід».").font(.caption).foregroundStyle(.secondary) }
    if editorChoice == .withdrawal && o.kind == .movementOut { Text("Банківське списання позначено як зняття готівки. Готівковий рахунок автоматично не поповнюється, щоб не дублювати рух коштів.").font(.caption).foregroundStyle(.secondary) }
    if editorChoice == .withdrawal && o.kind == .transfer && cashAccounts.isEmpty { Text("Спочатку додай готівковий рахунок.").font(.caption).foregroundStyle(Color.finamiWarning) }
    if o.kind.needsReview { Text("Не входить у доходи чи витрати до уточнення. Баланс враховує рух коштів.").font(.caption) }
  }
  @ViewBuilder private var editorAmountFields: some View {
    if editorStyle == "original" {
      if editorMasked || s.operationAmountsMasked(o) {
        // Hidden amounts: the saved sum never sits in a text field. A new one is typed on the pad, as in the other styles.
        Button { padDraft = ""; numberPad = true } label: { LabeledContent("Сума, \(entryCurrency)", value: "••••") }
          .disabled(financialLocked).accessibilityLabel("Сума, \(entryCurrency): прихована").accessibilityIdentifier("qa.editor.amount.hidden")
      } else {
        FinamiField("Сума, \(entryCurrency)", text: $amount, keyboard: .decimalPad).disabled(financialLocked)
      }
    // With hidden amounts the keys would add to a sum nobody can see, so the pad above takes them instead.
    if !financialLocked && !(editorMasked || s.operationAmountsMasked(o)) && s.db.preferences?.designEditorKeyboard == true { FinamiDesignKeyboard(amount: $amount, haptics: s.db.preferences?.designEditorHaptics != false) }
    }
    if !financialLocked && !savedOperation && editorStyle == "quickEntry" && sourceCode == "UAH", let recent = repeatCandidate {
      Button("Повторити останню ручну операцію") { amount = amountText(recent.amount); entryCurrency = "UAH"; if categories.contains(recent.category) { o.category = recent.category }; o.note = recent.note; tagsText = (recent.tags ?? []).joined(separator: ", "); linkedPaymentID = "" }.font(.caption)
    }
    if !financialLocked && editorStyle != "original" {
      Button("Калькулятор суми") { calculatorInput = ""; calculator = true }.font(.caption)
    }
  }
  @ViewBuilder private var editorRateFields: some View {
    if requiresRate {
      if exactMode {
        if let result = usedRate, !s.operationAmountsMasked(o) {
          LabeledContent("Фактичний курс UAH за 1 USD", value: finamiFXRateText(result))
        }
        Text("Курс розраховується із суми зарахування. Очисть її, щоб ввести курс вручну.").font(.caption).foregroundStyle(.secondary)
      } else {
        FinamiField("Курс UAH за 1 USD", text: $rate, keyboard: .decimalPad).disabled(financialLocked)
      }
      if supportsFee {
        FinamiField("Комісія, USD (необов’язково)", text: $entryFee, keyboard: .decimalPad, hidden: savedOperation && (editorMasked || s.operationAmountsMasked(o))).disabled(financialLocked)
        if netEntry == nil && !amount.isEmpty { Text("Комісія має бути меншою за суму.").font(.caption).foregroundStyle(Color.finamiWarning) }
      }
      if let n = converted { LabeledContent("Сума у гривнях", value: s.operationAmountsMasked(o) ? "••••" : money(n)) }
    }
    if supportsExactUAH && (o.kind == .income || o.kind == .receipt) {FinamiField("Фактично отримано UAH (необов’язково)",text:$exactReceived,keyboard:.decimalPad, hidden: savedOperation && (editorMasked || s.operationAmountsMasked(o))).disabled(financialLocked)}
  }
  @ViewBuilder private var editorAccountFields: some View {
    if editorStyle == "quickEntry" || editorStyle == "bankingPro" {
      ScrollView(.horizontal, showsIndicators: false) { HStack { ForEach(s.db.accounts.filter { o.sourceBank == nil || $0.code == "UAH" }) { account in
        Button { o.account = account.id } label: { Label(account.name, systemImage: o.account == account.id ? "checkmark.circle.fill" : "wallet.pass").font(.caption).padding(10).frame(minHeight: 44).background(Color.accentColor.opacity(o.account == account.id ? 0.18 : 0.05), in: RoundedRectangle(cornerRadius: 10)) }.buttonStyle(.plain).disabled(financialLocked)
      } } }
    }
    if o.kind != .transfer && sourceCode == "UAH" && o.sourceBank == nil {
      FinamiOperationSelection(title: "Валюта введення", identifier: "qa.editor.currency", groups: [FinamiSelectionGroup(id: "currencies", title: "", options: [FinamiSelectionOption(id: "UAH", title: "Гривня", detail: "UAH", icon: "hryvniasign.circle"), FinamiSelectionOption(id: "USD", title: "Долар", detail: "USD", icon: "dollarsign.circle")])], selection: $entryCurrency).disabled(financialLocked)
    }
    editorRateFields
    if editorStyle == "original" {
      DatePicker("Дата і час", selection: $o.date, displayedComponents: [.date,.hourAndMinute]).disabled(financialLocked)
    } else {
      FinamiOperationDateField(date: $o.date).disabled(financialLocked)
    }
    FinamiOperationAccountPicker(title: "Рахунок", identifier: "qa.editor.account", accounts: s.db.accounts.filter { o.sourceBank == nil || $0.code == "UAH" }, selection: $o.account).disabled(financialLocked)
  }
  private func recentCategories(_ allowed: Set<String>) -> [String] {
    var seen = Set<String>()
    let rows = s.db.operations.suffix(150).filter { $0.kind == o.kind && allowed.contains($0.category) }
    return rows.sorted { $0.date > $1.date }.compactMap { seen.insert($0.category).inserted ? $0.category : nil }
  }
  /// The rule for this shop is saved together with the operation. It is said here, where it can be refused.
  @ViewBuilder private var learnedNote: some View {
    let shop = o.note.trimmingCharacters(in: .whitespacesAndNewlines)
    if selectedLearningCategory == o.category, o.category != "Без категорії", [.expense, .income, .receipt].contains(o.kind), !shop.isEmpty {
      HStack {
        Text(learnRule ? "Finami запам’ятає цю категорію для «\(shop)»." : "Для «\(shop)» нічого не буде запам’ятано.").font(.caption).foregroundStyle(.secondary)
        Spacer(minLength: 8)
        Button(learnRule ? "Не запам’ятовувати" : "Запам’ятати") { learnRule.toggle() }.font(.caption).buttonStyle(.borderless).frame(minHeight: 44)
      }.accessibilityIdentifier("qa.editor.learned")
    }
  }
  @ViewBuilder private var editorReceivedFields: some View {
      if supportsExactUAH {
        FinamiField("Фактично отримано UAH (необов’язково)",text:$exactReceived,keyboard:.decimalPad, hidden: savedOperation && (editorMasked || s.operationAmountsMasked(o))).disabled(financialLocked)
      }
      if let n=received, !o.destination.isEmpty { LabeledContent("Зарахувати",value:s.operationAmountsMasked(o) ? "••••" : currencyMoney(n,destinationCode)) }
  }
  @ViewBuilder private var editorCategoryPicker: some View {
      if o.kind == .expense || o.kind == .refund {
        FinamiGroupedCategoryPicker(categories: categories, parents: s.db.categoryParents ?? [:], selection: o.category, choose: selectCategory, kind: o.kind, navigate: categoryNavigation)
      } else {
        FinamiOperationSelection(title: "Категорія", identifier: "qa.editor.category", groups: [FinamiSelectionGroup(id: "categories", title: "", options: categories.map { FinamiSelectionOption(id: $0, title: $0, icon: finamiCategoryDisplayIcon($0, kind: o.kind)) })], selection: Binding(get: { o.category }, set: { selectCategory($0) }), searchable: true, navigate: categoryNavigation, compactGrid: true)
      }
  }
  /// The operation as it would be saved now, only to show its parts.
  private var splitPreview: Operation { var next = o; next.amount = converted ?? o.amount; return next }
  /// The parts of «Розділити» follow the typed sum. When they no longer fit, it is said before the purchase becomes whole.
  @ViewBuilder private var splitNote: some View {
    if o.kind == .expense, o.split?.isEmpty == false {
      let shown = splitPreview, hidden = editorMasked || s.operationAmountsMasked(o)
      VStack(alignment: .leading, spacing: 4) {
        if shown.splitSettled == nil {
          Text("Частини більше не підходять до суми чи категорії. Після збереження операція буде цілою.").font(.caption).foregroundStyle(Color.finamiWarning)
        } else {
          Text("Розділено: " + shown.categoryText(hidden ? nil : { s.visibleMoney($0) })).font(.caption).foregroundStyle(.secondary)
        }
        Button("Не розділяти") { o.split = nil }.font(.caption).buttonStyle(.borderless).frame(minHeight: 44).disabled(financialLocked)
      }.accessibilityIdentifier("qa.editor.split")
    }
  }
  /// «Часто» (mock-up 13): the two other accounts used most. Only names, so a hidden sum is not shown.
  @ViewBuilder private var frequentAccounts: some View {
    let rows = financialLocked ? [] : finamiFrequentAccounts(selected: o.account, operations: s.db.operations, accounts: lookAccounts)
    if !rows.isEmpty {
      HStack(spacing: 8) {
        Text("Часто:").font(.footnote).foregroundStyle(.secondary)
        ForEach(rows) { account in
          Button { o.account = account.id } label: { Text(account.name).lineLimit(1).minimumScaleFactor(0.75) }.buttonStyle(FinamiLookButtonStyle())
            .accessibilityLabel("Рахунок: " + account.name).accessibilityIdentifier("qa.editor.frequent." + account.id)
        }
      }
    }
  }
  private var favoriteButton: some View {
    Button((s.db.preferences?.designEditorFavorites ?? []).contains(o.category) ? "Прибрати з обраних" : "Додати категорію в обрані") { s.changeAppearance { p in var list = Set(p.designEditorFavorites ?? []); if list.contains(o.category) { list.remove(o.category) } else { list.insert(o.category) }; p.designEditorFavorites = list.sorted() } }.font(.caption)
  }
  @ViewBuilder private var editorCategoryFields: some View {
    if o.kind == .transfer {
      FinamiOperationAccountPicker(title: editorChoice == .withdrawal ? "Готівковий рахунок" : "Куди", identifier: "qa.editor.destination", accounts: editorChoice == .withdrawal ? cashAccounts : s.db.accounts.filter { $0.id != o.account }, selection: $o.destination, allowEmpty: true).disabled(financialLocked)
      editorReceivedFields
    } else if o.kind.isReportCategory {
      editorCategoryPicker
      splitNote
      learnedNote
      if editorStyle != "original" && editorStyle != "minimal" {
        let allowed = Set(categories)
        let favorites = (s.db.preferences?.designEditorFavorites ?? []).filter { allowed.contains($0) }
        let recent = recentCategories(allowed)
        ScrollView(.horizontal, showsIndicators: false) { HStack {
          ForEach(Array((favorites + recent.filter { !favorites.contains($0) }).prefix(10)), id: \.self) { category in
            Button { selectCategory(category) } label: { Label(category, systemImage: favorites.contains(category) ? "star.fill" : "clock").font(.caption).padding(8).frame(minHeight:44).background(Color.accentColor.opacity(o.category == category ? 0.18 : 0.05),in: RoundedRectangle(cornerRadius: 8)) }.buttonStyle(.plain)
          }
        } }
        favoriteButton
      }
    }
  }
  private var visibleCompensations: [Operation] {
    let selectedID = o.refundOriginalID
    let query = compensationSearch
    let matches = compensationChoices.filter { operation in
      if operation.id == selectedID || query.isEmpty { return true }
      return operation.note.localizedCaseInsensitiveContains(query) || operation.category.localizedCaseInsensitiveContains(query)
    }
    return Array(matches.prefix(100))
  }
  private var receiptTreatmentBinding: Binding<FinamiReceiptTreatment> {
    Binding(get: { o.receiptTreatment ?? .pending }, set: { setTreatment($0) })
  }
  private var compensationSelection: Binding<String> {
    Binding(get: { o.refundOriginalID ?? "" }, set: { value in
      o.refundOriginalID = value.isEmpty ? nil : value
      o.receiptExpenseCategory = compensationChoices.first { $0.id == value }.map { finamiRefundPart($0, amount: converted ?? 0) }
    })
  }
  private func compensationTitle(_ original: Operation) -> String {
    let dateText = original.date.formatted(FinamiDateText.day)
    let amountText = s.operationAmountsMasked(original) ? "••••" : s.visibleMoney(original.amount)
    return [dateText, original.category, amountText].joined(separator: " · ")
  }
  private var compensationPicker: some View {
    let visible = visibleCompensations
    return Picker("Початкова витрата", selection: compensationSelection) {
      Text("Обрати").tag("")
      ForEach(visible) { original in
        Text(compensationTitle(original)).tag(original.id)
      }
      if let id = o.refundOriginalID, !visible.contains(where: { $0.id == id }) {
        Text("Раніше вибрана витрата").tag(id)
      }
    }
  }
  @ViewBuilder private var editorReceiptFields: some View {
    if o.kind == .receipt {
      Section("Облік зарахування") {
        FinamiOperationSelection(title: "У звітах", identifier: "qa.receipt.treatment", groups: [FinamiSelectionGroup(id: "treatments", title: "", options: FinamiReceiptTreatment.allCases.map { FinamiSelectionOption(id: $0, title: $0.title, icon: "chart.bar") })], selection: receiptTreatmentBinding).disabled(financialLocked)
        if o.receiptTreatment == .reimbursement {
          TextField("Пошук початкової витрати", text: $compensationSearch)
          compensationPicker
          if let original = s.db.operations.first(where: { $0.id == o.refundOriginalID }), !original.splitParts.isEmpty {
            Picker("За яку частину покупки", selection: Binding(get: { o.receiptExpenseCategory ?? original.category }, set: { o.receiptExpenseCategory = $0 })) {
              ForEach(original.shares, id: \.category) { Text($0.category).tag($0.category) }
            }.accessibilityIdentifier("qa.receipt.part")
          }
          if !compensationValid { Text("Обери витрату UAH, яка ще не була компенсована повністю.").font(.caption).foregroundStyle(Color.finamiWarning) }
        }
        Text("Баланс рахунку збільшується завжди. Компенсація зменшує витрати початкової категорії. Позики не створюють договір автоматично.").font(.caption).foregroundStyle(.secondary)
      }
    }
  }
  @ViewBuilder private var editorPaymentFields: some View {
    if let parts=o.groupedBankParts {
      Section("Звірені надходження") {Text("\(parts.count) банківських рядків. Для зміни суми або рахунку спочатку скасуй групову звірку.").font(.caption);ForEach(Array(parts.enumerated()),id:\.offset){_,part in LabeledContent(part.date.formatted(FinamiDateText.dayTime),value:s.operationAmountsMasked(o) ? "••••" : s.visibleMoney(part.amount))}}
    } else if let record = linkedRecord {
      Section("Пов’язаний платіж") {
        LabeledContent("Оплачено", value: s.db.obligations.first(where: { $0.id == record.paymentID })?.name ?? s.db.subscriptions?.first(where: { $0.id == record.paymentID })?.name ?? "Платіж з історії").accessibilityIdentifier("qa.operation.linked")
        LabeledContent("Дата оплати",value:record.paidDate.formatted(FinamiDateText.day))
        if o.kind == .expense, s.db.subscriptions?.contains(where:{$0.id == record.paymentID}) == true,
           o.category != "📺 Підписки", categories.contains("📺 Підписки") {
          Button("Встановити категорію «Підписки»") { o.category = "📺 Підписки"; selectedLearningCategory = nil }
            .accessibilityIdentifier("qa.operation.subscriptionCategory")
          Text("Збережи категорію без повторної оплати.").font(.caption).foregroundStyle(.secondary)
        }
        Text("Ця операція вже оновила графік. Фінансові поля та видалення захищені від випадкової зміни; примітку й категорію можна редагувати. Щоб виправити решту або видалити операцію, відв’яжи її від оплати.").font(.caption)
        FinamiPaidRecordActions(record: record, saving: $savingOperation, inOperation: true)
      }
    } else if editorChoice != .withdrawal && finamiPaymentDebitKind(o.kind) {
      Section("Пов’язати з платежем") {
        let choices = paymentChoices
        let paymentOptions = [FinamiSelectionOption(id: "", title: "Не пов’язувати", icon: "link.badge.plus")] + choices.map { p in
          FinamiSelectionOption(id: p.id, title: p.name, detail: p.kind, icon: p.subscription ? "repeat" : "creditcard", amount: s.privacyPolicy.masksAggregates ? "••••" : s.visibleMoney(p.amount, p.currency))
        }
        FinamiOperationSelection(title: "Розстрочка, кредит або підписка", identifier: "qa.operation.payment", groups: [FinamiSelectionGroup(id: "payments", title: "", options: paymentOptions)], selection: $linkedPaymentID, searchable: true)
        
        if choices.isEmpty { Text("Немає активних платежів у валюті цього рахунку.").font(.caption) }
        if let payment = selectedPayment {
          Button("Підставити суму платежу") { amount = amountText(payment.amount); entryCurrency = sourceCode }.disabled(o.sourceBank != nil)
          if nativeAmount != payment.amount { Text(payment.kind == "Розстрочка" ? "Часткова або дострокова оплата: перевір графік банку." : "Сума має дорівнювати плановому платежу.").font(.caption).foregroundStyle(Color.finamiWarning) }
          markedQuestion(payment)
          similarQuestion
          unlinkedQuestion(payment)
          Text(sameAsMarked ? "Збереження додасть списання до позначеної оплати. Борг і дата не зміняться." : "Збереження оновить рахунок, залишок договору, наступну дату та нагадування одним записом.").font(.caption)
          if o.kind == .transfer { Text("Прив’язуй переказ лише якщо це фактична оплата договору, а не звичайне поповнення кредитної картки.").font(.caption).foregroundStyle(Color.finamiWarning) }
        }
      }
    }
  }
  @ViewBuilder private var editorMetadataFields: some View {
    TextField("Теги через кому", text:$tagsText).onChange(of:tagsText) { value in o.tags=finamiCleanTags(value) }
    if !(o.tags ?? []).isEmpty {Text((o.tags ?? []).map{"#"+$0}.joined(separator:"  ")).font(.caption).foregroundStyle(.secondary)}
    if let bank = o.sourceBank { LabeledContent("Джерело", value: bank) }
    if let suffix=o.creditContractSuffix {LabeledContent("Договір",value:"••"+suffix)}
    if o.bankPostingKnown == true {LabeledContent("Дата постінгу",value:o.bankPostingDate?.formatted(FinamiDateText.day) ?? "Невідомо — звірити з банком")}
    if let description = o.destinationBankNote { LabeledContent("Опис другої сторони",value:description) }
    LabeledContent("Джерело запису", value: o.sourceLabel)
    if let matches = o.matchedCaptureSources, !matches.isEmpty {
      LabeledContent("Пов’язані сповіщення", value: String(matches.count))
      Text(Set(matches.values.map { $0 == "Apple Pay" ? "Apple Pay" : "Сповіщення банку" }).sorted().joined(separator: " · "))
        .font(.caption).foregroundStyle(.secondary)
    }
  }
  @ViewBuilder private var editorAttachmentFields: some View {
    if let imageID = o.scanImageID { NavigationLink("Вкладений скриншот") { FinamiScanAttachment(imageID: imageID) } }
    if let n = o.originalAmount, let c = o.originalCurrency { LabeledContent("Оригінальна сума", value: s.operationAmountsMasked(o) ? "••••" : s.visibleMoney(n,c)) }
    if let fee = o.bankFee, fee > 0 { LabeledContent("Комісія у виписці", value: s.operationAmountsMasked(o) ? "••••" : s.visibleMoney(fee)) }
    if o.kind == .expense || o.kind == .income || o.kind == .receipt {
      Toggle("Запам’ятати категорію для цього продавця", isOn: $learnRule)
    }
  }
  @ViewBuilder private var editorExtraFields: some View {
    editorNoteField
    editorDetailFields
  }
  private var editorNoteField: some View { TextField("Магазин / примітка", text: $o.note) }
  @ViewBuilder private var editorDetailFields: some View {
    DisclosureGroup("Додаткові параметри", isExpanded: $extraExpanded) {
      editorMetadataFields
      editorAttachmentFields
    }
    if savedOperation && !financialLocked {
      Button("Видалити операцію", role: .destructive) { confirm = true }
    }
  }
  private var newLook: Bool { FinamiDesign(rawValue: s.db.preferences?.design ?? "")?.isLook == true }
  @ViewBuilder private var editorForm: some View {
    if newLook { lookForm } else {
    FinamiForm {
      editorHeaderFields
      editorAmountFields
      editorAccountFields
      editorCategoryFields
      editorReceiptFields
      editorPaymentFields
      editorExtraFields
    }
    }
  }
  // The new look (mock-ups 10–14): the type, one big sum, tiles or two accounts, then the usual rows. The fields, their
  // rules and saving are the same ones as above.
  private var lookForm: some View {
    FinamiForm {
      Section {
        lookAmount
        editorTypeNotes
        if o.kind == .transfer {
          lookTransfer
        } else {
          if o.kind.isReportCategory { lookCategories }
          FinamiOperationAccountPicker(title: "Рахунок", identifier: "qa.editor.account", accounts: lookAccounts, selection: $o.account, card: true).disabled(financialLocked)
          frequentAccounts
        }
      }.listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
      if requiresRate || supportsExactUAH {
        Section {
          editorRateFields
          if o.kind == .transfer { editorReceivedFields }
        }
      }
      Section {
        FinamiOperationDateField(date: $o.date, short: true).disabled(financialLocked)
        editorNoteField
      }
      editorReceiptFields
      editorPaymentFields
      Section {
        editorDetailFields
        if o.kind.isReportCategory, o.category != "Без категорії" { favoriteButton }
      }
    }
  }
  private var lookAccounts: [Account] { s.db.accounts.filter { o.sourceBank == nil || $0.code == "UAH" } }
  private var lookAmount: some View {
    let hidden = editorMasked || s.operationAmountsMasked(o)
    return FinamiLookAmount(text: amount, hidden: hidden, currency: $entryCurrency,
                            canChooseCurrency: o.kind != .transfer && sourceCode == "UAH" && o.sourceBank == nil, locked: financialLocked,
                            openPad: { padDraft = hidden ? "" : amount; numberPad = true }, openCalculator: { calculatorInput = ""; calculator = true }) {
      FinamiLookTypePicker(allowed: allowedChoices, selection: choiceBinding).disabled(financialLocked)
    }
  }
  @ViewBuilder private var lookCategories: some View {
    let allowed = Set(categories)
    let favorites = (s.db.preferences?.designEditorFavorites ?? []).filter { allowed.contains($0) }
    FinamiLookCategoryGrid(categories: finamiQuickCategories(selected: o.category, favorites: favorites, recent: recentCategories(allowed), all: categories),
                           kind: o.kind, selection: o.category, choose: selectCategory)
    editorCategoryPicker
    splitNote
    learnedNote
  }
  private var lookTransfer: some View {
    let targets = editorChoice == .withdrawal ? cashAccounts : s.db.accounts.filter { $0.id != o.account }
    let canSwap = !financialLocked && o.sourceBank == nil && editorChoice == .transfer && s.db.accounts.contains { $0.id == o.destination }
    return FinamiLookTransferCards(swap: canSwap ? swapAccounts : nil) {
      FinamiOperationAccountPicker(title: "Звідки", identifier: "qa.editor.account", accounts: lookAccounts, selection: $o.account, card: true).disabled(financialLocked)
    } to: {
      FinamiOperationAccountPicker(title: editorChoice == .withdrawal ? "Готівковий рахунок" : "Куди", identifier: "qa.editor.destination", accounts: targets, selection: $o.destination, allowEmpty: true, card: true).disabled(financialLocked)
    }
  }
  /// Both at once: with one after the other the first change would make the accounts equal and clear the destination.
  private func swapAccounts() {
    // In another currency the same number would be another sum: what was received is what leaves now.
    let exchange = sourceCode == destinationCode ? nil : finamiSwappedExchange(received: received, rate: usedRate)
    var next = o
    next.account = o.destination; next.destination = o.account
    o = next
    if let exchange { amount = amountText(exchange.amount); rate = exchange.rate }
  }
  private var duplicateReview: some View {
    NavigationStack {
      FinamiList {
        Section {
          Text("На цьому рахунку є схоже списання. Перевір час і джерело, щоб не врахувати покупку двічі.")
          ForEach(matchingExpenses) { existing in
            Button {
              inspectedExpense = existing
            } label: {
              VStack(alignment: .leading, spacing: 5) {
                Text(existing.note.isEmpty ? existing.category : existing.note).font(.headline)
                Text(existing.sourceLabel + " · " + existing.date.formatted(FinamiDateText.dayTime))
                  .font(.caption).foregroundStyle(.secondary)
                Text(s.operationAmountsMasked(existing) ? "••••" : s.visibleMoney(existing.sourceMinor ?? existing.amount, sourceCode))
                  .monospacedDigit()
              }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }.buttonStyle(.plain)
          }
        } header: { Text("Схожі операції") }
        Section {
          Button("Зберегти як окрему витрату") {
            reviewExpense = false
            saveOperation(separate: Set(matchingExpenses.map { FinamiSimilarRecord($0) }))
          }.accessibilityIdentifier("qa.manual.separate")
          Button("Повернутися до чернетки", role: .cancel) { reviewExpense = false }
        }
      }.finamiPage().navigationTitle("Перевір списання")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $inspectedExpense) { existing in
          NavigationStack {
            FinamiList {
              OperationRow(o: existing)
              LabeledContent("Рахунок", value: s.accountName(existing.account))
              LabeledContent("Джерело", value: existing.sourceLabel)
              LabeledContent("Дата", value: existing.date.formatted(FinamiDateText.dayTime))
            }.finamiPage().navigationTitle("Збережена операція")
              .toolbar { Button("Готово") { inspectedExpense = nil } }
          }
        }
    }
  }
  private var calculatorSheet: some View {
    NavigationStack {
      FinamiForm {
        LabeledContent("Початкова сума", value: editorMasked || s.operationAmountsMasked(o) ? "••••" : amount)
        Picker("Дія", selection: $calculatorMode) { ForEach(["+","−","×","÷"],id: \.self) { Text($0).tag($0) } }.pickerStyle(.segmented)
        FinamiField("Друге число", text: $calculatorInput, keyboard: .decimalPad)
        Button("Застосувати") { if let result = FinamiDesignPolicy.calculate(amount, calculatorInput, operation: calculatorMode) { amount = result; calculator = false } }.disabled(FinamiDesignPolicy.calculate(amount, calculatorInput, operation: calculatorMode) == nil)
      }.finamiPage().navigationTitle("Калькулятор").toolbar { Button("Скасувати") { calculator = false } }
    }
  }
  private var titledEditor: some View {
    editorForm.accessibilityIdentifier("qa.editor.scroll").modifier(FinamiOriginalListSurface()).finamiSaving(savingOperation).finamiPage().navigationTitle("Операція").navigationBarTitleDisplayMode(.inline).finamiSave(saveSum, saveDetail, ready: o.groupedBankParts != nil || valid, missing: saveMissing, saving: savingOperation) {
      if s.db.preferences?.designEditorConfirm == true { confirmSave = true } else { saveOperation() }
    }
  }
  private var saveSum: String {
    if editorMasked || s.operationAmountsMasked(o) { return "••••" }
    guard let minor = bankMinor(amount) else { return "—" }
    return (o.kind == .transfer ? "" : o.kind.incoming ? "+" : "−") + s.visibleMoney(minor, entryCurrency)
  }
  private var saveDetail: String {
    let account = s.accountName(o.account)
    if o.kind == .transfer { return o.destination.isEmpty ? account : account + " → " + s.accountName(o.destination) }
    return (o.kind.isReportCategory ? o.category : o.kind.title) + " · " + account
  }
  private var saveMissing: String? {
    finamiFirstMissing([
      ((bankMinor(amount) ?? 0) > 0, "Введи суму"),
      (s.db.accounts.contains { $0.id == o.account }, "Вибери рахунок"),
      (o.kind != .transfer || (o.destination != o.account && s.db.accounts.contains { $0.id == o.destination }), "Вибери, куди переказати"),
      (!requiresRate || usedRate != nil, "Введи курс"),
      (compensationValid, "Вибери покупку, яку повернули"),
      (unlinkedSettled && markedSettled, "Дай відповідь про платіж"),
      (paymentSelectionValid, "Перевір вибраний платіж"),
    ])
  }
  // Also called while the editor is being prepared, so the later onChange has nothing left to change.
  private func accountChanged() {
    exactReceived = ""
    entryCurrency = sourceCode
    linkedPaymentID = ""
    acceptedSimilar = []; markedAnswer = nil
    if editorChoice == .withdrawal && o.kind == .transfer && !cashAccounts.contains(where: { $0.id == o.destination }) {
      o.destination = cashAccounts.first(where: { $0.code == sourceCode })?.id ?? cashAccounts.first?.id ?? ""
    } else if o.kind == .transfer && o.account == o.destination { o.destination = "" }
  }
  // The same rule as the amount fields of the inbox and of installments.
  private var padValid: Bool { finamiTypedMinor(padDraft) != nil }
  private var keptEditor: some View {
    configuredEditor.modifier(FinamiDraftKeeper(fields: draft, ready: initialConfigured, enabled: conflicts.opened == nil && FinamiOperationDraft.kept(o),
      make: { FinamiOperationDraft(operation: o, amount: amount, currency: entryCurrency, rate: rate, received: exactReceived, tags: tagsText, payment: linkedPaymentID, saved: Date(), fee: entryFee) },
      restore: restoreDraft))
  }
  /// All fields come back at once. A change of the account resets the currency and a change of the currency resets the
  /// received amount, so those resets are skipped while the editor shows exactly the restored values.
  private func restoreDraft(_ kept: FinamiOperationDraft) {
    var fields = kept.fields
    let code = s.db.accounts.first { $0.id == kept.operation.account }?.code ?? "UAH"
    // The payment may have been confirmed or removed since then.
    if !s.upcomingPayments.contains(where: { $0.id == kept.payment && $0.currency == code && $0.amount > 0 }) { fields.payment = "" }
    restored = fields
    o = kept.operation; tagsText = kept.tags
    entryCurrency = kept.currency; amount = kept.amount; rate = kept.rate
    exactReceived = kept.received; entryFee = kept.fee ?? ""; linkedPaymentID = fields.payment
  }
  /// The first change by hand ends it, also when the same value is chosen again later.
  private func keepsRestored() -> Bool {
    if FinamiOperationDraft.Fields(account: o.account, destination: o.destination, kind: o.kind, currency: entryCurrency, payment: linkedPaymentID, note: o.note).stays(restored) { return true }
    restored = nil
    return false
  }
  private var configuredEditor: some View {
    titledEditor.onAppear {
    if !initialConfigured {
      initialConfigured = true
      extraExpanded = editorStyle == "original"
      if !preserveAccount && !savedOperation && o.sourceBank == nil && o.amount == 0 && s.db.preferences?.designEditorLastAccountEnabled == true, let id = s.db.preferences?.designEditorLastAccount, s.db.accounts.contains(where: { $0.id == id }) { o.account = id; accountChanged() }
      if sourceCode == "USD" { entryCurrency = "USD" }
      if rate.isEmpty { rate = s.db.currencyPreferences?.usdRate ?? "" }
    }
    }
    .alert("Підтвердити збереження?", isPresented: $confirmSave) { Button("Зберегти") { saveOperation() }; Button("Скасувати", role: .cancel) {} }
    .sheet(isPresented: $numberPad) {
      NavigationStack {
        ScrollView {
          VStack(spacing: 16) {
            if editorMasked || s.operationAmountsMasked(o) {
              Text("Початкову суму приховано. Введи нову суму або скасуй зміну.").font(.caption).foregroundStyle(.secondary)
            }
            Text(padDraft.isEmpty ? "0" : padDraft)
              .font(.largeTitle.bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.55)
              .accessibilityLabel("Сума, " + entryCurrency + " " + padDraft)
            if !padDraft.isEmpty && !padValid {
              Text("Введи додатну суму з точністю до копійок або центів.").font(.caption).foregroundStyle(.secondary)
            }
            FinamiDesignKeyboard(amount: $padDraft, haptics: s.db.preferences?.designEditorHaptics != false)
            Button("Очистити") { padDraft = "" }.frame(minHeight: 44)
          }.padding()
        }.finamiPage().navigationTitle("Сума").navigationBarTitleDisplayMode(.inline)
          .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { numberPad = false } }
            ToolbarItem(placement: .confirmationAction) { Button("Готово") { amount = padDraft; numberPad = false }.disabled(!padValid) }
          }
      }.presentationDetents([.medium, .large])
    }
    .sheet(isPresented: $calculator) { calculatorSheet }
    .sheet(isPresented: $reviewExpense) { duplicateReview }
  }
  var body: some View {
    NavigationStack {
      keptEditor
      .finamiEditor(draft, ready: initialConfigured, saving: savingOperation) { s.dropDraft(o.id); dismiss() }
      .onChange(of:o.account) { _ in if keepsRestored() { return }; accountChanged() }
      .onChange(of: o.destination) { _ in if keepsRestored() { return }; exactReceived = ""; acceptedSimilar = []; markedAnswer = nil }
      .onChange(of: entryCurrency) { _ in if keepsRestored() { return }; exactReceived = ""; acceptedSimilar = []; markedAnswer = nil }
      .onChange(of:linkedPaymentID) { _ in acceptedSimilar=[];unlinkedAnswer=nil;markedAnswer=nil }
      .onChange(of:amount) { _ in acceptedSimilar=[];markedAnswer=nil }
      .onChange(of:exactReceived) { _ in acceptedSimilar=[];markedAnswer=nil }
      .onChange(of:rate) { _ in acceptedSimilar=[];markedAnswer=nil }
      .onChange(of:o.date) { _ in acceptedSimilar=[];markedAnswer=nil }
      .onChange(of:o.note) { newNote in
        if keepsRestored() { return }
        selectedLearningCategory = nil
        if o.kind.isReportCategory && o.category == "Без категорії" && !savedOperation {
          let suggestion = s.smartCategory(newNote, kind: o.kind)
          if categories.contains(suggestion) { o.category = suggestion }
        }
      }
      .onChange(of: o.kind) { _ in
        if keepsRestored() { return }
        exactReceived = ""
        selectedLearningCategory = nil
        if !finamiPaymentDebitKind(o.kind) { linkedPaymentID="" }; acceptedSimilar=[]; markedAnswer=nil
        if o.kind == .transfer {entryCurrency=sourceCode}
        if !categories.contains(o.category) { o.category = categories.first ?? "Інше" }
      }.confirmationDialog("Видалити запис?", isPresented: $confirm, titleVisibility: .visible) {
        Button("Видалити", role: .destructive, action: removeOperation)
        Button("Скасувати", role: .cancel) {}
      }
    }
  }
}

private struct FinamiOperationDateField: View {
  @Binding var date: Date
  var short = false
  @State private var draft = Date()
  @State private var showing = false
  private var cal: Calendar { Calendar.current }

  private func selectDay(_ offset: Int) {
    let now = Date()
    guard let day = cal.date(byAdding: .day, value: offset, to: now),
          let changed = cal.date(bySettingHour: cal.component(.hour, from: draft),
                                 minute: cal.component(.minute, from: draft), second: 0, of: day),
          cal.isDate(day, inSameDayAs: changed) else { return }
    draft = changed
  }

  var body: some View {
    Button { draft = date; showing = true } label: {
      HStack {
        Label("Дата й час", systemImage: "calendar")
        Spacer()
        Text(short ? finamiEditorDate(date) : date.formatted(FinamiDateText.dayTime)).foregroundStyle(.secondary)
        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
      }.frame(minHeight: 44).contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityIdentifier("qa.editor.date")
      .sheet(isPresented: $showing) {
        NavigationStack {
          ScrollView {
            VStack(spacing: 14) {
              HStack {
                Button("Вчора") { selectDay(-1) }
                Button("Сьогодні") { selectDay(0) }
                Button("Зараз") { draft = Date() }
              }.buttonStyle(.bordered)
              DatePicker("Дата", selection: $draft, displayedComponents: .date).datePickerStyle(.graphical)
              DatePicker("Час", selection: $draft, displayedComponents: .hourAndMinute)
            }.padding()
          }.finamiPage().navigationTitle("Дата й час").navigationBarTitleDisplayMode(.inline)
            .toolbar {
              ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { showing = false } }
              ToolbarItem(placement: .confirmationAction) { Button("Готово") { date = draft; showing = false } }
            }
        }.environment(\.locale, Locale(identifier: "uk_UA"))
      }
  }
}
