import SwiftUI
import PhotosUI
import UIKit

// User-supplied images stay local; built-in graphic icons are original illustrations, not official logos.
struct FinamiBrandTile: View {
    var name: String
    var icon: String
    var tint: Color
    var side: CGFloat
    var banksOnly = false
    var merchantsOnly = false
    var paymentStyle = false
    /// 2026-12-10: a category emoji drawn in place of the symbol when no logo matches.
    var emoji: String? = nil
    /// 2026-12-10: a coloured tile with the first letter of the name when no logo matches (subscriptions).
    var letterFallback = false
    @AppStorage("finami.brand.enabled") private var enabled = true
    private static let letterColors: [Color] = [.blue, .purple, .pink, .orange, .teal, .green, .indigo, .red]
    var body: some View {
        if enabled, let brand = FinamiBrand.match(name, banksOnly: banksOnly, merchantsOnly: merchantsOnly) {
            FinamiBrandImage(brand: brand, side: side)
        } else if let emoji {
            Text(emoji).font(.system(size: side * 0.52)).frame(width: side, height: side)
                .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: side * 0.24, style: .continuous)).accessibilityHidden(true)
        } else if letterFallback {
            let color = Self.letterColors[finamiStableSlot(name, count: Self.letterColors.count)]
            Text(finamiNameInitial(name)).font(.system(size: side * 0.44, weight: .semibold, design: .rounded)).foregroundStyle(color)
                .frame(width: side, height: side).background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: side * 0.24, style: .continuous)).accessibilityHidden(true)
        } else if paymentStyle {
            FinamiPaymentGlyph(icon: icon, tint: tint, side: side)
        } else {
            FinamiIconTile(icon: icon, tint: tint, side: side)
        }
    }
}
/// 2026-12-10 (approved mock-up): a subscription can have its own photo, kept on this device only, like a brand photo.
/// Without one it falls back to the brand logo or a letter tile. The ledger is not touched.
struct FinamiSubscriptionTile: View {
    let id: String
    let name: String
    let tint: Color
    let side: CGFloat
    @AppStorage private var imageData: Data
    init(id: String, name: String, tint: Color, side: CGFloat) {
        self.id = id; self.name = name; self.tint = tint; self.side = side
        _imageData = AppStorage(wrappedValue: Data(), finamiSubscriptionPhotoKey(id))
    }
    var body: some View {
        if !imageData.isEmpty, let image = FinamiImageCache.shared.image(imageData) {
            Image(uiImage: image).resizable().scaledToFill().frame(width: side, height: side)
                .clipShape(RoundedRectangle(cornerRadius: side * 0.24, style: .continuous)).accessibilityHidden(true)
        } else {
            FinamiBrandTile(name: name, icon: "repeat", tint: tint, side: side, merchantsOnly: true, letterFallback: true)
        }
    }
}
func finamiSubscriptionPhotoKey(_ id: String) -> String { "finami.subscription.image." + id }
/// The «Фото» row of the subscription editor.
struct FinamiSubscriptionPhotoRow: View {
    let id: String
    let name: String
    @AppStorage private var imageData: Data
    @State private var selection: PhotosPickerItem?
    @State private var failure = false
    init(id: String, name: String) {
        self.id = id; self.name = name
        _imageData = AppStorage(wrappedValue: Data(), finamiSubscriptionPhotoKey(id))
    }
    var body: some View {
        HStack(spacing: 12) {
            FinamiSubscriptionTile(id: id, name: name, tint: .accentColor, side: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(imageData.isEmpty ? "Своє фото" : "Фото підписки")
                // The photo is not part of the backup, so the row says so.
                Text("Лише на цьому iPhone, без резервної копії").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            PhotosPicker(selection: $selection, matching: .images) { Image(systemName: "photo").frame(minWidth: 44, minHeight: 44) }
                .accessibilityLabel("Обрати фото підписки").accessibilityIdentifier("qa.subscription.photo")
            if !imageData.isEmpty {
                Button(role: .destructive) { selection = nil; imageData = Data() } label: { Image(systemName: "trash").frame(minWidth: 44, minHeight: 44) }.accessibilityLabel("Прибрати фото підписки")
            }
        }.buttonStyle(.borderless).onChange(of: selection) { item in
            guard let item else { return }
            Task { @MainActor in
                do {
                    guard let data = try await item.loadTransferable(type: Data.self), let jpg = finamiThumbnailJPEG(data, maxPixels: 256) else { if selection == item { failure = true; selection = nil }; return }
                    guard selection == item else { return }
                    imageData = jpg
                } catch { if selection == item { failure = true } }
                if selection == item { selection = nil }
            }
        }.alert("Не вдалося відкрити зображення", isPresented: $failure) { Button("Гаразд", role: .cancel) {} }
    }
}
/// 2026-12-10: the same category always gets the same colour on the home tiles.
func finamiCategoryTint(_ category: String) -> Color {
    let colors: [Color] = [.orange, .green, .blue, .pink, .purple, .teal, .indigo, .red, .mint, .brown]
    if finamiCategorySymbol(category) == "questionmark" { return .gray }
    return colors[finamiStableSlot(category, count: colors.count)]
}
private struct FinamiBrandImage: View {
    let brand: FinamiBrand
    let side: CGFloat
    @AppStorage private var imageData: Data
    init(brand: FinamiBrand, side: CGFloat) {
        self.brand = brand; self.side = side
        _imageData = AppStorage(wrappedValue: Data(), "finami.brand.image." + brand.rawValue)
    }
    var body: some View {
        Group {
            if !imageData.isEmpty, let image = FinamiImageCache.shared.image(imageData) {
                Image(uiImage: image).resizable().scaledToFit().padding(3).background(Color(uiColor: .secondarySystemBackground))
            } else {
                Image("Brand-" + brand.rawValue).resizable().scaledToFit()
            }
        }.frame(width: side, height: side).clipShape(RoundedRectangle(cornerRadius: side * 0.24)).accessibilityHidden(true)
    }
}
struct FinamiBrandSettings: View {
    @AppStorage("finami.brand.enabled") private var enabled = true
    @State private var query = ""
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        Group {
            if !typeSize.isAccessibilitySize { studioGrid }
            else { list }
        }.finamiPage().navigationTitle("Значки банків і сервісів").searchable(text: $query, prompt: "Банк або сервіс")
    }
    private var studioGrid: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                NavigationLink("Мої банки") { FinamiCustomBanks() }
                Toggle("Автоматичні бренд-іконки", isOn: $enabled).padding(12).background { FinamiSurfaceShape(cornerRadius: 14) }
                ForEach(FinamiBrand.Group.allCases, id: \.self) { group in
                    let brands = FinamiBrand.allCases.filter { $0.group == group && $0.matchesSearch(query) }
                    if !brands.isEmpty {
                        Text(group.rawValue).font(.headline).accessibilityAddTraits(.isHeader)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 8)], spacing: 14) {
                            ForEach(brands) { brand in
                                NavigationLink {
                                    FinamiList { FinamiBrandSettingRow(brand: brand) }.finamiPage().navigationTitle(brand.name)
                                } label: {
                                    VStack(spacing: 6) {
                                        FinamiBrandImage(brand: brand, side: 48)
                                        Text(brand.name).font(.caption).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                                    }.frame(maxWidth: .infinity, minHeight: 78).contentShape(Rectangle())
                                }.buttonStyle(.plain).accessibilityLabel(brand.name)
                            }
                        }
                    }
                }
                if !FinamiBrand.allCases.contains(where: { $0.matchesSearch(query) }) { Text("Нічого не знайдено").foregroundStyle(.secondary) }
                Text("Вибери бренд, щоб змінити або повернути його локальну іконку.").font(.caption).foregroundStyle(.secondary)
            }.padding(16)
        }
    }
    private var list: some View {
        FinamiList {
            Section { Toggle("Автоматичні бренд-іконки", isOn: $enabled); NavigationLink("Мої банки") { FinamiCustomBanks() } }
            ForEach(FinamiBrand.Group.allCases, id: \.self) { group in
                let brands = FinamiBrand.allCases.filter { $0.group == group && $0.matchesSearch(query) }
                if !brands.isEmpty {
                    Section(group.rawValue) {
                        ForEach(brands) { brand in FinamiBrandSettingRow(brand: brand) }
                    }
                }
            }
            if !FinamiBrand.allCases.contains(where: { $0.matchesSearch(query) }) {
                Text("Нічого не знайдено").foregroundStyle(.secondary)
            }
            Section { Text("Вбудовані графічні іконки працюють без інтернету. Можна додати власне зображення кожного бренду. Зберігається лише на цьому пристрої; фінансовий облік не змінюється.").font(.caption).foregroundStyle(.secondary) }
        }
    }
}
private struct FinamiBrandSettingRow: View {
    let brand: FinamiBrand
    @AppStorage private var imageData: Data
    @State private var selection: PhotosPickerItem?
    @State private var failure = false
    init(brand: FinamiBrand) {
        self.brand = brand
        _imageData = AppStorage(wrappedValue: Data(), "finami.brand.image." + brand.rawValue)
    }
    var body: some View {
        HStack {
            FinamiBrandImage(brand: brand, side: 44)
            Text(brand.name)
            Spacer()
            PhotosPicker(selection: $selection, matching: .images) { Image(systemName: "photo").frame(minWidth: 44, minHeight: 44) }.accessibilityLabel("Обрати логотип " + brand.name)
            if !imageData.isEmpty { Button(role: .destructive) { selection = nil; imageData = Data() } label: { Image(systemName: "trash").frame(minWidth: 44, minHeight: 44) }.accessibilityLabel("Прибрати власний логотип") }
        }.buttonStyle(.borderless).onChange(of: selection) { item in
            guard let item else { return }
            Task { @MainActor in
                do {
                    guard let data = try await item.loadTransferable(type: Data.self), let jpg = finamiThumbnailJPEG(data, maxPixels: 256) else { if selection == item { failure = true; selection = nil }; return }
                    guard selection == item else { return }
                    imageData = jpg
                } catch { if selection == item { failure = true } }
                if selection == item { selection = nil }
            }
        }.alert("Не вдалося відкрити зображення", isPresented: $failure) { Button("Гаразд", role: .cancel) {} }
    }
}

