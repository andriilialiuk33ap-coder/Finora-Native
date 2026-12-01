import SwiftUI
import UIKit

/// Remembers the navigation controller of each tab. Tapping the current tab again then closes its
/// opened screens (or scrolls to the top) and keeps the first screen's search, filters and rows.
/// Most links in the app are view-based, so NavigationPath could not close them.
@MainActor final class FinamiTabStacks {
    static let shared = FinamiTabStacks()
    private final class Reference {
        weak var controller: UINavigationController?
        init(_ controller: UINavigationController) { self.controller = controller }
    }
    private var references: [Int: Reference] = [:]
    private init() {}

    func register(_ controller: UINavigationController, tab: Int) {
        guard references[tab]?.controller !== controller else { return }
        references[tab] = Reference(controller)
    }
    /// False when the tab is unknown, so the caller can fall back to rebuilding it.
    func reselect(_ tab: Int) -> Bool {
        guard let controller = references[tab]?.controller else { return false }
        // Starting a second transition could leave SwiftUI and UIKit with different stacks.
        guard controller.transitionCoordinator == nil, controller.presentedViewController == nil else { return true }
        let animated = !UIAccessibility.isReduceMotionEnabled
        if controller.viewControllers.count > 1 {
            // UITabBarController makes the same call when its current tab is tapped again.
            controller.popToRootViewController(animated: animated)
        } else if let root = controller.topViewController?.view, let scroll = Self.verticalScroll(in: root) {
            scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: -scroll.adjustedContentInset.top), animated: animated)
        }
        return true
    }
    private static func verticalScroll(in view: UIView) -> UIScrollView? {
        if let scroll = view as? UIScrollView, !scroll.isHidden, scroll.contentSize.height > scroll.bounds.height { return scroll }
        for child in view.subviews {
            if let found = verticalScroll(in: child) { return found }
        }
        return nil
    }
}

private final class FinamiTabStackProbe: UIViewController {
    private let tabIndex: Int
    init(tab: Int) {
        self.tabIndex = tab
        super.init(nibName: nil, bundle: nil)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("Created in code only") }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
    }
    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        report()
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        report()
    }
    func report() {
        guard let navigation = navigationController else { return }
        FinamiTabStacks.shared.register(navigation, tab: tabIndex)
    }
}

private struct FinamiTabStackAnchor: UIViewControllerRepresentable {
    let tab: Int
    func makeUIViewController(context: Context) -> FinamiTabStackProbe { FinamiTabStackProbe(tab: tab) }
    func updateUIViewController(_ probe: FinamiTabStackProbe, context: Context) { probe.report() }
}

extension View {
    /// Place on the first screen inside a tab's NavigationStack.
    func finamiTabStack(_ tab: Int) -> some View {
        background {
            FinamiTabStackAnchor(tab: tab).frame(width: 0, height: 0).allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

/// Stays attached while the lock or recovery screen replaces the tabs. Listening inside the tabs could
/// miss the closing keyboard and leave the dock hidden after unlocking.
struct FinamiKeyboardObserver: ViewModifier {
    @Binding var visible: Bool
    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in visible = true }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in visible = false }
    }
}
