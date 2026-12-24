import Charts
import Combine
import UIKit
import LocalAuthentication
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct Accounts: View {
  @EnvironmentObject private var s: Store
  var body: some View {
    if s.usesNewLook { FinamiLookAccountsPage() } else { FinamiClassicAccounts() }
  }
}
private struct FinamiClassicAccounts: View {
  @EnvironmentObject var s: Store
  @State private var edit: Account?
  @State private var conceptAccount: Account?
  @State private var configure = false
  @State private var reorder = false
  @State private var visibility = false
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  var prefs: AppearancePreferences { s.db.preferences ?? .init() }
  var mode: String { prefs.accountsMode ?? "own" }
  func update(_ action:(inout AppearancePreferences)->Void) { s.changeAppearance { p in action(&p) } }
  var shown:[Account] { s.db.accounts.filter { (prefs.accountsShowHidden == true || $0.hiddenInAccounts != true) && (mode == "all" || (mode == "credit" ? $0.isCredit : (!$0.isCredit || s.ownFunds($0)>0))) } }
  private func studioAccount(_ a: Account, design: FinamiDesign, compact: Bool) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Button { conceptAccount = a } label: {
        FinamiConceptAccountRow(account: a, design: design, masked: false, mode: mode, compact: compact)
          .frame(minHeight: 44).contentShape(Rectangle())
      }.buttonStyle(.plain).accessibilityIdentifier("qa.studio.account." + a.id)
      if a.hiddenInAccounts == true { Label("Прихований рахунок", systemImage: "eye.slash").font(.caption).foregroundStyle(.secondary) }
      if a.excludedFromTotals == true { Text("Не враховується в загальних сумах").font(.caption).foregroundStyle(.secondary) }
      // 4: the balance above is as of today; operations dated later are listed here so they are not lost.
      if let planned = s.plannedText(s.plannedAfterToday(a), masked: s.accountMasked(a.id) || a.hideAmounts == true, code: a.code) {
        Label(planned, systemImage: "calendar.badge.clock").font(.caption).monospacedDigit().foregroundStyle(.secondary).accessibilityIdentifier("qa.studio.account.planned." + a.id)
      }
    }
  }
  @ViewBuilder private func studioAccounts(_ accounts: [Account], design: FinamiDesign) -> some View {
    if prefs.finamiLayout == "grid" && dynamicTypeSize < .xxLarge {
      VStack(spacing: prefs.finamiInterfaceSpacing) {
        ForEach(Array(stride(from: 0, to: accounts.count, by: 2)), id: \.self) { i in
          HStack(alignment: .top, spacing: 8) {
            studioAccount(accounts[i], design: design, compact: true).padding(10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).modifier(FinamiCardStyle(tint: design.tint))
            if i + 1 < accounts.count {
              studioAccount(accounts[i + 1], design: design, compact: true).padding(10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).modifier(FinamiCardStyle(tint: design.tint))
            } else { Color.clear.frame(maxWidth: .infinity).accessibilityHidden(true) }
          }.fixedSize(horizontal: false, vertical: true)
        }
      }
    } else if prefs.finamiLayout == "cards" {
      ForEach(accounts) { a in studioAccount(a, design: design, compact: false).padding(10).modifier(FinamiCardStyle(tint: design.tint)) }
    } else {
      VStack(spacing: 0) {
        ForEach(accounts) { a in
          studioAccount(a, design: design, compact: false).padding(.vertical, 3)
          if a.id != accounts.last?.id { Divider() }
        }
      }.padding(.horizontal, 12).modifier(FinamiCardStyle(tint: design.tint))
    }
  }
  var body: some View {
    let ordered = finamiOrderedAccounts(shown)
    ScrollView { LazyVStack(spacing: prefs.finamiInterfaceSpacing) {
      FinamiScreenIntro(title: "Мої рахунки", detail: "Власні кошти та кредитні ліміти окремо. Керуй видимістю й порядком рахунків.", icon: "wallet.pass")
      FinamiAccountsBalance()
      if FinamiDesign(rawValue: prefs.design ?? "")?.isStudio == true && dynamicTypeSize < .xxLarge {
          HStack(spacing: 8) {
            Button { visibility = true } label: { Label("Видимість", systemImage: "eye").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }.accessibilityIdentifier("qa.accounts.visibility")
            Button { reorder = true } label: { Label("Порядок", systemImage: "arrow.up.arrow.down").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }
          }.font(.subheadline).buttonStyle(.bordered)
      } else {
      VStack(spacing: 8) {
        Button { visibility = true } label: { Label("Які рахунки показувати", systemImage: "eye").font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(.horizontal, 12).contentShape(Rectangle()) }.accessibilityIdentifier("qa.accounts.visibility")
          .background { FinamiSurfaceShape(cornerRadius: 14) }
        Button { reorder = true } label: { Label("Змінити порядок рахунків", systemImage: "arrow.up.arrow.down").font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(.horizontal, 12).contentShape(Rectangle()) }
          .background { FinamiSurfaceShape(cornerRadius: 14) }
      }.buttonStyle(.plain)
      }
      Picker("Розділ",selection:Binding(get:{mode},set:{v in update{$0.accountsMode=v}})){Text("Власні").tag("own");Text("Кредитні").tag("credit");Text("Усі").tag("all")}.pickerStyle(.segmented)
      if mode != "own" { FinamiCreditSummary(showLimit:prefs.accountsShowLimit ?? true,showUsed:prefs.accountsShowUsed ?? true,showAvailable:prefs.accountsShowAvailable ?? true).environment(\.finamiMask, prefs.accountsHideCredit == true) }
      if FinamiDesign(rawValue: prefs.design ?? "")?.usesConceptLayout != true || FinamiDesign(rawValue: prefs.design ?? "")?.isStudio == true {
      Picker("Вигляд рахунків",selection:Binding(get:{prefs.finamiLayout},set:{v in update{$0.designLayout=v;$0.modernAccountGrid=v == "grid"}})) { Text("Сітка").tag("grid");Text("Список").tag("list");Text("Картки").tag("cards") }.pickerStyle(.segmented).accessibilityIdentifier("qa.account.layout")
      }
      if shown.isEmpty { FinamiEmptyCard(title: "Немає рахунків", detail: "Додай рахунок або зміни режим відображення.", icon: "wallet.pass") }
      if let design = FinamiDesign(rawValue: prefs.design ?? ""), design.isStudio {
        if !ordered.isEmpty { studioAccounts(ordered, design: design) }
      } else if let design = FinamiDesign(rawValue: prefs.design ?? ""), design.usesConceptLayout {
        VStack(spacing: 4) {
          ForEach(ordered) { a in
            Button { conceptAccount = a } label: {
              if design.isOriginalNext { FinamiConceptAccountRow(account: a, design: design, masked: false, mode: mode).modifier(FinamiConceptPanel(design: design)) }
              else { FinamiConceptAccountRow(account: a, design: design, masked: false, mode: mode) }
            }.buttonStyle(.plain)
            if a.hiddenInAccounts == true { Label("Прихований рахунок", systemImage: "eye.slash").font(.caption).foregroundStyle(.secondary) }
            if a.excludedFromTotals == true { Text("Не враховується в загальних сумах").font(.caption).foregroundStyle(.secondary) }
            if !design.isOriginalNext && a.id != ordered.last?.id { Divider() }
          }
        }.modifier(FinamiConceptPanel(design: design))
      } else if prefs.finamiLayout != "cards" {
        FinamiCompactAccountsGrid(accounts:finamiOrderedAccounts(shown),mode:mode,date:Date(),onAccountsScreen:true)
      } else {
      ForEach(ordered) { a in
        VStack(alignment: .leading, spacing: 5) {
          FinamiHomeAccountCard(accountID: a.id, date: Date(), fallbackTint: .teal, mode: mode, onAccountsScreen: true)
          if a.hiddenInAccounts == true { Label("Прихований рахунок", systemImage: "eye.slash").font(.caption).foregroundStyle(.secondary) }
          if a.excludedFromTotals == true { Text("Не враховується в загальних сумах").font(.caption).foregroundStyle(.secondary) }
          if s.todayBalance(a) < 0 && !a.isCredit { Text("Чистий залишок: " + (a.hideAmounts == true || prefs.accountsHideOwn == true ? "••••" : s.visibleMoney(s.todayBalance(a), a.code))).font(.caption).foregroundStyle(.secondary) }
        }
      }
      }
      Button {edit=Account(name:"",accountType:"debit")} label:{Label("Додати рахунок",systemImage:"plus.circle.fill").frame(maxWidth:.infinity).padding(8)}.buttonStyle(.borderedProminent)
      NavigationLink { FinamiScanView(initialMode: .balance) } label: { Label("Звірити зі скриншота", systemImage: "doc.viewfinder") }
      NavigationLink("Перевірити старі імпортовані операції") { CreditImportCorrection() }
    }.padding() }.background(finamiScreenBackground(s.db.preferences)).finamiPage().navigationTitle("Рахунки").toolbar {
      ToolbarItemGroup(placement:.navigationBarTrailing) {
        Button {configure=true} label:{Image(systemName:"slider.horizontal.3")}.accessibilityLabel("Налаштування рахунків")
        Button {edit=Account(name:"",accountType:"debit")} label:{Image(systemName:"plus.circle.fill")}.accessibilityLabel("Додати рахунок")
      }
    }.sheet(item: $conceptAccount) { a in FinamiConceptAccountDetails(account: a, date: Date(), masked: false, mode: mode) }.sheet(item:$edit){AccountEditor(.new($0))}.sheet(isPresented:$configure){NavigationStack{FinamiAccountSettings()}}.sheet(isPresented:$reorder){NavigationStack{FinamiOrderEditor(target: .accounts)}}
      .sheet(isPresented: $visibility) { FinamiAccountVisibilityView().finamiInSheet { visibility = false } }
  }
}
struct FinamiAccountSettings:View {
  @EnvironmentObject var s:Store
  @Environment(\.dismiss) var dismiss
  func binding<T>(_ key:WritableKeyPath<AppearancePreferences,T?>,_ fallback:T)->Binding<T>{Binding(get:{(s.db.preferences ?? .init())[keyPath:key] ?? fallback},set:{v in s.changeAppearance { p in p[keyPath:key]=v }})}
  var body:some View {FinamiForm {
    Section("Відображення") {if !s.usesNewLook {Picker("Вигляд рахунків",selection:Binding(get:{(s.db.preferences ?? .init()).finamiLayout},set:{v in s.changeAppearance { $0.designLayout = v; $0.modernAccountGrid = v == "grid" }})) {
      Text("Сітка").tag("grid"); Text("Список").tag("list"); Text("Картки").tag("cards")
    }.accessibilityIdentifier("qa.design.accountLayout"); Picker("Картки",selection:binding(\.accountsLayout,"split")){Text("Дві половини").tag("split");Text("Один спільний блок").tag("full")}};Toggle("Показати приховані рахунки",isOn:binding(\.accountsShowHidden,false));Toggle("Приховати власний баланс",isOn:binding(\.accountsHideOwn,false));Toggle("Приховати кредитний баланс",isOn:binding(\.accountsHideCredit,false));Toggle("Приховати всі суми",isOn:binding(\.hideAmounts,false))}
    Section("Кредитні показники") {Toggle("Загальний ліміт",isOn:binding(\.accountsShowLimit,true));Toggle("Використано",isOn:binding(\.accountsShowUsed,true));Toggle("Доступно",isOn:binding(\.accountsShowAvailable,true))}
    Section("Спільне оформлення рахунків") { NavigationLink("Змінити порядок рахунків") { FinamiOrderEditor(target: .accounts, closeButton: false) }; NavigationLink("Вигляд, показники та порядок") { FinamiHomeAccountsSettings() } }
    Section("Рахунки") { NavigationLink { FinamiAccountVisibilityView() } label: { Label("Які рахунки показувати", systemImage: "eye") } }
  }.finamiPage().navigationTitle("Налаштування рахунків").toolbar{ToolbarItem(placement:.confirmationAction){Button("Готово"){dismiss()}}} }
}
struct AccountEditor: View {
  @EnvironmentObject var s: Store
  @Environment(\.dismiss) var dismiss
  @Environment(\.finamiLook) private var look
  @Environment(\.dynamicTypeSize) private var typeSize
  @State var a: Account
  @State var opening: String
  @State private var limitText: String = ""
  @State private var masksText: String = ""
  @State private var actualText: String = ""
  @State private var correctBalance = false
  @State private var actualMode = "net"
  @State private var ownText = "0"
  @State private var usedText = "0"
  @State private var prepared = false
  @State private var saving = false
  @State private var conflicts: FinamiEditConflictGuard<Account>
  private var draft: FinamiEditorDraft<Account> {
    FinamiEditorDraft(value: a, fields: [opening, limitText, masksText, actualText, ownText, usedText, actualMode, correctBalance ? "1" : "0"])
  }
  var validLimit: Bool { !a.isCredit || (bankMinor(limitText).map{$0>=0} ?? false) }
  var newOpening: Int64? {
    guard correctBalance else {
      if a.isCredit && !s.db.accounts.contains(where:{$0.id==a.id}) { return enteredCardNet }
      return bankMinor(opening)
    }
    let net: Int64
    if a.isCredit && actualMode == "components" { guard let n=enteredCardNet else{return nil}; net=n }
    else { guard let actual=bankMinor(actualText), actualMode != "available" || actual>=0 else{return nil}; net=actualMode == "available" && a.isCredit ? actual-(bankMinor(limitText) ?? 0) : actual }
    var history: Int64 = 0
    if var unanchored = s.db.accounts.first(where: { $0.id == a.id }) {
      unanchored.reconciliationDate = nil
      unanchored.reconciliationNet = nil
      history = s.nativeBalance(unanchored) - unanchored.opening
    }
    let (result, overflow) = net.subtractingReportingOverflow(history)
    return !overflow && result >= -1_000_000_000_000 && result <= 1_000_000_000_000 ? result : nil
  }
  var enteredCardNet: Int64? {
    guard let own=bankMinor(ownText), let used=bankMinor(usedText) else {return nil}
    return CardPosition.netFrom(own:own,used:used)
  }
  var existingAccount: Bool {s.db.accounts.contains(where:{$0.id==a.id})}
  private var amountsHidden: Bool { existingAccount && (s.accountMasked(a.id) || a.hideAmounts == true) }
  @ViewBuilder var componentFields: some View {
    FinamiField("Власні кошти, \(a.code)", text: $ownText, keyboard: .decimalPad, hidden: amountsHidden)
    FinamiField("Використано кредиту, \(a.code)", text: $usedText, keyboard: .decimalPad, hidden: amountsHidden)
    Text("Для одного чистого балансу введи власні кошти або використаний кредит; друге поле залиш нульовим. Для окремих кредитних договорів потрібен окремий рахунок.").font(.caption)
  }
  private func save() {
    guard !saving, let n = newOpening, validLimit else { return }
    // Only this copy changes, so the next attempt after a failed save starts from the same data.
    var a = self.a
    var balance: FinamiBankBalance?
    if correctBalance {
      let entered: Int64?
      if a.isCredit && actualMode == "components" { entered = enteredCardNet }
      else if a.isCredit && actualMode == "available" { entered = bankMinor(actualText).flatMap { finamiEstimatedNetFromAvailable($0, limit: bankMinor(limitText) ?? 0) } }
      else { entered = bankMinor(actualText) }
      guard let net = entered else { s.error = "Уточни чистий баланс або використаний кредит. Нуль доступного не визначає борг."; return }
      // The command calculates the opening balance, because the journal can still change before its turn.
      balance = FinamiBankBalance(net: net, date: Date(), estimated: actualMode == "available" && a.isCredit)
    } else {
      if a.opening != n { a.reconciliationDate = nil; a.reconciliationNet = nil; a.reconciliationEstimated = nil }
      a.opening = n
    }
    a.statementIBAN = bankNormalizedIBAN(a.statementIBAN ?? "")
    a.additionalCardMasks = Array(Set(masksText.split(separator:",").map{String($0).trimmingCharacters(in:.whitespacesAndNewlines)}.filter{$0.count==4 && $0.allSatisfy{$0.isASCII && $0.isNumber}})).sorted()
    a.creditLimit = a.isCredit ? bankMinor(limitText) : nil
    saving = s.perform(.saveAccount(a, balance: balance, conflicts)) { saved in
      saving = false
      if saved { dismiss() }
    }
  }
  init(_ edit: FinamiEdit<Account>) {
    let a = edit.record
    _conflicts = State(initialValue: FinamiEditConflictGuard(edit))
    _a = State(initialValue: a)
    _opening = State(initialValue: amountText(a.opening))
    _limitText = State(initialValue:amountText(a.limit))
    _masksText = State(initialValue:(a.additionalCardMasks ?? []).joined(separator:", "))
  }
  // The parts of the window. The new look and the earlier ones show the same fields with the same rules.
  private var bankField: some View {
    TextField("Банк (необов’язково)",text:Binding(get:{a.bankName ?? ""},set:{a.bankName=$0}))
  }
  private var ibanField: some View {
    TextField("IBAN рахунку (необов’язково)",text:Binding(get:{a.statementIBAN ?? ""},set:{a.statementIBAN=$0.uppercased()})).textInputAutocapitalization(.characters).autocorrectionDisabled()
  }
  private var masksField: some View {
    TextField("Додаткові маски карток через кому",text:$masksText)
  }
  private var digitsField: some View {
    TextField("Останні 4 цифри (необов’язково)",text:Binding(get:{a.lastFour ?? ""},set:{a.lastFour=finamiLastFour($0,previous:a.lastFour ?? "")})).keyboardType(.numberPad)
  }
  @ViewBuilder private var limitField: some View {
    if a.isCredit {FinamiField("Кредитний ліміт, \(a.code)", text: $limitText, keyboard: .decimalPad, hidden: amountsHidden)}
  }
  private var currencyField: some View {
    Picker("Валюта рахунку",selection:Binding(get:{a.code},set:{a.currency=$0})){Text("UAH").tag("UAH");Text("USD").tag("USD")}.disabled(s.db.operations.contains{$0.account==a.id || $0.destination==a.id})
  }
  @ViewBuilder private var visibilityFields: some View {
    Toggle("Приховати суми рахунку", isOn: Binding(get:{a.hideAmounts ?? false},set:{a.hideAmounts=$0}))
    Toggle("Приховати в рахунках", isOn: Binding(get:{a.hiddenInAccounts ?? false},set:{a.hiddenInAccounts=$0}))
    Toggle("Приховати на огляді", isOn: Binding(get:{a.hiddenInOverview ?? false},set:{a.hiddenInOverview=$0}))
    Toggle("Не враховувати в загальних сумах", isOn: Binding(get:{a.excludedFromTotals ?? false},set:{a.excludedFromTotals=$0}))
    Text("Видимість не видаляє операції та не змінює історію.").font(.caption)
  }
  /// Nothing is recorded for a new account yet, so its first sum is the sum it has now.
  private var openingTitle: String { s.usesNewLook && !existingAccount ? "Зараз на рахунку" : "Початковий чистий баланс" }
  @ViewBuilder private var balanceFields: some View {
    if let date=a.reconciliationDate {Text((a.reconciliationEstimated == true ? "Оціночний контрольний баланс на ":"Контрольний баланс на ")+date.formatted(FinamiDateText.dayTime)+". Зміна початкової суми скине прив’язку; нова звірка встановить контрольну дату.").font(.caption)}
    Toggle("Звірити з поточним балансом банку",isOn:$correctBalance)
    if correctBalance {
      if a.isCredit {Picker("Яку суму показує банк",selection:$actualMode){Text("Чистий баланс (+ власні / − борг)").tag("net");Text("Доступно разом з кредитом").tag("available");Text("Власні кошти та використаний кредит").tag("components")}}
      if a.isCredit && actualMode == "components" {componentFields} else {FinamiField("Поточна сума, \(a.code)", text: $actualText, keyboard: .numbersAndPunctuation, hidden: amountsHidden)}
      Text("Звірка встановить контрольний баланс на поточну дату. Історія збережеться; старі імпорти не змінять контрольну точку. Якщо банк показує доступні кошти з холдами, використовуй чистий баланс або борг. Це не дохід.").font(.caption)
    } else if a.isCredit && !existingAccount {
      componentFields
    } else {
      FinamiField("\(openingTitle), \(a.code)", text: $opening, keyboard: .numbersAndPunctuation, hidden: amountsHidden)
    }
  }
  @ViewBuilder private var rateWarning: some View {
    if a.code == "USD" && s.currentRate == nil {Text("Спочатку вкажи поточний курс у Ще → Валюти.").foregroundStyle(Color.finamiWarning)}
  }
  private var debtNote: some View {
    Text("Якщо вже винен банку, введи від’ємний чистий баланс. Невикористаний ліміт не є початковим балансом.").font(.caption)
  }
  private var type: Binding<String> {
    Binding(get: { a.accountType ?? (a.id == cash ? "cash" : "other") }, set: { a.accountType = $0; if $0 != "credit" { actualMode = "net" } })
  }
  private var fields: FinamiAccountFields {
    let written = [a.bankName, a.lastFour, a.statementIBAN, masksText].contains { !($0 ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    return FinamiAccountFields(type: type.wrappedValue, filled: written)
  }
  private var wrongIBAN: Bool {
    let text = (a.statementIBAN ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    return !text.isEmpty && bankNormalizedIBAN(text) == nil
  }
  private var hiddenPlaces: [String] {
    [(a.hideAmounts, "суми"), (a.hiddenInAccounts, "рахунки"), (a.hiddenInOverview, "огляд"), (a.excludedFromTotals, "загальні суми")].filter { $0.0 == true }.map(\.1)
  }

  /// Р1 (owner, 2026-12-23): the type first, then only the fields it needs; the rare ones are folded.
  private var lookForm: some View {
    FinamiForm {
      Section { typeTiles }.listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
      Section {
        TextField("Назва", text: $a.name)
        if fields.card { bankField; digitsField }
      }
      Section {
        currencyField
        if fields.limit { limitField }
        balanceFields
        rateWarning
        if a.isCredit { debtNote }
      }
      Section {
        if fields.card {
          DisclosureGroup("IBAN та інші картки") { ibanField; masksField }.accessibilityIdentifier("qa.account.more")
          // The field can be folded, and a wrong number keeps «Зберегти» off.
          if wrongIBAN { Text("IBAN записано з помилкою. Перевір його або очисти поле.").font(.caption).foregroundStyle(Color.finamiWarning) }
        }
        DisclosureGroup { visibilityFields } label: { LabeledContent("Видимість", value: finamiAccountVisibility(hidden: hiddenPlaces)) }
          .accessibilityIdentifier("qa.account.visibility")
      }
    }
  }
  private var typeTiles: some View {
    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 2 : 4), spacing: 8) {
      ForEach([("debit", "Картка", "creditcard"), ("credit", "Кредитна", "creditcard.fill"), ("cash", "Готівка", "banknote"), ("other", "Інший", "wallet.pass")], id: \.0) { key, title, icon in
        let chosen = type.wrappedValue == key, paint = look.action(.blue)
        Button { type.wrappedValue = key } label: {
          VStack(spacing: 5) {
            Image(systemName: icon).font(.title3).accessibilityHidden(true)
            Text(title).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
          }.foregroundStyle(chosen ? paint.ink : look.ink).padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 64)
            .background(chosen ? paint.fill : look.control, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).contentShape(Rectangle())
        }.buttonStyle(.borderless).accessibilityLabel("Тип рахунку: " + title).accessibilityAddTraits(chosen ? .isSelected : []).accessibilityIdentifier("qa.account.type." + key)
      }
    }
  }
  private var plainForm: some View {
    FinamiForm {
      TextField("Назва", text: $a.name)
      Picker("Тип рахунку", selection: type) {
        Text("Готівка").tag("cash");Text("Дебетова картка").tag("debit");Text("Кредитна картка").tag("credit");Text("Інший рахунок").tag("other")
      }
      bankField
      ibanField
      masksField
      digitsField
      limitField
      currencyField
      Section("Видимість") { visibilityFields }
      balanceFields
      rateWarning
      debtNote
    }
  }
  private var nameMissing: Bool { a.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
  private var ibanWrong: Bool { !(a.statementIBAN ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && bankNormalizedIBAN(a.statementIBAN ?? "") == nil }
  private var rateMissing: Bool { a.code == "USD" && s.currentRate == nil }
  /// A new account shows what is on it now. For a saved one the balance also depends on its operations, so nothing is guessed.
  private var saveSum: String { existingAccount ? "Рахунок" : amountsHidden ? "••••" : newOpening.map { s.visibleMoney($0, a.code) } ?? "—" }
  @ViewBuilder private var form: some View { if s.usesNewLook { lookForm } else { plainForm } }
  var body: some View {
    NavigationStack {
      form.finamiPage().navigationTitle("Рахунок").onAppear {
        // Once: returning from another screen must not replace what the user has entered.
        guard !prepared else { return }
        prepared = true
        if let old=s.db.accounts.first(where:{$0.id==a.id}) {let n=s.balance(old,at:Date());actualText=amountText(n);ownText=amountText(max(0,n));usedText=amountText(max(0,-n))}
        else if a.bankName == nil && a.accountType == nil {a.accountType="debit"}
      }.finamiSaving(saving).finamiSave(saveSum, a.name, ready: !nameMissing && !ibanWrong && newOpening != nil && validLimit && !rateMissing, missing: finamiFirstMissing([
        (!nameMissing, "Впиши назву"), (!ibanWrong, "Перевір IBAN"), (validLimit, "Перевір кредитний ліміт"), (newOpening != nil, "Перевір залишок"), (!rateMissing, "Потрібен курс долара"),
      ]), action: save)
      .finamiEditor(draft, ready: prepared, saving: saving) { dismiss() }
    }
  }
}