// Separate, device-local overrides. Changing an account never rewrites another account's logo.
struct FinamiAccountBadge: View {
    let account: Account
    let tint: Color
    let side: CGFloat
    let preview: FinamiAccountIcon?
    @AppStorage private var stored: Data
    @AppStorage(FinamiAccountIcon.namesKey) private var library = Data()
    @AppStorage("finami.brand.enabled") private var enabled = true

    init(_ account: Account, tint: Color, side: CGFloat, preview: FinamiAccountIcon? = nil) {
        self.account = account
        self.tint = tint
        self.side = side
        self.preview = preview
        _stored = AppStorage(wrappedValue: Data(), FinamiAccountIcon.key(account.id))
    }
    private var name: String { FinamiAccountIcon.title(bank: account.bankName, account: account.name) }
    private var fallback: some View { FinamiIconTile(icon: accountArtIcon(account), tint: tint, side: side) }
    @ViewBuilder var body: some View {
        switch preview ?? FinamiAccountIcon.read(stored) {
        case .automatic:
            if enabled, let custom = FinamiAccountIcon.custom(name, in: FinamiAccountIcon.names(library)) {
                FinamiLibraryLogo(name: custom, side: side).id(FinamiAccountIcon.photoKey(custom))
            } else if enabled, FinamiBrand.match(name, banksOnly: true) == nil,
                      let bank = account.bankName?.trimmingCharacters(in: .whitespacesAndNewlines), !bank.isEmpty {
                Text(finamiNameInitial(bank)).font(.system(size: side * 0.44, weight: .semibold))
                    .foregroundStyle(tint).frame(width: side, height: side)
                    .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: side * 0.24))
                    .accessibilityHidden(true)
            } else {
                FinamiBrandTile(name: name, icon: accountArtIcon(account), tint: tint, side: side, banksOnly: true)
            }
        case .symbol(let symbol):
            FinamiIconTile(icon: symbol, tint: tint, side: side)
        case .bank(let id):
            if let brand = FinamiBrand(rawValue: id), brand.isBank {
                FinamiBrandImage(brand: brand, side: side)
            } else { fallback }
        case .photo(let data):
            if let image = FinamiImageCache.shared.image(data) {
                Image(uiImage: image).resizable().scaledToFill().frame(width: side, height: side)
                    .clipShape(RoundedRectangle(cornerRadius: side * 0.24)).accessibilityHidden(true)
            } else { fallback }
        }
    }
}
private struct FinamiLibraryLogo: View {
    let side: CGFloat
    @AppStorage private var photo: Data
    init(name: String, side: CGFloat) {
        self.side = side
        _photo = AppStorage(wrappedValue: Data(), FinamiAccountIcon.photoKey(name))
    }
    var body: some View {
        if let image = FinamiImageCache.shared.image(photo) {
            Image(uiImage: image).resizable().scaledToFill().frame(width: side, height: side)
                .clipShape(RoundedRectangle(cornerRadius: side * 0.24)).accessibilityHidden(true)
        } else { Image(systemName: "building.columns").frame(width: side, height: side) }
    }
}

