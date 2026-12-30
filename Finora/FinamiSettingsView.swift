import Charts
import Combine
import UIKit
import LocalAuthentication
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct Settings: View {
  @EnvironmentObject var s: Store
  @AppStorage("lockEnabled") var lock = false
  @AppStorage("finami.hideAppSwitcher") private var hideAppSwitcher = true
  @AppStorage(FinamiExportStamp.key) private var lastExport: Double = 0
  @State private var exporting = false
  @State private var importing = false
  @State private var legacy = false
  @State private var doc: DataFile?
  @State private var format: UTType = .json
  @State private var fileName = "Finami-backup"
  @State private var confirm = false
  @State private var pending: Data?
  @State private var restoreSummary = ""
  @State private var busy = false
  var body: some View {
    FinamiList {
        FinamiScreenIntro(title: "Захист і копії", detail: "Керуй доступом та резервними копіями.", icon: "lock.shield")
      Section("Безпека") {
        Toggle("Face ID / код-пароль", isOn: $lock)
        Toggle("Приховувати огляд у перемикачі застосунків",isOn:$hideAppSwitcher)
        Text("Захисний екран при згортанні; момент системного знімка залежить від iOS.").font(.caption)
        Text(
          "Дані зберігаються у локальному сховищі застосунку. Видалення програми видалить і базу, тому роби резервні копії."
        ).font(.caption)
      }
      Section("Резервні копії") {
        NavigationLink("PDF, Excel, CSV, календар") { FinamiExportView() }
        NavigationLink("Автоматична копія") { FinamiAutoCopyView() }.accessibilityIdentifier("qa.settings.autocopy")
        NavigationLink("Зашифровані резервні копії") { FinamiSecureBackupView() }
        NavigationLink("Локальні попередні копії") { SnapshotView() }
        Text("Копію можна зберігати у «Файли» або iCloud Drive вручну чи автоматично. Синхронізації між кількома телефонами немає.").font(.caption)
        Button("Експорт JSON") {
          format = .json
          fileName = "Finami-backup"
          busy = true
          Task { @MainActor in
            defer { busy = false }
            do { doc = DataFile(data: try await s.backupInBackground()); exporting = true }
            catch { doc = nil; s.error = "Не вдалося створити копію: " + error.localizedDescription }
          }
        }
        Button("Експорт CSV для Excel") {
          format = .commaSeparatedText
          fileName = "Finami-operations"
          doc = s.csv()
          exporting = true
        }
        Button("Відновити нову базу JSON") {
          legacy = false
          importing = true
        }
        Button("Імпорт операцій Scriptable / PWA") {
          legacy = true
          importing = true
        }
        Text(
          "Старий імпорт переносить доходи, витрати, категорії та загальний бюджет. Рахунки, перекази, борги й цілі зі старих копій не переносяться автоматично."
        ).font(.caption)
      }
      Section("Скидання даних") {
        ForEach(FinamiRestartMode.allCases) { mode in
          NavigationLink { FinamiRestartScreen(mode: mode) } label: {
            Text(mode.title).foregroundStyle(mode == .full ? Color.red : Color.primary)
          }
        }
        Text("Перед скиданням перевір склад даних. Потрібні підтвердження та Face ID або код iPhone.").font(.caption)
      }
    }.disabled(busy).overlay { if busy { ProgressView("Зачекай…").padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12)) } }
    .finamiPage().navigationTitle("Захист і копії").fileExporter(
      isPresented: $exporting, document: doc, contentType: format, defaultFilename: fileName
    ) { result in
      switch result {
      // CSV is not a complete copy, so it does not count.
      case .success: if format == .json { lastExport = Date().timeIntervalSince1970 }
      case .failure(let e): s.error = e.localizedDescription
      }
    }.fileImporter(
      isPresented: $importing, allowedContentTypes: [.json]
    ) { result in
      do {
        let u = try result.get()
        let old = legacy
        busy = true
        Task { @MainActor in
          defer { busy = false }
          do {
            let (data, summary) = try await Task.detached(priority: .userInitiated) { () throws -> (Data, String) in
              let allowed = u.startAccessingSecurityScopedResource()
              defer { if allowed { u.stopAccessingSecurityScopedResource() } }
              let data = try Data(contentsOf: u)
              if old { return (data, "") }
              let preview = try JSONDecoder().decode(Database.self, from: data)
              guard !preview.accounts.isEmpty, finamiExchangeBalance(preview.exchangeDiary ?? []) != nil else { throw CocoaError(.fileReadCorruptFile) }
              return (data, "Рахунків: \(preview.accounts.count), операцій: \(preview.operations.count), договорів: \(preview.obligations.count). Поточні дані буде замінено; остаточна перевірка перед записом.")
            }.value
            if old { s.importLegacy(data) } else { restoreSummary = summary; pending = data; confirm = true }
          } catch { s.error = error.localizedDescription }
        }
      } catch { s.error = error.localizedDescription }
    }.confirmationDialog(
      "Замінити поточну базу? Спершу зроби резервну копію.", isPresented: $confirm,
      titleVisibility: .visible
    ) {
      Button("Відновити", role: .destructive) {
        if let data = pending { s.restore(data) }
        pending = nil
      }
      Button("Скасувати", role: .cancel) { pending = nil }
    } message: { Text(restoreSummary) }
  }
}
