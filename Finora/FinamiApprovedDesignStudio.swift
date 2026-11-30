import SwiftUI

// Layout and appearance are selected independently. Existing presets remain available.
struct FinamiStudioConfiguratorContent: View {
    @EnvironmentObject private var s: Store
    @Binding var chosen: FinamiDesign
    @Binding var pro: Bool
    @Binding var applied: Bool
    var embedded = false

    var body: some View {
        VStack(alignment: .leading, spacing: embedded ? 14 : 16) {
            if embedded {
                Text("Студія дизайну").font(.title3.bold())
                Text("Обери компонування, стиль і переглянь результат.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text("Компонування").font(.headline)
            Picker("Компонування", selection: $pro) {
                Text("Основний").tag(false)
                Text("Новий Pro").tag(true)
            }
            .pickerStyle(.segmented)

            Text(pro ? "Аналітика, щільні таблиці та модульні блоки" : "Вертикальний огляд і прості списки")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("Оформлення").font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: embedded ? 150 : 140), spacing: 12)], spacing: 12) {
                ForEach(FinamiDesign.approved) { design in
                    Button {
                        chosen = design
                        applied = false
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            FinamiDesignPreview(design: design)
                            HStack(spacing: 8) {
                                Circle().fill(design.tint).frame(width: 10, height: 10)
                                Text(design == .darkClassic ? "Original · Classic" : design.rawValue)
                                    .font(.subheadline.weight(.semibold))
                                Spacer(minLength: 6)
                                Image(systemName: chosen == design ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(chosen == design ? design.tint : .secondary)
                            }
                            Text(studioCaption(for: design))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(chosen == design ? design.tint.opacity(0.85) : .clear, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(chosen == design ? .isSelected : [])
                }
            }

            Text("Попередній перегляд · демонстраційні дані")
                .font(.caption)
                .foregroundStyle(.secondary)
            preview
                .environment(\.colorScheme, chosen.scheme ?? .light)

            Button(action: apply) {
                Text("Застосувати дизайн")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)

            if applied {
                Label("Оформлення застосовано", systemImage: "checkmark.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text("Фінансові дані, приватність, рахунки й операції не змінюються. Змінюється лише вигляд і компоновка екранів.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func apply() {
        applied = s.changeAppearance { p in
            let previousAccent = p.designAccent
            let previousMode = p.mode
            let previousFont = p.font
            p.applyFinamiDesign(chosen.rawValue)
            if let previousAccent { p.selectFinamiAccent(previousAccent) }
            if ["preset", "system", "light", "dark"].contains(previousMode) { p.mode = previousMode }
            if chosen.isOriginalNext && previousMode == "system" { p.mode = "preset" }
            if ["preset", "default", "rounded", "serif", "monospaced"].contains(previousFont) { p.font = previousFont }
            p.simpleHome = false
            p.designDashboard = pro ? "analytics" : "premium"
            p.setDesignStyle(pro ? "compactLedger" : "classicPremium", for: "operations")
            p.setDesignStyle(pro ? "analyticsBento" : "original", for: "reports")
            p.modernCompactSpacing = pro
            if chosen.isOriginalNext {
                p.setDesignStyle("bankingPro", for: "editor")
                p.setDesignStyle("timelineProgressPro", for: "installments")
                p.setDesignStyle("premiumCards", for: "subscriptions")
                p.setDesignStyle(pro ? "analyticsBento" : "financePro", for: "reports")
                p.setDesignStyle("calendarPro", for: "calendar")
                p.setDesignChart("Donut", block: "categories")
                p.setDesignChart("Bar Chart", block: "periods")
            }
            if chosen == .darkClassic {
                p.cardTemplate = "За дизайном"
                p.designLowEffects = true
                p.designLayout = "cards"
                p.modernAccountGrid = false
            }
        }
    }

    private func studioCaption(for design: FinamiDesign) -> String {
        switch design {
        case .darkClassic: return "Поточний базовий вигляд без агресивного редизайну"
        case .finamiCrimson: return "Фірмовий контрастний стиль з теплим акцентом"
        case .auroraGlass: return "Скляні поверхні, м’які бліки та сучасний вигляд"
        case .bentoFocus: return "Модульні картки, чітка ієрархія й акцент на блоках"
        default: return design.description
        }
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Finami · " + (pro ? "Контроль і аналітика" : "Огляд"))
                .font(.headline)
            if (pro && chosen == .auroraGlass) || chosen == .sapphireBlue {
                HStack { metric("Власні кошти", "84 650 ₴"); metric("Витрати місяця", "23 480 ₴") }
            } else {
                VStack(alignment:.leading,spacing:12) {
                    Text("Власні кошти").font(.caption)
                    Text("84 650 ₴").font(.largeTitle.bold()).monospacedDigit()
                    if pro { HStack { metric("Доходи", "34 600 ₴"); metric("Витрати", "23 480 ₴") } }
                    else { metric("Витрати місяця", "23 480 ₴") }
                }
                .foregroundStyle(chosen == .finamiCrimson ? Color.white : Color.primary)
                .modifier(FinamiConceptPanel(design:chosen,hero:true,previewAccent:chosen.tint))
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
        }
        .padding(14)
        .foregroundStyle(chosen.scheme == .dark ? Color.white : Color.black)
        .background(finamiDesignSurface(chosen, scheme: chosen.scheme ?? .light), in: RoundedRectangle(cornerRadius: chosen.corner))
    }

    private func metric(_ title: String, _ amount: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption)
            Text(amount).font(.title3.bold()).monospacedDigit().minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(chosen.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
    }
}

struct FinamiApprovedDesignStudio: View {
    @EnvironmentObject private var s: Store
    @State private var chosen: FinamiDesign = .darkClassic
    @State private var pro = false
    @State private var initialized = false
    @State private var applied = false

    var body: some View {
        ScrollView {
            FinamiStudioConfiguratorContent(chosen: $chosen, pro: $pro, applied: $applied)
                .padding()
        }
        .navigationTitle("Finami Studio")
        .onAppear { initializeIfNeeded() }
        .onChange(of: chosen) { _ in applied = false }
        .onChange(of: pro) { _ in applied = false }
    }

    private func initializeIfNeeded() {
        guard !initialized else { return }
        initialized = true
        let current = s.db.preferences ?? .init()
        if let design = FinamiDesign(rawValue: current.design ?? "Dark Classic"), FinamiDesign.approved.contains(design) {
            chosen = design
        }
        pro = current.designDashboard == "analytics"
    }
}
