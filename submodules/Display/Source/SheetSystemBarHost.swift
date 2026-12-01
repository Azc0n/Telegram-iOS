import UIKit

/// For sheets in Telegram’s own navigation hierarchy, forward the horizontal system-bar
/// preference through UIKit while the sheet is attached to its window.
public final class SheetSystemBarHost: UIView {
    private final class Controller: UIViewController {
        var insetsChanged: (() -> Void)?

        @available(iOS 27.1, *)
        override var preferredVerticalBarBehavior: UIVerticalBarBehavior { .disabled }

        override func viewSafeAreaInsetsDidChange() {
            super.viewSafeAreaInsetsDidChange()
            DispatchQueue.main.async { [weak self] in self?.insetsChanged?() }
        }
    }

    private let controller = Controller()
    public var insetsChanged: (() -> Void)? {
        didSet { self.controller.insetsChanged = self.insetsChanged }
    }

    public func adjustedLayout(_ layout: ContainerViewLayout) -> ContainerViewLayout {
        guard #available(iOS 27.1, *), let window = self.window else { return layout }
        // Telegram's window layout may still contain its vertical status island.
        // UIKit's window safe area follows the bar preference during the presentation.
        let insets = window.safeAreaInsets
        var result = layout
        result.safeInsets.top = insets.top
        result.safeInsets.left = insets.left
        result.safeInsets.right = insets.right
        result.reservedCorners = .none
        result.statusBarHeight = insets.top > 0.0 ? insets.top : nil
        return result
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        guard #available(iOS 27.1, *) else { return }
        let root = self.window?.rootViewController
        guard root !== self.controller.parent else { return }
        if let previous = self.controller.parent {
            self.controller.willMove(toParent: nil)
            self.controller.view.removeFromSuperview()
            self.controller.removeFromParent()
            previous.setNeedsUpdateOfVerticalBarConfiguration()
        }
        if let root {
            root.addChild(self.controller)
            let view = self.controller.view!
            view.isUserInteractionEnabled = false
            view.isAccessibilityElement = false
            view.backgroundColor = .clear
            view.frame = root.view.bounds
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            root.view.insertSubview(view, at: 0)
            self.controller.didMove(toParent: root)
            root.setNeedsUpdateOfVerticalBarConfiguration()
            DispatchQueue.main.async { [weak self] in self?.insetsChanged?() }
        }
    }
}
