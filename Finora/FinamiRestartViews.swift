import SwiftUI
import LocalAuthentication

enum FinamiRestartIssue: LocalizedError {
    case inbox
    var errorDescription: String? { "Спочатку розбери платежі у «Вхідних» і перевір стан черги." }
}

struct FinamiRestartScreen: View {
    let mode: FinamiRestartMode
    @EnvironmentObject private var store: Store
    @Environment(\.scenePhase) private var phase
    @State private var phrase = ""
    @State private var busy = false
    @State private var problem = ""
    @State private var context: LAContext?
    @State private var version: UInt64?
    @FocusState private var editing: Bool

    var body: some View {
        FinamiForm {
            Section("Буде очищено") {
                LabeledContent("Рахунки", value: String(store.db.accounts.count))
                LabeledContent("Операції", value: String(store.db.operations.count))
                Text("Історія імпорту, звірки, обміни валют, прив’язки до рахунків, групи партнерів, чернетка та вкладення операцій.")
                if mode == .full {
                    Text("Також договори й архів розстрочок, цілі, підписки, оплати, нагадування, власні категорії, бюджет, прогноз, підказки, значки й оформлення бази.")
                } else {
                    Text("Підтвердження різних назв одного магазину пов’язані з видаленими операціями. Під час імпорту ці назви доведеться звірити знову.")
                }
            }
            Section("Залишиться") {
                Text("Нульовий рахунок «Готівка», захист входу, локальні копії, файли експорту, підключення банку й системні Команди.")
                if mode == .ledger {
                    Text("Договори, архів закритих розстрочок і їхні фото, підписки, дати й суми оплат, цілі та нагадування.")
                    Text("Категорії, правила магазинів, бюджет, прогноз, підказки без прив’язки до рахунків і оформлення.")
                    Text("Якщо суму оплати було приховано через рахунок, Finami приховає суми в усій історії цього договору чи підписки.")
                    Text("Деякі підсумки також залишаться прихованими.")
                    Text("Старі оплати залишаться в історії, а борг не зміниться. Під час повторного імпорту зараховуй як нові лише ті платежі, які ще не враховано. Інакше борг зменшиться двічі.")
                }
                Text("Автозапис операцій, автоматичні копії та показ сум у віджетах буде вимкнено. Підключені Команди можуть далі надсилати події у «Вхідні».")
            }
            Section("Відновлення") {
                if mode == .ledger {
                    Text("Копія не відновить значки видалених рахунків.")
                } else {
                    Text("Копія не відновить значки рахунків, власні логотипи й фото, вибрані як значки підписок.")
                }
                Text("Перед заміною Finami створить перевірену локальну копію. Для окремої копії повернись у «Захист і копії» та експортуй JSON у «Файли». Локальні копії поступово замінюються новими.")
            }
            Section("Введи СКИНУТИ") {
                TextField("СКИНУТИ", text: $phrase).textInputAutocapitalization(.characters)
                    .autocorrectionDisabled().focused($editing).accessibilityIdentifier("qa.restart.phrase")
                if !problem.isEmpty { Text(problem).foregroundStyle(.red) }
                Button(role: .destructive) { confirm() } label: {
                    Label(mode.title, systemImage: "lock.shield")
                }.disabled(phrase != "СКИНУТИ" || version == nil || !store.storageHealthy || phase != .active)
                if busy { ProgressView("Перевірка…") }
            }
        }.finamiPage().navigationTitle(mode.title).navigationBarTitleDisplayMode(.inline)
        .disabled(busy).interactiveDismissDisabled(busy).navigationBarBackButtonHidden(busy)
        .onAppear { version = store.databaseVersion }
        .onChange(of: store.databaseVersion) { value in
            if !busy { version = value; phrase = ""; problem = "Дані змінилися. Перевір підсумок ще раз." }
        }
        .onChange(of: phase) { value in if value == .background { cancel() } }
        .onDisappear { cancel() }
    }
    private func cancel() {
        context?.invalidate()
        context = nil
        phrase = ""
    }
    private func confirm() {
        guard !busy, phrase == "СКИНУТИ", let version, version == store.databaseVersion else { return }
        editing = false
        let auth = LAContext()
        guard auth.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            problem = "Спочатку налаштуй захист iPhone кодом або Face ID."; return
        }
        context = auth
        busy = true
        problem = ""
        Task { @MainActor in
            defer { busy = false; context = nil; phrase = ""; self.version = store.databaseVersion }
            do {
                guard try await auth.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: mode.title),
                      context === auth, phrase == "СКИНУТИ", phase != .background else { return }
                _ = await store.restartLedger(mode, expected: version)
            } catch { problem = "Підтвердження скасовано. Дані не змінено." }
        }
    }
}

