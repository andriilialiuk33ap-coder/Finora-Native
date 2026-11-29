import SwiftUI

// Layout and appearance are selected independently. Existing presets remain available.
struct FinamiApprovedDesignStudio: View {
    @EnvironmentObject private var s: Store
    @State private var chosen: FinamiDesign = .darkClassic
    @State private var pro = false
    @State private var initialized = false
    @State private var applied = false
    private var current: AppearancePreferences { s.db.preferences ?? .init() }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Компонування").font(.headline)
                Picker("Компонування", selection: $pro) {
                    Text("Основний").tag(false)
                    Text("Новий Pro").tag(true)
                }.pickerStyle(.segmented)
                Text(pro ? "Аналітика, щільні таблиці та модульні блоки" : "Вертикальний огляд і прості списки").font(.caption).foregroundStyle(.secondary)
                Text("Оформлення").font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140))], spacing: 12) {
                    ForEach(FinamiDesign.approved) { design in
                        Button { chosen = design; applied = false } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                FinamiDesignPreview(design: design)
                                Label(design == .darkClassic ? "Original" : design.rawValue, systemImage: chosen == design ? "checkmark.circle.fill" : "circle")
                                    .font(.subheadline.weight(.semibold))
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }.buttonStyle(.plain).accessibilityAddTraits(chosen == design ? .isSelected : [])
                    }
                }
                Text("Попередній перегляд · демонстраційні дані").font(.caption).foregroundStyle(.secondary)
                preview.environment(\.colorScheme, chosen.scheme ?? .light)
                Button {
                    applied = s.changeAppearance { p in
                        p.applyFinamiDesign(chosen.rawValue)
                        p.simpleHome = false
                        p.designDashboard = pro ? "analytics" : "premium"
                        p.setDesignStyle(pro ? "compactLedger" : "classicPremium", for: "operations")
                        p.setDesignStyle(pro ? "analyticsBento" : "original", for: "reports")
                        p.modernCompactSpacing = pro
                        if chosen == .darkClassic {
                            p.cardTemplate = "За дизайном"; p.designLowEffects = true; p.designLayout = "cards"; p.modernAccountGrid = false
                        }
                    }
                } label: { Text("Застосувати дизайн").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent)
                if applied { Label("Оформлення застосовано", systemImage: "checkmark.circle").font(.caption) }
                Text("Фінансові дані та налаштування приватності не змінюються. Блоки головної зберігаються.").font(.caption).foregroundStyle(.secondary)
            }.padding()
        }.navigationTitle("Finami Studio").onAppear {
            guard !initialized else { return }; initialized = true
            if let design = FinamiDesign(rawValue: current.design ?? "Dark Classic"), FinamiDesign.approved.contains(design) { chosen = design }
            pro = current.designDashboard == "analytics"
        }.onChange(of: pro) { _ in applied = false }
    }
    private var preview: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Finami · " + (pro ? "Контроль і аналітика" : "Огляд")).font(.headline)
            if pro && chosen == .auroraGlass {
                HStack { metric("Власні кошти", "84 650 ₴"); metric("Витрати місяця", "23 480 ₴") }
            } else {
                VStack(alignment:.leading,spacing:12) {
                    Text("Власні кошти").font(.caption)
                    Text("84 650 ₴").font(.largeTitle.bold()).monospacedDigit()
                    if pro { HStack { metric("Доходи", "34 600 ₴"); metric("Витрати", "23 480 ₴") } }
                    else { metric("Витрати місяця", "23 480 ₴") }
                }.foregroundStyle(chosen == .finamiCrimson ? Color.white : Color.primary).modifier(FinamiConceptPanel(design:chosen,hero:true))
            }
            if chosen == .bentoFocus && pro {
                HStack { metric("Рахунки", "2"); metric("Підписки", "3") }
            }
            Label("Наступний платіж · 3 850 ₴", systemImage: "calendar").font(.subheadline)
            Divider()
            Text("Категорії та ліміти").font(.headline)
            if pro { HStack { Text("Категорія"); Spacer(); Text("Ліміт"); Text("Сума") }.font(.caption2).foregroundStyle(.secondary) }
            ForEach(["Їжа та напої", "Транспорт", "Підписки"], id: \.self) { name in
                VStack(alignment: .leading, spacing: 5) {
                    HStack { Text(name); Spacer(); if pro { Text("84%").foregroundStyle(.secondary) }; Text("2 450 ₴").monospacedDigit() }.font(.caption)
                    if pro { ProgressView(value: 0.84).tint(chosen.tint) }
                }
            }
            Divider()
            Text("Журнал операцій").font(.headline)
            HStack { Text("YouTube Premium"); Spacer(); if pro { Text("Privat").foregroundStyle(.secondary) }; Text("−179 ₴") }.font(.caption)
        }.padding(14).foregroundStyle(chosen.scheme == .dark ? Color.white : Color.black)
            .background(finamiDesignSurface(chosen, scheme: chosen.scheme ?? .light), in: RoundedRectangle(cornerRadius: chosen.corner))
    }
    private func metric(_ title: String, _ amount: String) -> some View {
        VStack(alignment: .leading, spacing: 6) { Text(title).font(.caption); Text(amount).font(.title3.bold()).monospacedDigit().minimumScaleFactor(0.65) }
            .frame(maxWidth: .infinity, alignment: .leading).padding(10).background(chosen.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
    }
}