private struct FinamiPickAccountPhoto: View {
    let title: String
    let receive: (Data) -> Void
    @State private var item: PhotosPickerItem?
    @State private var error = false
    var body: some View {
        PhotosPicker(selection: $item, matching: .images) {
            Label(title, systemImage: "photo").frame(minHeight: 44)
        }.task(id: item) {
            guard let selected = item else { return }
            let data = try? await selected.loadTransferable(type: Data.self)
            guard !Task.isCancelled, selected == item else { return }
            item = nil
            guard let data, let jpg = finamiThumbnailJPEG(data, maxPixels: 256) else { error = true; return }
            receive(jpg)
        }.alert("Не вдалося відкрити фото", isPresented: $error) { Button("Гаразд", role: .cancel) {} }
    }
}

struct FinamiAccountIconPicker: View {
    let account: Account
    @Binding var choice: FinamiAccountIcon
    @AppStorage(FinamiAccountIcon.namesKey) private var library = Data()
    @AppStorage("finami.brand.enabled") private var enabled = true
    private let symbols = ["banknote.fill", "wallet.pass.fill", "creditcard.fill", "bitcoinsign.circle.fill", "building.columns.fill", "iphone"]
    private let labels = ["Готівка", "Заощадження", "Картка", "Криптовалюта", "Депозит", "Віртуальна картка"]
    private var tint: Color { accountTint(account, fallback: .teal) }
    private var name: String { FinamiAccountIcon.title(bank: account.bankName, account: account.name) }
    private var automaticText: String {
        guard enabled else { return "Автоматичні бренд-іконки вимкнені в налаштуваннях." }
        return FinamiAccountIcon.custom(name, in: FinamiAccountIcon.names(library)) ??
            FinamiBrand.match(name, banksOnly: true)?.name ?? ((account.bankName ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Символ типу рахунку" : "Перша літера назви банку")
    }
    var body: some View {
        FinamiForm {
            Section {
                HStack(spacing: 14) {
                    FinamiAccountBadge(account, tint: tint, side: 54, preview: choice)
                    VStack(alignment: .leading) {
                        Text(account.name.isEmpty ? "Новий рахунок" : account.name).font(.headline)
                        Text(account.bankName ?? "").foregroundStyle(.secondary)
                    }
                }
                Button { choice = .automatic } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text("Автоматично за назвою")
                            Text(automaticText).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if choice == .automatic { Image(systemName: "checkmark") }
                    }
                }.accessibilityIdentifier("qa.account.icon.auto")
            } footer: { Text("Вибір застосується лише до цього рахунку після його збереження.") }
            Section("Банки") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), spacing: 8)], spacing: 12) {
                    ForEach(FinamiBrand.allCases.filter { $0.isBank }) { brand in
                        Button { choice = .bank(brand.rawValue) } label: {
                            VStack {
                                FinamiBrandImage(brand: brand, side: 44)
                                Text(brand.name).font(.caption).fixedSize(horizontal: false, vertical: true)
                            }.frame(maxWidth: .infinity).padding(.vertical, 6)
                            .background(Color.accentColor.opacity(choice == .bank(brand.rawValue) ? 0.16 : 0), in: RoundedRectangle(cornerRadius: 12))
                        }.buttonStyle(.plain).accessibilityAddTraits(choice == .bank(brand.rawValue) ? .isSelected : [])
                    }
                }
            }
            if !FinamiAccountIcon.names(library).isEmpty {
                Section {
                    ForEach(FinamiAccountIcon.names(library), id: \.self) { bank in
                        Button {
                            if let data = UserDefaults.standard.data(forKey: FinamiAccountIcon.photoKey(bank)) {
                                choice = .photo(data)
                            }
                        } label: {
                            HStack { FinamiLibraryLogo(name: bank, side: 36); Text(bank) }
                        }
                    }
                } header: { Text("Власні логотипи") } footer: {
                    Text("Ручний вибір зберігає копію. Для автоматичного оновлення вибери підбір за назвою.")
                }
            }
            Section("Символи") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 48))]) {
                    ForEach(symbols.indices, id: \.self) { i in
                        Button { choice = .symbol(symbols[i]) } label: {
                            Image(systemName: symbols[i]).font(.title2).frame(width: 46, height: 46)
                                .background(tint.opacity(choice == .symbol(symbols[i]) ? 0.25 : 0.06), in: Circle())
                        }.buttonStyle(.borderless).accessibilityLabel(labels[i])
                            .accessibilityAddTraits(choice == .symbol(symbols[i]) ? .isSelected : [])
                    }
                }
                FinamiPickAccountPhoto(title: "Вибрати з фото") { choice = .photo($0) }
            }
            Section {
                NavigationLink("Мої банки") { FinamiCustomBanks() }
            } footer: { Text("Власні фото та значки зберігаються лише на цьому пристрої.") }
        }.finamiPage().navigationTitle("Іконка рахунку").navigationBarTitleDisplayMode(.inline)
    }
}

