import SwiftUI
import Charts

struct FinamiNextReviewView: View {
    @EnvironmentObject private var s:Store
    @State private var pairs:[FinamiReviewPair]=[]
    @State private var prices:[FinamiPriceChange]=[]
    @State private var edit:Operation?
    @State private var allDifferent=false
    @State private var running=false
    @State private var analyzedVersion:UInt64?
    @State private var repeated:FinamiReviewPair?
    @State private var choosing:FinamiReviewPair?
    private func refresh() async {
        running=true
        let rows=s.db.operations, version=s.financialRevision, separate=Set(s.db.separatePairs ?? [])
        let result=await Task.detached(priority:.userInitiated) { (finamiReviewPairs(rows,separate:separate),finamiPriceChanges(rows)) }.value
        if s.financialRevision == version {pairs=result.0;prices=result.1;analyzedVersion=version}
        running=false
    }
    private func row(_ id:String)->some View {
        let operation=s.db.operations.first{$0.id==id}
        return Group {
            if let operation {
                Button {edit=operation} label:{OperationRow(o:operation).environment(\.finamiMask,s.db.accounts.contains{$0.id==operation.account && $0.hideAmounts==true})}.buttonStyle(.plain)
            }
        }
    }
    private func pairOperations(_ pair:FinamiReviewPair)->(Operation,Operation)? {
        guard let first=s.db.operations.first(where:{$0.id==pair.first}),let second=s.db.operations.first(where:{$0.id==pair.second}) else{return nil}
        return (first,second)
    }
    @ViewBuilder private func answers(_ pair:FinamiReviewPair)->some View {
        if let both=pairOperations(pair) {
            if FinamiMergedRepeat(both.0,both.1,in:s.db) != nil {
                Button("Це повтор — лишити одну") {if FinamiMergedRepeat.differ(both.0,both.1) {choosing=pair} else {repeated=pair}}.font(.subheadline.weight(.semibold)).buttonStyle(.borderless).frame(minHeight:44).accessibilityIdentifier("qa.similar.repeat")
            } else {
                Text("Обидві є у виписці банку або пов’язані з платежем, тому об’єднати їх не можна.").font(.caption).foregroundStyle(.secondary)
            }
        }
        Button("Це різні операції") { separate(pair) }.font(.subheadline).buttonStyle(.borderless).frame(minHeight:44).accessibilityIdentifier("qa.similar.separate")
    }
    private func separate(_ pair:FinamiReviewPair) { s.markSeparate([pair]) { Task { await refresh(); await s.refreshSimilar() } } }
    private func merge(_ pair:FinamiReviewPair,prefer:String?=nil) {
        guard let both=pairOperations(pair) else{return}
        s.mergeRepeat(both.0,both.1,prefer:prefer) {Task {await refresh();await s.refreshSimilar()}}
    }
    var body: some View {
        FinamiList {
            Section {
                Text("Лише підказки. Схожі покупки можуть бути справжніми. Нічого не видаляється автоматично.").font(.caption)
                Button("Перевірити зараз") {Task {await refresh()}}.disabled(running)
                if running {ProgressView()}
                if let version=analyzedVersion,version != s.financialRevision {Text("База змінилася. Онови перевірку.").foregroundStyle(Color.finamiWarning)}
            }
            if analyzedVersion==s.financialRevision {
                Section("Схожі операції · \(pairs.count)") {
                    if !pairs.isEmpty {Text("Це одна оплата, записана двічі, чи дві різні? Дай відповідь під кожною парою.").font(.caption)}
                    if pairs.isEmpty {Text("Не знайдено за поточними правилами").foregroundStyle(.secondary)}
                    ForEach(pairs) {pair in VStack(alignment:.leading,spacing:8){row(pair.first);Divider();row(pair.second)
                        answers(pair)
                    }}
                    if pairs.count>1 {
                        Button("Усі показані — різні операції") {allDifferent=true}.frame(minHeight:44).accessibilityIdentifier("qa.similar.separate.all")
                            .confirmationDialog("Позначити всі \(pairs.count) пар як різні операції?",isPresented:$allDifferent,titleVisibility:.visible) {
                                Button("Так, це різні операції") {s.markSeparate(pairs) {Task {await refresh();await s.refreshSimilar()}}}
                                Button("Скасувати",role:.cancel) {}
                            } message: {Text("Жоден запис не зміниться і не видалиться. Застосунок більше не питатиме про ці пари.")}
                    }
                    if pairs.count==100 {Text("Показано не більше 100 пар за один аналіз.").font(.caption)}
                }
                Section("Зміни ціни підписок · \(prices.count)") {
                    if prices.isEmpty {Text("Не знайдено за поточними правилами").foregroundStyle(.secondary)}
                    ForEach(prices) {price in
                        let masked=s.accountMasked(price.account) || s.privacyPolicy.maskedOperations.contains(price.currentID)
                        VStack(alignment:.leading,spacing:6) {
                            Text(finamiMerchantDisplay(price.merchant)).font(.headline)
                            Text(masked ? "••••" : currencyMoney(price.previous,price.currency)+" → "+currencyMoney(price.current,price.currency)).font(.subheadline)
                            row(price.currentID)
                        }
                    }
                    Text("Потрібні три щомісячні операції у категорії підписок зі стабільною попередньою ціною. Не гарантує виявлення всіх підписок.").font(.caption)
                }
            }
        }.finamiPage().navigationTitle("Перевірка операцій").task {await refresh()}.sheet(item:$edit){OpEditor(.saved($0))}
            .sheet(item:$choosing) {pair in
                if let both=pairOperations(pair) {
                    FinamiRepeatChoice(first:both.0,second:both.1,keep:{merge(pair,prefer:$0)},both:{separate(pair)})
                }
            }
            .confirmationDialog("Лишити одну операцію?",isPresented:Binding(get:{repeated != nil},set:{if !$0 {repeated=nil}}),titleVisibility:.visible,presenting:repeated) {pair in
                Button("Прибрати повтор",role:.destructive) {merge(pair)}
                Button("Скасувати",role:.cancel) {}
            } message: {_ in Text("Другий запис зникне, а залишок рахунку зміниться на його суму. Категорія, мітки й чек збережуться. Одразу після цього можна натиснути «Повернути».")}
    }
}

