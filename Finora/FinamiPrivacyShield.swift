import SwiftUI
import UIKit

struct FinamiPrivacyCover: View {
    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground).ignoresSafeArea()
            VStack(spacing: 12) {
                Image(systemName: "lock.shield.fill").font(.largeTitle)
                Text("Finami").font(.title.bold())
            }
        }.accessibilityHidden(true)
    }
}

/// What the lock shows and the one action it has. Root fills it in; the cover of its window reads it.
@MainActor final class FinamiLockModel: ObservableObject {
    @Published var message = ""
    @Published var busy = false
    var unlock: () -> Void = {}
}
struct FinamiLockView: View {
    @ObservedObject var model: FinamiLockModel
    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground).ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: "lock.shield.fill").font(.system(size: 64)).foregroundStyle(finoraAccent).accessibilityHidden(true)
                Text("Finami").font(.largeTitle.bold())
                if !model.message.isEmpty { Text(model.message).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                Button("Розблокувати") { model.unlock() }.buttonStyle(.borderedProminent).disabled(model.busy).accessibilityIdentifier("qa.lock.unlock")
            }.padding()
        }.accessibilityAddTraits(.isModal)
    }
}

/// Covers one scene from its own window. A SwiftUI overlay stays below sheets, alerts and menus,
/// so an open editor would still show its amounts in the app switcher. Every scene has its own cover:
/// returning to one window must not uncover another.
@MainActor final class FinamiPrivacyShield {
    static let shared = FinamiPrivacyShield()
    private struct Cover {
        var window: UIWindow?
        var request = 0
        // Set while the app is locked: this window is then the lock itself and only lock/unlock changes it.
        var lock: FinamiLockModel?
        weak var previousKey: UIWindow?
    }
    private var covers: [ObjectIdentifier: Cover] = [:]
    private init() {}

    func show(in scene: UIWindowScene) {
        let key = ObjectIdentifier(scene)
        covers[key, default: Cover()].request += 1
        guard covers[key]?.window == nil else { return }
        let cover = UIWindow(windowScene: scene)
        cover.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.alert.rawValue + 1)
        // Match the app's own light or dark mode, which can differ from the system one.
        cover.overrideUserInterfaceStyle = scene.windows.first(where: { $0.isKeyWindow })?.traitCollection.userInterfaceStyle ?? .unspecified
        cover.rootViewController = UIHostingController(rootView: FinamiPrivacyCover())
        // Visible without becoming the key window, so the keyboard and focus stay where they were.
        cover.isHidden = false
        covers[key]?.window = cover
    }
    /// Turns the cover of this scene into the lock, above every sheet, alert and menu. The screens below stay as they were.
    /// false: there is no window to lock, so the caller must close the screens itself.
    func lock(in scene: UIWindowScene?, model: FinamiLockModel) -> Bool {
        guard let scene else { return false }
        show(in: scene)
        let key = ObjectIdentifier(scene)
        guard let window = covers[key]?.window, !window.isHidden, window.windowScene === scene else { return false }
        if covers[key]?.lock == nil {
            for other in scene.windows where other !== window { other.endEditing(true) }
            covers[key]?.previousKey = scene.windows.first { $0.isKeyWindow && $0 !== window }
            covers[key]?.lock = model
            window.rootViewController = UIHostingController(rootView: FinamiLockView(model: model))
            window.accessibilityViewIsModal = true
        }
        // The keyboard and VoiceOver work with the lock, not with the form below it.
        window.makeKey()
        return true
    }
    func unlock(in scene: UIWindowScene?) {
        guard let scene else { return }
        let key = ObjectIdentifier(scene)
        guard covers[key]?.lock != nil else { return }
        let previous = covers[key]?.previousKey
        covers[key]?.request += 1
        covers[key]?.lock = nil
        covers[key]?.previousKey = nil
        remove(key)
        previous?.makeKey()
    }
    func hide(in scene: UIWindowScene, after delay: TimeInterval = 0) {
        let key = ObjectIdentifier(scene)
        guard covers[key] != nil else { return }
        // Coming back does not open the lock.
        guard covers[key]?.lock == nil else { return }
        covers[key]?.request += 1
        let current = covers[key]?.request
        guard delay > 0 else { remove(key); return }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            // A newer show() or hide() for this scene replaces this request.
            guard let self, self.covers[key]?.request == current, self.covers[key]?.lock == nil else { return }
            self.remove(key)
        }
    }
    /// A closed scene releases its identifier, so its cover must not be left for the next one.
    func forget(_ scene: UIScene) {
        remove(ObjectIdentifier(scene))
        covers[ObjectIdentifier(scene)] = nil
    }
    // The counter stays, so an older delayed hide can never match a newer request.
    private func remove(_ key: ObjectIdentifier) {
        covers[key]?.window?.isHidden = true
        covers[key]?.window = nil
    }
}

final class FinamiSceneReference {
    weak var scene: UIWindowScene?
}
private final class FinamiSceneProbe: UIView {
    private let reference: FinamiSceneReference
    init(reference: FinamiSceneReference) {
        self.reference = reference
        super.init(frame: .zero)
        isUserInteractionEnabled = false
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("Created in code only") }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if let scene = window?.windowScene { reference.scene = scene }
    }
}
private struct FinamiSceneReader: UIViewRepresentable {
    let reference: FinamiSceneReference
    func makeUIView(context: Context) -> FinamiSceneProbe { FinamiSceneProbe(reference: reference) }
    func updateUIView(_ view: FinamiSceneProbe, context: Context) {}
}

/// UIKit reports the change before the app switcher appears, earlier than scenePhase.
struct FinamiPrivacyShieldModifier: ViewModifier {
    let enabled: Bool
    let locked: Bool
    // Root owns it: the lock needs the same scene.
    let reference: FinamiSceneReference
    // Until this view knows its scene, it accepts any. Covering one scene too many is safe, missing one is not.
    private func own(_ notification: Notification) -> UIWindowScene? {
        guard let scene = notification.object as? UIWindowScene else { return nil }
        if let mine = reference.scene, mine !== scene { return nil }
        return scene
    }
    func body(content: Content) -> some View {
        content
            .background { FinamiSceneReader(reference: reference).frame(width: 0, height: 0).allowsHitTesting(false).accessibilityHidden(true) }
            .onReceive(NotificationCenter.default.publisher(for: UIScene.willDeactivateNotification)) { notification in
                if enabled, let scene = own(notification) { FinamiPrivacyShield.shared.show(in: scene) }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIScene.didActivateNotification)) { notification in
                // After locking, stay covered until SwiftUI has closed the sheets that were open.
                if let scene = own(notification) { FinamiPrivacyShield.shared.hide(in: scene, after: locked ? 0.4 : 0) }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIScene.didDisconnectNotification)) { notification in
                if let scene = notification.object as? UIScene { FinamiPrivacyShield.shared.forget(scene) }
            }
    }
}
