#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
finami_safety_models > "$tmp/Models.swift"
# 2026-12-09: loadDatabase calls Database.adoptAttentionBlock (IzanamiFeatures.swift). It needs the full DashboardItem and
# AppearancePreferences, which this fixture replaces with stubs, so the harness gets a no-op; the call itself is checked below.
grep -Fq 'migrated.adoptAttentionBlock()' Finora/FinamiStore.swift
grep -Fq 'mutating func adoptAttentionBlock()' Finora/IzanamiFeatures.swift
cat > "$tmp/Load.swift" <<'SWIFT'
import Foundation
extension Database { mutating func adoptAttentionBlock() {} }
@MainActor final class Store {
  var db = Database()
  var error: String?
  var ready = false
  var loading = true
  var loadingStarted = false
  var marksRead = 0
  func checkUnfinishedSaves() { marksRead += ready && loading ? 1 : 100 }
  let url: URL
  var appearanceURL: URL { url.deletingLastPathComponent().appendingPathComponent("FinamiAppearance.json") }
  init(_ url: URL) { self.url = url }
SWIFT
# Compile the actual production method, not a duplicate implementation.
sed -n '/^  func loadDatabase() async {/,/^  @discardableResult func change/p' Finora/FinamiStore.swift | sed '$d' >> "$tmp/Load.swift"
grep -Fq 'store.startWithEmptyDatabase()' Finora/FinamiRecoveryView.swift
# Compile the real simulator-only persistence method with the existing model fixtures.
{ echo 'import Foundation'; echo 'enum FinamiQAFixtures {'; sed -n '/^    static func persistIfMissing(/,/^    static func populate(/p' Finora/FinamiQAFixtures.swift | sed '$d'; echo '}'; } > "$tmp/QAPersistence.swift"
cat >> "$tmp/Load.swift" <<'SWIFT'
}
@main struct Harness {
  @MainActor static func main() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("Finora.json")
    let fresh = Store(url)
    await fresh.loadDatabase()
    precondition(fresh.ready && !fresh.loading && fresh.error == nil && fresh.marksRead == 1)
    print("PASS: fresh database opens")
    var db = Database(); db.budget = 42
    try JSONEncoder().encode(db).write(to: url)
    let valid = Store(url)
    await valid.loadDatabase()
    precondition(valid.ready && !valid.loading && valid.error == nil && valid.db.budget == 42)
    print("PASS: existing database opens and retains data")
    let broken = Data("invalid JSON".utf8)
    try broken.write(to: url)
    let invalid = Store(url)
    await invalid.loadDatabase()
    precondition(!invalid.ready && !invalid.loading && invalid.error?.contains("Запис заблоковано") == true && invalid.marksRead == 0)
    let unchanged = try Data(contentsOf: url)
    precondition(unchanged == broken)
    print("PASS: corrupt database reports error, blocks writes and preserves original file")
    var unsafe = db
    unsafe.accounts[0].opening = Int64.min
    let unsafeBytes = try JSONEncoder().encode(unsafe)
    try unsafeBytes.write(to: url)
    let unsafeStore = Store(url)
    await unsafeStore.loadDatabase()
    precondition(!unsafeStore.ready && !unsafeStore.loading && unsafeStore.error?.contains("Запис заблоковано") == true)
    let unsafeUnchanged = try Data(contentsOf: url)
    precondition(unsafeUnchanged == unsafeBytes)
    print("PASS: valid JSON with unsafe money blocked before publication; original preserved")
    var inconsistent = db
    inconsistent.accounts.append(Account(id: "usd", name: "USD", currency: "USD"))
    inconsistent.currencyPreferences = .init(usdRate: "42")
    inconsistent.operations = [Operation(kind: .transfer, amount: 4200, account: "usd", destination: cash,
      groupedBankParts: [.init(key: "leg", date: Date(), amount: 4199, note: "Test")],
      sourceMinor: 100, destinationMinor: 4200, entryCurrency: "USD", exchangeRate: "42")]
    let inconsistentBytes = try JSONEncoder().encode(inconsistent)
    try inconsistentBytes.write(to: url)
    let inconsistentStore = Store(url)
    await inconsistentStore.loadDatabase()
    precondition(!inconsistentStore.ready && !inconsistentStore.loading && inconsistentStore.error?.contains("Запис заблоковано") == true)
    precondition(inconsistentStore.error?.contains("Операція №1") == true)
    precondition(inconsistentStore.error?.contains(inconsistent.operations[0].id) == true)
    let unchangedGroup = try Data(contentsOf: url)
    precondition(unchangedGroup == inconsistentBytes)
    print("PASS: inconsistent grouped conversion blocked at startup; original bytes preserved")
    db.appearanceRevision = "rev"
    db.preferences = AppearancePreferences()
    try JSONEncoder().encode(db).write(to: url)
    try broken.write(to: valid.appearanceURL)
    let sidecar = Store(url)
    await sidecar.loadDatabase()
    precondition(sidecar.ready && !sidecar.loading && sidecar.db.budget == 42 && sidecar.error?.contains("Налаштування оформлення") == true && sidecar.db.preferences?.hideAmounts == true)
    print("PASS: corrupt appearance settings do not prevent financial data loading")
    try FileManager.default.removeItem(at: valid.appearanceURL)
    db.scanImages = ["legacy-photo": Data([12, 34, 56])]
    try JSONEncoder().encode(db).write(to: url)
    let migrated = Store(url)
    await migrated.loadDatabase()
    precondition(migrated.ready && !migrated.loading && migrated.error == nil && migrated.db.budget == 42)
    precondition(migrated.db.scanImages == nil && migrated.db.scanFileHashes?["legacy-photo"] != nil)
    let exported = try FinamiScanStorage.portable(migrated.db, file: url)
    precondition(exported.scanImages == db.scanImages && exported.scanFileHashes == nil)
    print("PASS: actual startup migrates legacy photos and portable backup preserves original bytes")
    let reopened = Store(url)
    await reopened.loadDatabase()
    precondition(reopened.db.scanFileHashes == migrated.db.scanFileHashes && reopened.db.scanImages == nil)
    print("PASS: actual startup reopens migrated database without remigration")
    // AI3-67: the file of the ledger is gone, its local copies are not. An empty ledger must not start silently.
    let lostFolder = folder.appendingPathComponent("Lost", isDirectory: true)
    try FileManager.default.createDirectory(at: lostFolder, withIntermediateDirectories: true)
    let lostURL = lostFolder.appendingPathComponent("Finora.json")
    try FinamiLocalSnapshots.create(database: db, file: lostURL, protected: false)
    let lost = Store(lostURL)
    await lost.loadDatabase()
    precondition(!lost.ready && !lost.loading && lost.error?.contains("Файл бази зник") == true && lost.marksRead == 0)
    precondition(!FileManager.default.fileExists(atPath: lostURL.path) && FinamiLocalSnapshots.urls(for: lostURL).count == 1)
    print("PASS: a missing ledger with local copies is reported, nothing is written and the copies stay")
    lost.startWithEmptyDatabase()
    precondition(lost.ready && lost.error == nil && lost.db.operations.isEmpty && FinamiLocalSnapshots.urls(for: lostURL).count == 1)
    print("PASS: an empty ledger starts only after the person has chosen it")
    let damaged = Store(url)
    try broken.write(to: url)
    await damaged.loadDatabase()
    damaged.startWithEmptyDatabase()
    let stillBroken = try Data(contentsOf: url)
    precondition(!damaged.ready && stillBroken == broken)
    print("PASS: an unreadable ledger cannot be skipped this way")
    // A synthetic wallet may only change AppStorage, not the ledger.
    let qaFolder = folder.appendingPathComponent("FinamiUITestData", isDirectory: true)
    try FileManager.default.createDirectory(at: qaFolder, withIntermediateDirectories: true)
    let qaURL = qaFolder.appendingPathComponent("Finora.json")
    var qa = Database(); qa.budget = 12345
    qa.accounts = [Account(id: "qa-card", name: "QA card"), Account(id: "qa-cash", name: "QA cash")]
    qa.preferences = AppearancePreferences(); qa.preferences?.theme = "Wallet Stack"
    try FinamiQAFixtures.persistIfMissing(qa, file: qaURL, arguments: ["--finami-qa", "--finami-qa-reset"])
    let qaReopened = Store(qaURL)
    await qaReopened.loadDatabase()
    precondition(qaReopened.ready && qaReopened.db.accounts.map(\.id) == ["qa-card", "qa-cash"] && qaReopened.db.preferences?.theme == "Wallet Stack" && qaReopened.db.budget == 12345)
    print("PASS: synthetic QA ledger and appearance survive reopening without a financial mutation")
    let qaBytes = try Data(contentsOf: qaURL)
    qa.budget = 999
    try FinamiQAFixtures.persistIfMissing(qa, file: qaURL, arguments: ["--finami-qa"])
    let unchangedQA = try Data(contentsOf: qaURL)
    precondition(unchangedQA == qaBytes)
    print("PASS: an existing QA ledger is never overwritten by the seed")
    let nonQAURL = folder.appendingPathComponent("not-qa.json")
    try FinamiQAFixtures.persistIfMissing(qa, file: nonQAURL, arguments: ["--finami-qa"])
    let noArgumentURL = qaFolder.appendingPathComponent("no-argument.json")
    try FinamiQAFixtures.persistIfMissing(qa, file: noArgumentURL, arguments: [])
    precondition(!FileManager.default.fileExists(atPath: nonQAURL.path) && !FileManager.default.fileExists(atPath: noArgumentURL.path))
    print("PASS: QA persistence is restricted to QA arguments and directory")
  }
}
SWIFT
swiftc -swift-version 5 -warnings-as-errors "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/AutomationCore.swift Finora/FinamiScanCore.swift Finora/FinamiRecurrence.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiAppearanceStorage.swift Finora/FinamiScanFiles.swift Finora/FinamiScanStorage.swift Finora/FinamiSnapshotPolicy.swift Tests/StorageTestSupport.swift "$tmp/QAPersistence.swift" "$tmp/Load.swift" -o "$tmp/load"
"$tmp/load"