/// ПВ2 (owner, 2026-12-26): two records of one payment have different categories, receipts or names, so a person chooses the whole record.
private struct FinamiRepeatChoice: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    @Environment(\.dismiss) private var dismiss
    let first: Operation, second: Operation
    let keep: (String) -> Void, both: () -> Void
    @State private var chosen: String?
    private func details(_ o: Operation) -> String {
        var parts = [o.date.formatted(FinamiDateText.dayTime)]
        parts.append(o.bankKey != nil ? "з виписки" : o.captureSource != nil ? "з повідомлення" : "вручну")
        if !o.splitParts.isEmpty { parts.append("поділено на категорії") }
        if o.receiptID != nil { parts.append("є чек") }
        return parts.joined(separator: " · ")
    }
    private func card(_ o: Operation) -> some View {
        let on = chosen == o.id
        return Button { chosen = o.id } label: {
            HStack(spacing: 10) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? look.positive : look.muted).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(finamiOperationTitle(o, accounts: s.db.accounts)).font(.subheadline.weight(.semibold))
                    if o.kind.isReportCategory { Text(o.category.isEmpty ? "Без категорії" : o.category).font(.subheadline) }
                    Text(details(o)).font(.caption).foregroundStyle(look.muted)
                }.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                Text(s.operationAmountsMasked(o) ? "••••" : s.visibleMoney(o.amount)).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("qa.repeat.choice." + o.id)
    }
    var body: some View {
        NavigationStack {
            FinamiForm {
                Section {
                    card(first)
                    card(second)
                } footer: {
                    Text(first.receiptID != nil && second.receiptID != nil && first.receiptID != second.receiptID
                         ? "Лишиться чек вибраного запису. Інший чек у застосунку вже не відкриється, якщо не натиснути «Повернути» одразу."
                         : "Категорія й назва лишаться від вибраного запису. Залишок рахунку зміниться на суму повтору.")
                }
                Section {
                    Button { if let chosen { dismiss(); keep(chosen) } } label: { Text("Лишити цей").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }
                        .buttonStyle(.borderedProminent).disabled(chosen == nil).accessibilityIdentifier("qa.repeat.keep")
                    Button { dismiss(); both() } label: { Text("Лишити обидві").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }
                        .buttonStyle(.bordered).accessibilityIdentifier("qa.repeat.both")
                }
            }.finamiPage().navigationTitle("Який запис лишити?").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { dismiss() } } }
        }.presentationDetents([.medium, .large])
    }
}