private struct FinamiCustomBanks: View {
    @AppStorage(FinamiAccountIcon.namesKey) private var library = Data()
    @State private var name = ""
    @State private var photo: Data?
    @State private var removing: String?
    @State private var failure = false
    private var names: [String] { FinamiAccountIcon.names(library) }
    private var clean: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private func set(_ bank: String, _ data: Data?) {
        var next = names.filter { $0 != bank }
        if data != nil { next.append(bank) }
        guard let encoded = try? JSONEncoder().encode(next.sorted()) else { failure = true; return }
        let key = FinamiAccountIcon.photoKey(bank)
        if let data { UserDefaults.standard.set(data, forKey: key) }
        else { UserDefaults.standard.removeObject(forKey: key) }
        library = encoded
    }
    var body: some View {
        FinamiForm {
            Section {
                TextField("Назва банку", text: $name)
                FinamiPickAccountPhoto(title: photo == nil ? "Вибрати логотип" : "Замінити логотип") { photo = $0 }
                if let photo, let image = FinamiImageCache.shared.image(photo) {
                    Image(uiImage: image).resizable().scaledToFit().frame(height: 48)
                }
                Button("Додати банк") {
                    guard let photo, FinamiAccountIcon.canAdd(clean, to: names) else { return }
                    set(clean, photo)
                    name = ""; self.photo = nil
                }.disabled(photo == nil || !FinamiAccountIcon.canAdd(clean, to: names))
                if !clean.isEmpty && !FinamiAccountIcon.canAdd(clean, to: names) {
                    Text("Перевір назву. Банк уже є в каталозі або назва некоректна.").font(.caption)
                }
            } header: { Text("Новий банк") } footer: {
                Text("Зміни бібліотеки діють одразу на всіх рахунках з автоматичним підбором і такою самою назвою банку.")
            }
            ForEach(names, id: \.self) { bank in
                Section {
                    HStack { FinamiLibraryLogo(name: bank, side: 40); Text(bank) }
                    FinamiPickAccountPhoto(title: "Замінити логотип") { set(bank, $0) }
                    Button("Прибрати з бібліотеки", role: .destructive) { removing = bank }
                }
            }
        }.finamiPage().navigationTitle("Мої банки")
        .confirmationDialog("Прибрати власний значок банку?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { bank in
            Button("Прибрати", role: .destructive) { set(bank, nil) }
            Button("Скасувати", role: .cancel) {}
        }.alert("Не вдалося зберегти значок", isPresented: $failure) { Button("Гаразд", role: .cancel) {} }
    }
}
