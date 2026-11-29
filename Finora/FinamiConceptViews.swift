import SwiftUI

// Presentation only. The existing Store remains the sole financial authority.
struct FinamiConceptPanel: ViewModifier {
    let design: FinamiDesign
    var hero = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    func body(content: Content) -> some View {
        content.padding(hero ? 20 : 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                let shape = RoundedRectangle(cornerRadius: design == .bentoFocus ? 18 : 23)
                if hero && design == .finamiCrimson {
                    shape.fill(LinearGradient(colors: [Color(red:0.53,green:0.04,blue:0.21), design.tint], startPoint:.topLeading,endPoint:.bottomTrailing))
                } else if design == .auroraGlass && !reduceTransparency {
                    shape.fill(.regularMaterial).overlay { shape.fill(LinearGradient(colors:[Color.cyan.opacity(0.10),Color.purple.opacity(0.13)],startPoint:.topLeading,endPoint:.bottomTrailing)) }
                } else { shape.fill(finamiDesignSurface(design,scheme:scheme)) }
            }
            .overlay { RoundedRectangle(cornerRadius: design == .bentoFocus ? 18 : 23).strokeBorder(design.tint.opacity(0.16),lineWidth:1).allowsHitTesting(false) }
    }
}

struct FinamiConceptJournalRow: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiMask) private var masked
    @Environment(\.dynamicTypeSize) private var typeSize
    let operation: Operation
    let design: FinamiDesign
    let pro: Bool
    private var amount: String {
        if masked || s.operationAmountsMasked(operation) { return "••••" }
        return (operation.kind == .transfer ? "" : operation.kind.incoming ? "+" : "−") + money(operation.amount)
    }
    private var merchant: some View {
        HStack(spacing: 7) {
            FinamiBrandTile(name:operation.note,icon:finamiOperationIcon(operation),tint:design.tint,side:32,merchantsOnly:true)
            VStack(alignment:.leading,spacing:3) {
                Text(operation.note.isEmpty ? operation.category : finamiMerchantDisplay(operation.note)).font(.subheadline.weight(.semibold))
                Text(operation.date.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Locale(identifier:"uk_UA")))).font(.caption2).foregroundStyle(.secondary)
                if !pro || typeSize.isAccessibilitySize { Text(operation.category + " · " + s.accountName(operation.account)).font(.caption2).foregroundStyle(.secondary) }
                else { Text(operation.category).font(.caption2).foregroundStyle(.secondary) }
                if !pro { Text(operation.sourceLabel).font(.caption2).foregroundStyle(.secondary) }
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    private var amountLabel: some View {
        VStack(alignment:.trailing,spacing:3) {
            Text(amount).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(operation.kind.incoming ? Color.green : Color.primary).fixedSize(horizontal:false,vertical:true)
            if let n = operation.originalAmount, let code = operation.originalCurrency, code != "UAH" {
                Text(masked || s.operationAmountsMasked(operation) ? "••••" : s.visibleMoney(n,code)).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
    var body: some View {
        if pro && !typeSize.isAccessibilitySize {
            HStack(alignment:.center,spacing:6) {
                merchant
                VStack(alignment:.leading,spacing:4) {
                    Text(operation.displayKindTitle).font(.caption2.weight(.medium)).padding(4).background(design.tint.opacity(0.10),in:Capsule())
                    Text(s.accountName(operation.account)).font(.caption2).foregroundStyle(.secondary)
                }.frame(width:80,alignment:.leading)
                amountLabel.frame(minWidth:64,alignment:.trailing)
            }.frame(minHeight:52)
        } else if typeSize.isAccessibilitySize {
            VStack(alignment:.leading,spacing:6) { merchant; amountLabel }
        } else { HStack { merchant; amountLabel }.frame(minHeight:48) }
    }
}

// A separate dashboard composition, preserving the user's enabled blocks and their order.
struct FinamiConceptDashboard: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dynamicTypeSize) private var typeSize
    let design: FinamiDesign
    let pro: Bool
    let date: Date
    let items: [DashboardItem]
    @State private var edit: Operation?
    private var metrics: FinamiDashboardMetrics { s.dashboardMetrics(date) }
    private var aggregateMasked: Bool { s.privateAmounts || s.db.accounts.contains { $0.hideAmounts == true } || !(s.db.preferences?.designHiddenSubscriptions ?? []).isEmpty }
    private func masked(_ item: DashboardItem) -> Bool { aggregateMasked || item.hideAmounts == true }
    private func value(_ n: Int64, _ item: DashboardItem) -> String { masked(item) ? "••••" : s.displayed(n) }
    private func toggle(_ item: DashboardItem) {
        s.changeAppearance { p in var ids = Set(p.collapsedDashboard ?? []); if !ids.insert(item.id).inserted { ids.remove(item.id) }; p.collapsedDashboard = ids.sorted() }
    }
    private func header(_ item: DashboardItem, _ title: String) -> some View {
        HStack {
            Button { toggle(item) } label: { Label(title,systemImage:item.kind.icon).font(.headline).frame(maxWidth:.infinity,alignment:.leading) }.buttonStyle(.plain).accessibilityLabel("Згорнути " + item.kind.title)
            Button { s.change { d in var all = DashboardItem.merged(d.dashboard); if let i = all.firstIndex(where:{$0.id == item.id}) { all[i].hideAmounts = !(all[i].hideAmounts ?? false) }; d.dashboard = all } } label: { Image(systemName:masked(item) ? "eye.slash" : "eye").frame(width:44,height:44) }.buttonStyle(.plain).disabled(aggregateMasked).accessibilityIdentifier("qa.dashboard.hide." + item.id).accessibilityLabel("Показати або приховати суми блоку")
        }
    }
    private func metric(_ title: String, _ number: Int64, _ item: DashboardItem, _ tint: Color) -> some View {
        VStack(alignment:.leading,spacing:7) { Text(title).font(.caption); Text(value(number,item)).font(.title3.bold()).monospacedDigit().minimumScaleFactor(0.65) }.frame(maxWidth:.infinity,alignment:.leading).padding(11).background(tint.opacity(0.12),in:RoundedRectangle(cornerRadius:13))
    }
    @ViewBuilder private func flows(_ item: DashboardItem) -> some View {
        if s.db.preferences?.showIncome == true { metric("Доходи місяця",metrics.income,item,.green) }
        if s.db.preferences?.showExpenses != false { metric("Витрати місяця",metrics.expense,item,.pink) }
    }
    @ViewBuilder private func capital(_ item: DashboardItem) -> some View {
        if pro && design == .auroraGlass && !typeSize.isAccessibilitySize {
            VStack(alignment:.leading,spacing:10) {
                header(item,"Фінансовий огляд")
                HStack(alignment:.top,spacing:9) {
                    VStack(alignment:.leading,spacing:8) {
                        Text("Власні кошти").font(.caption.weight(.medium))
                        Text(value(s.totalOwnFunds,item)).font(.title2.bold()).monospacedDigit().minimumScaleFactor(0.6)
                        Text("Без кредитних коштів").font(.caption2).foregroundStyle(.secondary)
                    }.modifier(FinamiConceptPanel(design:design))
                    if s.db.preferences?.showExpenses != false {
                        VStack(alignment:.leading,spacing:8) {
                            Text("Витрати місяця").font(.caption.weight(.medium))
                            Text(value(metrics.expense,item)).font(.title2.bold()).monospacedDigit().minimumScaleFactor(0.6)
                            Image(systemName:"chart.bar.xaxis").foregroundStyle(design.tint).accessibilityHidden(true)
                        }.modifier(FinamiConceptPanel(design:design))
                    }
                }
                if s.db.preferences?.showIncome == true { metric("Доходи місяця",metrics.income,item,.green) }
            }
        } else {
        VStack(alignment:.leading,spacing:12) {
            header(item,"Власні кошти")
            Text(value(s.totalOwnFunds,item)).font(.system(.largeTitle,design:.rounded).weight(.bold)).monospacedDigit().minimumScaleFactor(0.6)
            Text("Без кредитних коштів").font(.caption)
            if pro && !typeSize.isAccessibilitySize { HStack(alignment:.top,spacing:9) { flows(item) } }
            else { VStack(alignment:.leading,spacing:8) { flows(item) } }
        }.foregroundStyle(design == .finamiCrimson ? Color.white : Color.primary).modifier(FinamiConceptPanel(design:design,hero:true))
        }
    }
    private func categories(_ item: DashboardItem) -> some View {
        let groups = metrics.categories.filter { item.categorySelection?.contains($0.key) ?? true }
        let count = max(1,min(30,item.categoryCount ?? (item.size == .large ? 10 : 4)))
        let visible = Array(groups.prefix(count))
        let total = groups.reduce(Int64(0)) { $0 + $1.value }
        return VStack(alignment:.leading,spacing:11) {
            header(item,pro ? "Категорії та ліміти" : "Категорії витрат")
            if pro { HStack { Text("КАТЕГОРІЯ / ЛІМІТ"); Spacer(); Text("СУМА") }.font(.caption2.weight(.semibold)).foregroundStyle(.secondary) }
            if groups.isEmpty { Text("Немає витрат за період").font(.caption).foregroundStyle(.secondary) }
            else {
                Text(value(item.categorySelection == nil ? metrics.expense : total,item)).font(.title2.bold()).monospacedDigit()
                if design == .bentoFocus && !masked(item) && s.db.preferences?.noCharts == false && total > 0 {
                    GeometryReader { geo in
                        HStack(spacing:0) {
                            ForEach(Array(visible.enumerated()),id:\.element.key) { entry in
                                Rectangle().fill([Color.teal,.green,.mint,.cyan,.indigo][entry.offset % 5]).frame(width:geo.size.width * CGFloat(Double(entry.element.value)/Double(total)))
                            }
                            Spacer(minLength:0)
                        }.background(Color.secondary.opacity(0.12)).clipShape(Capsule())
                    }.frame(height:9).accessibilityHidden(true)
                }
            }
            ForEach(visible,id:\.key) { entry in
                VStack(alignment:.leading,spacing:6) {
                    HStack(alignment:.top,spacing:8) {
                        Image(systemName:finamiCategoryDisplayIcon(entry.key,kind:.expense)).foregroundStyle(design.tint).frame(width:24)
                        Text(entry.key).font(.subheadline.weight(.medium)); Spacer(minLength:4)
                        Text(value(entry.value,item)).font(.subheadline.weight(.semibold)).monospacedDigit().minimumScaleFactor(0.65)
                    }
                    if pro && !masked(item), let limit = s.db.limits[entry.key], limit > 0 {
                        HStack { Text("Ліміт " + s.visibleMoney(limit)); Spacer(); Text((Double(entry.value)/Double(limit)).formatted(.percent.precision(.fractionLength(0)))) }.font(.caption2).foregroundStyle(.secondary)
                        if s.db.preferences?.noCharts == false { ProgressView(value:min(1,max(0,Double(entry.value)/Double(limit)))).tint(entry.value > limit ? .red : design.tint) }
                    }
                }.padding(.vertical,3)
                if entry.key != visible.last?.key { Divider() }
            }
            if groups.count > visible.count { Text("Показано найбільші категорії").font(.caption).foregroundStyle(.secondary) }
        }.modifier(FinamiConceptPanel(design:design))
    }
    private func journal(_ item: DashboardItem) -> some View {
        let rows = Array(metrics.recent.prefix(item.size == .large ? 5 : 2))
        return VStack(alignment:.leading,spacing:8) {
            header(item,"Журнал операцій")
            if pro && !typeSize.isAccessibilitySize { HStack(spacing:6) { Text("ОПЕРАЦІЯ").frame(maxWidth:.infinity,alignment:.leading); Text("ТИП / РАХУНОК").frame(width:80,alignment:.leading); Text("СУМА").frame(minWidth:64,alignment:.trailing) }.font(.caption2).foregroundStyle(.secondary) }
            if rows.isEmpty { Text("Немає операцій").font(.caption).foregroundStyle(.secondary) }
            ForEach(rows) { operation in
                Button { edit = operation } label: { FinamiConceptJournalRow(operation:operation,design:design,pro:pro).environment(\.finamiMask,item.hideAmounts == true) }.buttonStyle(.plain)
                if operation.id != rows.last?.id { Divider() }
            }
        }.modifier(FinamiConceptPanel(design:design))
    }
    @ViewBuilder private func block(_ item: DashboardItem) -> some View {
        Group {
            if (s.db.preferences?.collapsedDashboard ?? []).contains(item.id) || item.size == .small { DashboardTile(item:item,date:date) }
            else if item.kind == .ownFunds { capital(item) }
            else if item.kind == .categories { categories(item) }
            else if item.kind == .recent { journal(item) }
            else { DashboardTile(item:item,date:date) }
        }.environment(\.finamiMask,masked(item)).accessibilityIdentifier("qa.dashboard.tile." + item.id)
    }
    private var groups: [[DashboardItem]] {
        var result: [[DashboardItem]] = []
        for item in items {
            let modular = pro && design == .bentoFocus && !typeSize.isAccessibilitySize && [.cashflow,.statistics,.budget,.subscriptions,.installments,.savings,.fees].contains(item.kind)
            if modular, let last = result.last, last.count == 1, !(s.db.preferences?.collapsedDashboard ?? []).contains(item.id), !(s.db.preferences?.collapsedDashboard ?? []).contains(last[0].id), [.cashflow,.statistics,.budget,.subscriptions,.installments,.savings,.fees].contains(last[0].kind) { result[result.count-1].append(item) }
            else { result.append([item]) }
        }
        return result
    }
    var body: some View {
        VStack(spacing:12) {
            ForEach(groups.indices,id:\.self) { index in
                HStack(alignment:.top,spacing:10) { ForEach(groups[index]) { item in block(item) } }
            }
        }.sheet(item:$edit) { OpEditor(original:$0) }
    }
}

struct FinamiAdaptiveConceptPanel: ViewModifier {
    @EnvironmentObject private var s: Store
    let tint: Color
    let padding: CGFloat
    var template: String? = nil
    @ViewBuilder func body(content: Content) -> some View {
        if let design = FinamiDesign(rawValue:s.db.preferences?.design ?? ""), [.finamiCrimson,.auroraGlass,.bentoFocus].contains(design), template == nil {
            content.modifier(FinamiConceptPanel(design:design))
        } else {
            content.padding(padding).frame(maxWidth:.infinity,alignment:.leading).modifier(FinamiCardStyle(tint:tint,template:template))
        }
    }
}
