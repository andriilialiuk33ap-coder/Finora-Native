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
    @Environment(\.finamiTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        Group {
            if theme?.design.isStudio == true && !typeSize.isAccessibilitySize { studioGrid }
            else { list }
        }.finamiPage().navigationTitle("Значки банків і сервісів").searchable(text: $query, prompt: "Банк або сервіс")
    }
    private var studioGrid: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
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
            Section { Toggle("Автоматичні бренд-іконки", isOn: $enabled) }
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
