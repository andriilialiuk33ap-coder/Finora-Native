import Charts
import Combine
import UIKit
import LocalAuthentication
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct Accounts: View {
  var body: some View {
    FinamiLookAccountsPage()
  }
}
struct FinamiAccountSettings:View {
  @EnvironmentObject var s:Store
  @Environment(\.dismiss) var dismiss
  func binding<T>(_ key:WritableKeyPath<AppearancePreferences,T?>,_ fallback:T)->Binding<T>{Binding(get:{(s.db.preferences ?? .init())[keyPath:key] ?? fallback},set:{v in s.changeAppearance { p in p[keyPath:key]=v }})}
  var body:some View {FinamiForm {
    Section("Відображення") {Toggle("Показати приховані рахунки",isOn:binding(\.accountsShowHidden,false));Toggle("Приховати власний баланс",isOn:binding(\.accountsHideOwn,false));Toggle("Приховати кредитний баланс",isOn:binding(\.accountsHideCredit,false));Toggle("Приховати всі суми",isOn:binding(\.hideAmounts,false))}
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
  @State private var iconChoice: FinamiAccountIcon
  private let initialIcon: FinamiAccountIcon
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
    FinamiEditorDraft(value: a, fields: [iconChoice == initialIcon ? "0" : "1", opening, limitText, masksText, actualText, ownText, usedText, actualMode, correctBalance ? "1" : "0"])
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
      if saved {
        if iconChoice != initialIcon {
          do { try iconChoice.save(a.id) }
          catch { s.error = "Рахунок збережено, але значок записати не вдалося." }
        }
        dismiss()
      }
    }
  }
  init(_ edit: FinamiEdit<Account>) {
    let a = edit.record
    _conflicts = State(initialValue: FinamiEditConflictGuard(edit))
    let icon = FinamiAccountIcon.load(a.id)
    initialIcon = icon
    _iconChoice = State(initialValue: icon)
    _a = State(initialValue: a)
    _opening = State(initialValue: amountText(a.opening))
    _limitText = State(initialValue:amountText(a.limit))
    _masksText = State(initialValue:(a.additionalCardMasks ?? []).joined(separator:", "))
  }
  // The parts of the window.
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
  private var openingTitle: String { !existingAccount ? "Зараз на рахунку" : "Початковий чистий баланс" }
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
        NavigationLink {
          FinamiAccountIconPicker(account: a, choice: $iconChoice)
        } label: {
          HStack {
            FinamiAccountBadge(a, tint: accountTint(a, fallback: .teal), side: 36, preview: iconChoice)
            Text("Іконка рахунку")
          }
        }.accessibilityIdentifier("qa.account.icon")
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
  private var nameMissing: Bool { a.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
  private var ibanWrong: Bool { !(a.statementIBAN ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && bankNormalizedIBAN(a.statementIBAN ?? "") == nil }
  private var rateMissing: Bool { a.code == "USD" && s.currentRate == nil }
  /// A new account shows what is on it now. For a saved one the balance also depends on its operations, so nothing is guessed.
  private var saveSum: String { existingAccount ? "Рахунок" : amountsHidden ? "••••" : newOpening.map { s.visibleMoney($0, a.code) } ?? "—" }
  var body: some View {
    NavigationStack {
      lookForm.finamiPage().navigationTitle("Рахунок").onAppear {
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