struct FinamiLocalCopiesScreen: View {
    @EnvironmentObject private var store: Store
    @State private var files: [URL] = []
    @State private var sizes: [URL: Int64] = [:]
    @State private var selected: URL?
    @State private var removing = false
    @State private var busy = false
    private func refresh() {
        files = store.snapshotURLs()
        sizes = Dictionary(uniqueKeysWithValues: files.map { ($0, Int64((try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)) })
    }
    private func size(_ n: Int64) -> String { ByteCountFormatter.string(fromByteCount: n, countStyle: .file) }
    var body: some View {
        FinamiList {
            Section {
                LabeledContent("Локальні копії · \(files.count)", value: size(sizes.values.reduce(0, +)))
                Text("Останні 12 копій, щоденні за 14 днів, щотижневі за 4 тижні та до 8 захищених точок можуть збігатися. Розмір показано без спільних вкладень. Копії зникнуть разом із застосунком.").font(.caption)
            }
            if files.isEmpty { Text("Локальних копій поки немає.") }
            ForEach(files, id: \.self) { file in
                HStack {
                    VStack(alignment: .leading) {
                        Text((file.resourceValuesDate ?? Date.distantPast).formatted(FinamiDateText.dayTimeSeconds))
                        Text(size(sizes[file] ?? 0)).font(.caption).foregroundStyle(.secondary)
                        if file.lastPathComponent.hasPrefix("protected-") { Label("Перед важливою зміною", systemImage: "shield").font(.caption) }
                        FinamiCopyCounts(file: file)
                    }
                    Spacer()
                    Menu {
                        Button("Відновити") { removing = false; selected = file }
                        Button("Видалити копію", role: .destructive) { removing = true; selected = file }
                            .disabled(files.count <= 1)
                    } label: { Image(systemName: "ellipsis.circle").frame(width: 44, height: 44) }
                    .accessibilityLabel("Дії з копією")
                }
            }
            if files.count == 1 { Text("Останню копію залишено для відновлення.").font(.caption) }
        }.finamiPage().navigationTitle("Локальні копії").disabled(busy)
        .onAppear { refresh() }.onChange(of: store.databaseVersion) { _ in refresh() }
        .confirmationDialog(removing ? "Видалити цю локальну копію?" : "Замінити дані цією копією?",
                            isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } }),
                            titleVisibility: .visible, presenting: selected) { file in
            if removing {
                Button("Видалити копію", role: .destructive) {
                    busy = true
                    Task { @MainActor in
                        _ = await store.removeLocalCopy(file)
                        refresh()
                        busy = false
                    }
                }
            } else {
                Button("Відновити", role: .destructive) { store.restoreSnapshot(file) }
            }
            Button("Скасувати", role: .cancel) {}
        } message: { file in
            Text((file.resourceValuesDate ?? Date.distantPast).formatted(FinamiDateText.dayTimeSeconds) +
                 (removing ? ". Поточна база не зміниться. Видалення незворотне." : ". Перед відновленням буде збережено поточну базу."))
        }
    }
}

private struct FinamiCopyCounts: View {
    let file: URL
    @State private var info: FinamiSnapshotInfo?
    var body: some View {
        Text(info.map { "Рахунків: \($0.accounts) · Операцій: \($0.operations)" } ?? "Кількість ще невідома")
            .font(.caption).foregroundStyle(.secondary)
            .task(id: file) {
                let url = file
                let result = await Task.detached(priority: .utility) {
                    (try? Data(contentsOf: url, options: .mappedIfSafe)).flatMap { FinamiSnapshotInfo($0, made: url.resourceValuesDate ?? .distantPast) }
                }.value
                if !Task.isCancelled { info = result }
            }
    }
}