struct FinamiNextInsightsView: View {
    @EnvironmentObject private var s:Store
    @Environment(\.finamiLook) private var look
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var opened:Date?
    @State private var end=Date()
    @State private var months=12
    private struct Query:Hashable {let version:UInt64;let end:Date;let months:Int;let hidden:Set<String>}
    @State private var computed:[FinamiMonthInsight]=[]
    @State private var applied:Query?
    private var query:Query {Query(version:s.financialRevision,end:Calendar.current.startOfDay(for:end),months:months,hidden:s.privacyPolicy.maskedOperations)}
    private func refresh(_ q:Query) async {
        let accounts=s.db.accounts, operations=s.db.operations, hidden=s.privacyPolicy.maskedOperations
        let cutoff=min(Date(),Calendar.current.date(byAdding:.day,value:1,to:q.end)?.addingTimeInterval(-0.001) ?? q.end)
        let rows=await Task.detached(priority:.userInitiated) {
            let allowed=Set(accounts.filter{$0.hideAmounts != true && $0.excludedFromTotals != true}.map(\.id))
            return finamiMonthInsights(operations.filter{allowed.contains($0.account) && !hidden.contains($0.id)},ending:cutoff,months:q.months)
        }.value
        guard !Task.isCancelled,query==q else{return}
        computed=rows;applied=q
    }
    // С3 (owner, 2026-12-23): months one under another; a touch opens what the row is made of.
    private func lookTable(_ data:[FinamiMonthInsight],ready:Bool)->some View {
        FinamiList {
            Section {FinamiLookSegments(options:[(3,"3"),(6,"6"),(12,"12"),(24,"24")],selection:$months,identifier:"qa.insights.months")}
                .listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(EdgeInsets(top:6,leading:0,bottom:6,trailing:0))
            if !ready {Section {ProgressView("Розрахунок…")}} else {
                Section {
                    if !typeSize.isAccessibilitySize {columns("Місяць","Доходи","Витрати","Разом").font(.caption).foregroundStyle(look.muted).accessibilityHidden(true)}
                    ForEach(Array(data.reversed())) {r in
                        Button {opened = opened==r.month ? nil:r.month} label:{line(month(r.month),r,dot:needsReview(r))}
                            .buttonStyle(.plain).accessibilityHint(opened==r.month ? "Згорнути":"Показати подробиці")
                        if opened==r.month {details(r)}
                    }
                    if let total=finamiInsightTotal(data) {line("Усього",total,dot:false).fontWeight(.semibold)}
                    else {Text("Сума завелика, щоб її показати.").font(.caption).foregroundStyle(look.muted)}
                } footer:{
                    VStack(alignment:.leading,spacing:4) {
                        if data.contains(where:{needsReview($0)}) {Text("\(Text("•").foregroundColor(look.warning)) є операції, які треба уточнити")}
                        Text("Округлено до гривні. Торкнись місяця, щоб побачити точні суми.")
                    }
                }
            }
            Section {
                DisclosureGroup("Як це рахується") {
                    DatePicker("До дати",selection:$end,in:...Date(),displayedComponents:.date)
                    Text(explanation).font(.caption)
                }
                NavigationLink("Історія позиції рахунків") { FinamiPositionHistoryView() }
            }
        }
    }
    private func needsReview(_ r:FinamiMonthInsight)->Bool {r.review>0 || r.uncategorized>0}
    private func month(_ date:Date)->String {
        let name=finamiSentenceCase(finamiLookMonthShort(date)), calendar=Calendar.current
        return calendar.isDate(date,equalTo:Date(),toGranularity:.year) ? name : name+" "+String(calendar.component(.year,from:date)%100)
    }
    private func number(_ minor:Int64,signed:Bool=false)->String {s.privateAmounts ? "••••" : finamiTableNumber(minor,signed:signed)}
    private func columns(_ title:String,_ income:String,_ expense:String,_ net:String,color:Color?=nil,dot:Bool=false)->some View {
        HStack(spacing:6) {
            HStack(spacing:4) {Text(title);if dot {Text("•").foregroundStyle(look.warning)}}.frame(maxWidth:.infinity,alignment:.leading)
            Text(income).frame(maxWidth:.infinity,alignment:.trailing)
            Text(expense).frame(maxWidth:.infinity,alignment:.trailing)
            Text(net).foregroundStyle(color ?? .primary).frame(maxWidth:.infinity,alignment:.trailing)
        }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
    }
    @ViewBuilder private func line(_ title:String,_ r:FinamiMonthInsight,dot:Bool)->some View {
        // The colour would tell the sign of a hidden sum.
        let color=s.privateAmounts ? look.muted : r.net<0 ? look.danger : look.positive
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment:.leading,spacing:4) {
                    Text(title+(dot ? " •":"")).fontWeight(.semibold)
                    LabeledContent("Доходи",value:number(r.income));LabeledContent("Витрати",value:number(r.expense))
                    LabeledContent("Разом") {Text(number(r.net,signed:true)).foregroundStyle(color)}
                }
            } else {columns(title,number(r.income),number(r.expense),number(r.net,signed:true),color:color,dot:dot)}
        }.font(.subheadline).frame(minHeight:44).contentShape(Rectangle()).accessibilityElement(children:.ignore)
            .accessibilityLabel("\(title): доходи \(number(r.income)), витрати \(number(r.expense)), разом \(number(r.net,signed:true))"+(dot ? ", є що уточнити":""))
    }
    @ViewBuilder private func details(_ r:FinamiMonthInsight)->some View {
        Group {
            LabeledContent("Доходи",value:s.visibleMoney(r.income))
            LabeledContent("Чисті витрати",value:s.visibleMoney(r.expense))
            LabeledContent("Чистий потік",value:s.visibleMoney(r.net))
            if r.refunds != 0 {LabeledContent("Повернення",value:s.visibleMoney(r.refunds))}
            if r.unclassifiedIn != 0 {LabeledContent("Неуточнені зарахування",value:s.visibleMoney(r.unclassifiedIn))}
            if r.unclassifiedOut != 0 {LabeledContent("Неуточнені списання",value:s.visibleMoney(r.unclassifiedOut))}
            LabeledContent("Операцій",value:"\(r.count)")
            if r.review>0 {LabeledContent("Треба уточнити",value:"\(r.review)")}
            if r.uncategorized>0 {LabeledContent("Витрат без категорії",value:"\(r.uncategorized)")}
        }.font(.footnote).padding(.leading,12)
    }
    private var explanation:String {"Розрахунок за історичною сумою UAH. Перекази, кредити та неуточнені надходження не є доходом. Приховані рахунки, оплати прихованих підписок і виключені рахунки не враховано."}
    var body:some View {
        let current=query, ready=applied==current, data=ready ? computed:[]
        lookTable(data,ready:ready).finamiPage().navigationTitle("Фінансові підсумки").task(id:current){await refresh(current)}
    }
}

