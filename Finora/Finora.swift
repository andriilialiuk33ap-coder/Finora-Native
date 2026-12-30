import Charts
import Combine
import UIKit
import LocalAuthentication
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

let finoraAccent = Color(red: 0.85, green: 0.12, blue: 0.25)
func money(_ n: Int64) -> String { currencyMoney(n, "UAH") }
func cents(_ s: String) -> Int64? { bankMinor(s) }
func amountText(_ n: Int64) -> String { finamiMinorText(n) }
func sameMonth(_ a: Date, _ b: Date) -> Bool {
  Calendar.current.isDate(a, equalTo: b, toGranularity: .month)
}
func shift(_ date: Date, _ n: Int) -> Date {
  Calendar.current.date(byAdding: .month, value: n, to: date) ?? date
}
func monthName(_ d: Date) -> String {
  d.formatted(.finamiDate.month(.wide).year().locale(Locale(identifier: "uk_UA")))
}
@main @MainActor struct FinoraApp: App {
  @UIApplicationDelegateAdaptor(FinamiNotificationDelegate.self) private var notifications
  @StateObject private var store = Store()
  @State private var shortcutsRegistered = false
  init() { FinamiKyivTime.start() }
  var body: some Scene {
    WindowGroup {
      Group {
        if store.loading { VStack(spacing:16) { Image(systemName:"wallet.pass.fill").font(.system(size:48)).foregroundStyle(finoraAccent); Text("Finami").font(.largeTitle.bold()); ProgressView("Завантаження фінансів…") }.frame(maxWidth:.infinity,maxHeight:.infinity).task { await store.loadDatabase() } }
        else { IzanamiShell().environmentObject(store).task {
          // Do not perform shortcut registration on the first-frame path.
          guard !shortcutsRegistered else { return }
          do { try await Task.sleep(nanoseconds: 300_000_000) } catch { return }
          guard !shortcutsRegistered else { return }
          shortcutsRegistered = true
          FinamiShortcuts.updateAppShortcutParameters()
          if UIApplication.shared.applicationState != .background { store.reportUnfinishedSaves() }
          store.synchronizeReminders { await ReminderScheduler.refreshShortMonths(store.db.reminders ?? []) }
        } }
      }.environment(\.timeZone, .finami).environment(\.calendar, .current)
      .onOpenURL { url in
          guard url.scheme == "finami-widget", let host = url.host, ["balance","payments","quick","planning"].contains(host) else { return }
          store.widgetRoute = host
      }
    }
    .backgroundTask(.appRefresh(FinamiCaptureBackground.identifier)) {
      await FinamiCaptureBackground.process(store: store)
    }
  }
}
struct Root: View {
  var navigationAccent: Color = .purple
  @State private var keyboardVisible = false
  @EnvironmentObject var store: Store
  @Environment(\.scenePhase) var phase
  @AppStorage("lockEnabled") var lockEnabled = false
  @AppStorage("finami.hideAppSwitcher") private var hideAppSwitcher = true
  @State private var lockState = FinamiLockState()
  @State private var sceneReference = FinamiSceneReference()
  @StateObject private var lockModel = FinamiLockModel()
  @State private var authError = ""
  private var locked: Bool { lockState.locked(enabled: lockEnabled) }
  @State private var authenticationContext: LAContext?
  @AppStorage("finami.widgets.shareAmounts") private var widgetShare = false
  @State private var tab = 0
  @State private var tabResets = Array(repeating: 0, count: 5)
  @State private var widgetAdd = false
  @State private var quickActions = false
  @State private var conceptVoice = false
  @State private var conceptScan = false
  @State private var conceptExtra: FinamiConceptExtraAction?
  @State private var addRecord: FinamiLookNew?
  @State private var widgetCalendar = false
  @State private var widgetPlanning = false
  private func routeWidget() {
    guard store.storageHealthy, !locked, let action = store.widgetRoute else { return }
    store.widgetRoute = nil
    if action == "balance" { tab = 2 }
    if action == "quick" { tab = 0; widgetAdd = true }
    if action == "payments" { tab = 0; widgetCalendar = true }
    if action == "planning" { tab = 0; widgetPlanning = true }
  }
  private func updateWidgets() { FinamiWidgetBridge.update(store:store,enabled:widgetShare,locked:lockEnabled) }
  // Closes the tab's opened screens or scrolls it to the top. Rebuilding the tab, which clears its
  // search and filters, is only a fallback for an unknown navigation controller.
  private func reselect(_ index: Int) {
    if !FinamiTabStacks.shared.reselect(index) { tabResets[index] += 1 }
  }
  private func phaseChanged(_ p: ScenePhase) {
    if p == .background && lockEnabled {
      cancelAuthentication()
      keyboardVisible = false
      // The lock is a window above everything, so an open editor keeps what was typed in it.
      let covered = lockState.keepsScreens(enabled: lockEnabled) && FinamiPrivacyShield.shared.lock(in: sceneReference.scene, model: lockModel)
      lockState.left(enabled: lockEnabled, covered: covered)
      if !lockState.keepsScreens(enabled: lockEnabled) {
        widgetAdd = false; quickActions = false; conceptVoice = false; conceptScan = false; conceptExtra = nil; addRecord = nil; widgetCalendar = false; widgetPlanning = false
      }
    }
    if p == .active, lockState.asksOnReturn(enabled: lockEnabled) { unlock() }
    if p == .background { FinamiCaptureBackground.schedule() }
    if p == .active { updateWidgets() }
  }
  private var tabs: some View {
    TabView(selection: $tab) {
      NavigationStack { FinamiHomeScreen().finamiTabStack(0) }.toolbar(.hidden, for: .tabBar).tabItem { Label("Головна", systemImage: "house.fill") }.id("tab-0-\(tabResets[0])").tag(0)
      NavigationStack { Operations().toolbar { NavigationLink { FinamiGlobalSearch() } label: { Image(systemName:"magnifyingglass") }.accessibilityLabel("Пошук Finami") }.finamiTabStack(1) }.toolbar(.hidden, for: .tabBar).tabItem {
        Label("Операції", systemImage: "arrow.left.arrow.right")
      }.id("tab-1-\(tabResets[1])").tag(1)
      NavigationStack { Accounts().toolbar { NavigationLink { FinamiGlobalSearch() } label: { Image(systemName:"magnifyingglass") }.accessibilityLabel("Пошук Finami") }.finamiTabStack(2) }.toolbar(.hidden, for: .tabBar).tabItem {
        Label("Рахунки", systemImage: "wallet.pass.fill")
      }.id("tab-2-\(tabResets[2])").tag(2)
      NavigationStack { Reports().toolbar { NavigationLink { FinamiGlobalSearch() } label: { Image(systemName:"magnifyingglass") }.accessibilityLabel("Пошук Finami") }.finamiTabStack(3) }.toolbar(.hidden, for: .tabBar).tabItem { Label("Звіти", systemImage: "chart.bar.xaxis") }.id("tab-3-\(tabResets[3])").tag(3)
      NavigationStack { More().finamiTabStack(4) }.toolbar(.hidden, for: .tabBar).tabItem { Label("Ще", systemImage: "ellipsis.circle") }.id("tab-4-\(tabResets[4])").tag(4)
    }.toolbar(.hidden, for: .tabBar)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .environment(\.finamiShell, FinamiShellActions(add: { quickActions = true }, selectTab: { tab = $0 }))
  }
  private func openExtra(_ action: FinamiConceptExtraAction) {
    switch action {
    case .debt: addRecord = .debtChoice
    case .reminder: addRecord = .reminder
    default: conceptExtra = action
    }
  }
  @ViewBuilder private var undoBar: some View {
    if let offer = store.undoOffer { FinamiUndoBar(offer: offer) }
  }
  private var dock: some View {
    FinamiConceptNavigation(selection: $tab, showingActions: $quickActions, homeTitle: "Головна", accent: navigationAccent, onAdd: { widgetAdd = true }, onVoice: { conceptVoice = true }, onScan: { conceptScan = true }, onExtra: { openExtra($0) }, onReselect: { reselect($0) })
  }
  var body: some View {
    Group {
      if !lockState.keepsScreens(enabled: lockEnabled) {
        VStack(spacing: 18) {
          Image(systemName: "lock.shield.fill").font(.system(size: 64)).foregroundStyle(finoraAccent)
          Text("Finami").font(.largeTitle.bold())
          Text(authError).foregroundStyle(.secondary)
          Button("Розблокувати", action: unlock).buttonStyle(.borderedProminent).disabled(authenticationContext != nil)
        }.onAppear(perform: unlock)
      } else if !store.storageHealthy {
        FinamiRecoveryView()
      } else {
        VStack(spacing: 0) {
          tabs.id(store.restartGeneration).finamiLookAdd($addRecord)
          undoBar
          // Reserve layout space rather than overlaying a nested bottom inset.
          if !keyboardVisible { dock }
        }
        // Below the lock nothing is seen, touched or read aloud, even if its window were missing.
        .opacity(locked ? 0 : 1).allowsHitTesting(!locked).accessibilityHidden(locked)
        // 2026-12-23: an earlier design becomes «Акцент», once, after a successful start or a restored copy.
        .onAppear { store.adoptNewDesignIfRetired() }
        .onChange(of: store.db.preferences?.design) { _ in store.adoptNewDesignIfRetired() }
        .task(id: phase) {
          guard phase == .active else {return}
          do { try await Task.sleep(nanoseconds: 350_000_000) } catch { return }
          Task { await FinamiAutoCopy.run(store) }
          while !Task.isCancelled {
            await store.refreshCapturesInBackground()
            // Activation already checks at once; while the app stays open a payment rarely arrives, so wake less often.
            do {try await Task.sleep(nanoseconds: store.capturePending.isEmpty ? 15_000_000_000 : 30_000_000_000)} catch {break}
          }
        }
      }
    }.overlay {
      if phase != .active && (hideAppSwitcher || lockEnabled) {
        FinamiPrivacyCover()
      }
    }.modifier(FinamiKeyboardObserver(visible: $keyboardVisible)).finamiKeyboardDismissal()
      .modifier(FinamiPrivacyShieldModifier(enabled: hideAppSwitcher || lockEnabled, locked: locked, reference: sceneReference))
      .onAppear { lockModel.unlock = { unlock() }; updateWidgets(); routeWidget() }
      .onChange(of: authError) { lockModel.message = $0 }
      .onChange(of: authenticationContext != nil) { lockModel.busy = $0 }
      .onChange(of: store.databaseVersion) { _ in updateWidgets() }
      .onChange(of: widgetShare) { _ in updateWidgets() }
      .onChange(of: lockEnabled) { enabled in
        if !enabled { cancelAuthentication(); lockState.disabled(); FinamiPrivacyShield.shared.unlock(in: sceneReference.scene) }
        updateWidgets()
      }
      .onChange(of: locked) { _ in routeWidget() }
      // Keep the unlocking frame free of reminder scheduling and service file writes.
      .task(id: phase == .active && !locked) {
        guard phase == .active, !locked else { return }
        do { try await Task.sleep(nanoseconds: 150_000_000) } catch { return }
        guard !Task.isCancelled else { return }
        store.reportUnfinishedSaves()
        store.synchronizeReminders()
      }
      .onChange(of: store.widgetRoute) { _ in routeWidget() }
      .alert("Встановити сповіщення нагадувань?", isPresented: $store.offerReminderActivation) {
        Button("Встановити") { store.activateReminders() }
        Button("Пізніше", role: .cancel) {}
      } message: { Text("Копію відновлено. Нагадування з копії не сповіщають на цьому iPhone, доки ти їх не встановиш. Це можна зробити й пізніше в «Нагадуваннях».") }
      .sheet(isPresented: $widgetAdd) { OpEditor(.new(Operation(category: "Без категорії", account: store.db.accounts.first?.id ?? cash))).environmentObject(store) }
      .sheet(isPresented: $conceptVoice) { FinamiVoice().environmentObject(store) }
      .sheet(isPresented: $conceptScan) {
        FinamiScanView().finamiInSheet("Закрити") { conceptScan = false }.environmentObject(store)
      }
      .sheet(item: $conceptExtra) { action in
        Group {
          switch action {
          case .transfer: OpEditor(.new(Operation(kind: .transfer, category: "Без категорії", account: store.db.accounts.first?.id ?? cash)))
          case .installment: ObligationEditor(.new(Obligation(kind: .installment)))
          case .subscription: SubscriptionEditor(.new(SubscriptionRecord()))
          case .goal: ObligationEditor(.new(Obligation(kind: .goal)))
          // Opened by openExtra: a debt starts with a question.
          case .debt, .reminder: EmptyView()
          }
        }.environmentObject(store)
      }
      .sheet(isPresented: $widgetCalendar) { CalendarView().finamiInSheet { widgetCalendar = false }.environmentObject(store) }
      .sheet(isPresented: $widgetPlanning) { FinamiPlanningView().finamiInSheet { widgetPlanning = false }.environmentObject(store) }
      .onChange(of: phase) { p in phaseChanged(p) }.alert(
      "Finami",
      isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })
    ) {
      Button("Гаразд") { store.error = nil }
    } message: {
      Text(store.error ?? "")
    }
  }
  private func cancelAuthentication() {
    let previous = authenticationContext
    authenticationContext = nil
    previous?.invalidate()
  }
  // Asked from the scene itself: the lock keeps this action, and a scenePhase kept with it would be an old one.
  private var inBackground: Bool { sceneReference.scene?.activationState == .background }
  func unlock() {
    guard locked, authenticationContext == nil, !inBackground else { return }
    let context = LAContext()
    var e: NSError?
    guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &e) else {
      authError = "Налаштуй код-пароль iPhone."
      return
    }
    authError = ""
    authenticationContext = context
    context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Відкрити особисті фінанси")
    { ok, err in
      DispatchQueue.main.async {
        guard authenticationContext === context else { return }
        authenticationContext = nil
        guard lockEnabled, !inBackground else { return }
        if ok {
          lockState.opened()
          FinamiPrivacyShield.shared.unlock(in: sceneReference.scene)
        }
        authError = ok ? "" : (err?.localizedDescription ?? "Спробуй ще раз")
      }
    }
  }
}
