import SwiftUI
import UniformTypeIdentifiers

/// The settings belong to this iPhone: another one has no right to the same folder, so they are not in the database.
enum FinamiAutoCopy {
    static let enabledKey = "finami.autoCopy.enabled", periodKey = "finami.autoCopy.period", keepKey = "finami.autoCopy.keep"
    static let folderKey = "finami.autoCopy.folder", folderNameKey = "finami.autoCopy.folderName", tagKey = "finami.autoCopy.tag"
    static let lastKey = "finami.autoCopy.last", errorKey = "finami.autoCopy.error"
    static let standardKeep = 5
    @MainActor private static var running = false

    private static var tag: String {
        let defaults = UserDefaults.standard
        if let known = defaults.string(forKey: tagKey), !known.isEmpty { return known }
        let fresh = String(UUID().uuidString.prefix(8))
        defaults.set(fresh, forKey: tagKey)
        return fresh
    }
    static func choose(_ folder: URL) throws {
        let allowed = folder.startAccessingSecurityScopedResource()
        defer { if allowed { folder.stopAccessingSecurityScopedResource() } }
        let bookmark = try folder.bookmarkData()
        let defaults = UserDefaults.standard
        defaults.set(bookmark, forKey: folderKey)
        defaults.set(folder.lastPathComponent, forKey: folderNameKey)
        // The new folder has no copy yet.
        defaults.removeObject(forKey: lastKey)
        defaults.removeObject(forKey: errorKey)
    }
    /// iOS gives no exact time in the background, so a missed copy is made when the app opens.
    @MainActor static func run(_ store: Store, now: Date = Date(), force: Bool = false) async {
        let defaults = UserDefaults.standard
        guard !running, force || defaults.bool(forKey: enabledKey), store.storageHealthy, !store.loading, finamiWorthCopying(store.db),
              let bookmark = defaults.data(forKey: folderKey) else { return }
        let last = defaults.object(forKey: lastKey) as? Double
        let period = FinamiAutoCopyPeriod(rawValue: defaults.string(forKey: periodKey) ?? "") ?? .week
        guard force || finamiAutoCopyDue(last: last.map { Date(timeIntervalSince1970: $0) }, every: period, now: now) else { return }
        running = true
        defer { running = false }
        let keep = defaults.object(forKey: keepKey) as? Int ?? standardKeep, tag = Self.tag
        do {
            let data = try await store.backupInBackground()
            let renewed = try await Task.detached(priority: .utility) { () throws -> Data? in
                var stale = false
                let folder = try URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &stale)
                let allowed = folder.startAccessingSecurityScopedResource()
                defer { if allowed { folder.stopAccessingSecurityScopedResource() } }
                var failure: NSError?
                var result: Result<String, Error>?
                NSFileCoordinator().coordinate(writingItemAt: folder, options: [], error: &failure) { place in
                    result = Result { try FinamiAutoCopyFiles.write(data, to: place, date: now, tag: tag, keep: keep) }
                }
                if let failure { throw failure }
                guard let result else { throw CocoaError(.fileWriteUnknown) }
                _ = try result.get()
                guard stale else { return nil }
                return try? folder.bookmarkData()
            }.value
            // Another folder was chosen meanwhile: this copy says nothing about it.
            guard defaults.data(forKey: folderKey) == bookmark else { return }
            if let renewed { defaults.set(renewed, forKey: folderKey) }
            defaults.set(now.timeIntervalSince1970, forKey: lastKey)
            defaults.set(now.timeIntervalSince1970, forKey: FinamiExportStamp.key)
            defaults.removeObject(forKey: errorKey)
        } catch {
            guard defaults.data(forKey: folderKey) == bookmark else { return }
            defaults.set(error.localizedDescription, forKey: errorKey)
        }
    }
}

struct FinamiAutoCopyView: View {
    @EnvironmentObject private var s: Store
    @AppStorage(FinamiAutoCopy.enabledKey) private var enabled = false
    @AppStorage(FinamiAutoCopy.periodKey) private var period = FinamiAutoCopyPeriod.week
    @AppStorage(FinamiAutoCopy.keepKey) private var keep = FinamiAutoCopy.standardKeep
    @AppStorage(FinamiAutoCopy.folderNameKey) private var folder = ""
    @AppStorage(FinamiAutoCopy.lastKey) private var last: Double = 0
    @AppStorage(FinamiAutoCopy.errorKey) private var failure = ""
    @State private var choosing = false
    @State private var working = false

    private func copy(force: Bool) {
        guard !working else { return }
        working = true
        Task { await FinamiAutoCopy.run(s, force: force); working = false }
    }
    var body: some View {
        FinamiForm {
            FinamiScreenIntro(title: "Автоматична копія", detail: "Finami сам зберігає повну копію даних у вибрану папку.", icon: "clock.arrow.circlepath")
            Section {
                Button { choosing = true } label: { LabeledContent("Папка", value: folder.isEmpty ? "Вибрати" : folder) }.accessibilityIdentifier("qa.autocopy.folder")
                Toggle("Автоматична копія", isOn: $enabled).disabled(folder.isEmpty).accessibilityIdentifier("qa.autocopy.enabled")
                Picker("Коли", selection: $period) { ForEach(FinamiAutoCopyPeriod.allCases) { Text($0.title).tag($0) } }
                Picker("Зберігати", selection: $keep) { ForEach([3, 5, 10], id: \.self) { Text("\($0) останніх").tag($0) } }
            } footer: { Text("Вибери папку в iCloud Drive, щоб копія лишилася, навіть якщо телефон загубиться. iPhone не гарантує точного часу: пропущену копію Finami зробить, коли його відкриєш.") }
            Section {
                LabeledContent("Остання копія", value: last > 0 ? Date(timeIntervalSince1970: last).formatted(FinamiDateText.dayTime) : "ще немає")
                if !failure.isEmpty {
                    Label("Копію не збережено: " + failure + " Спробуй ще раз або вибери папку знову.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Color.finamiWarning).accessibilityIdentifier("qa.autocopy.error")
                }
                if !finamiWorthCopying(s.db) { Text("Копіювати ще нічого: додай першу операцію.").foregroundStyle(.secondary) }
                Button(working ? "Зберігаю…" : "Зробити копію зараз") { copy(force: true) }
                    .disabled(working || folder.isEmpty || !s.storageHealthy || !finamiWorthCopying(s.db)).accessibilityIdentifier("qa.autocopy.now")
            } footer: { Text("Копія не зашифрована: її прочитає кожен, хто має доступ до папки. Finami видаляє лише власні старі копії. Відновити можна так: «Захист і копії» → «Відновити нову базу JSON».") }
        }.finamiPage().navigationTitle("Автоматична копія")
            .onChange(of: enabled) { on in if on { copy(force: false) } }
            .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { result in
                do { try FinamiAutoCopy.choose(try result.get()); enabled = true; copy(force: false) } catch { failure = error.localizedDescription }
            }
    }
}