struct FinamiPositionHistoryView:View {
    @EnvironmentObject private var s:Store
    @State private var months=12
    @State private var result:[FinamiHistoricalPosition]=[]
    @State private var running=false
    @State private var version:UInt64?
    private func refresh() async {
        running=true
        let accounts=s.db.accounts,operations=s.db.operations,rate=s.currentRate,count=months,v=s.financialRevision
        let ending=Date()
        let values=await Task.detached(priority:.userInitiated) {finamiHistoricalPositions(accounts:accounts,operations:operations,ending:ending,months:count,usdRate:rate)}.value
        if s.financialRevision==v && count==months {result=values;version=v}
        running=false
    }
    var body:some View {
        FinamiList {
            Section("Розрахунок") {
                Picker("Місяців",selection:$months){Text("3").tag(3);Text("6").tag(6);Text("12").tag(12);Text("24").tag(24)}.pickerStyle(.segmented).onChange(of:months){_ in version=nil;result=[]}
                Text("Історична позиція рахунків за записами Finami. USD оцінено за одним поточним курсом; це не історичний курс. Початкові залишки можуть включатися до дат до фактичного відкриття рахунка, якщо дата відкриття невідома. Розстрочки й зовнішні зобов’язання тут окремо не віднімаються, щоб не подвоїти борг. Приховані та виключені рахунки не враховано.").font(.caption)
                Button("Розрахувати") {Task {await refresh()}}.disabled(running || s.privateAmounts)
                if running {ProgressView()}
                if s.privateAmounts {Text("Суми приховано.").font(.caption)}
                if let version,version != s.financialRevision {Text("База змінилася. Повтори розрахунок.").foregroundStyle(Color.finamiWarning)}
            }
            if !s.privateAmounts,version==s.financialRevision,!result.isEmpty {
                Section("Чиста позиція рахунків") {
                    Chart {ForEach(result){point in LineMark(x:.value("Дата",point.date),y:.value("UAH",Double(point.net)/100)).foregroundStyle(Color.accentColor)}}.frame(height:160)
                }
                ForEach(Array(result.reversed())) {point in
                    Section(monthName(point.date)) {
                        LabeledContent("Власні кошти",value:s.visibleMoney(point.own))
                        LabeledContent("Борг на рахунках",value:s.visibleMoney(point.debt))
                        LabeledContent("Чиста позиція",value:s.visibleMoney(point.net))
                        if point.omitted>0 {Text("Не враховано рахунків без курсу: \(point.omitted)").font(.caption).foregroundStyle(Color.finamiWarning)}
                    }
                }
            }
        }.finamiPage().navigationTitle("Історія рахунків")
    }
}
