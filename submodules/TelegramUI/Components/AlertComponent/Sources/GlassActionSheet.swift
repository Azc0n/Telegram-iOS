import UIKit
import Display
import ComponentFlow
import TelegramPresentationData

public func installGlassActionSheetPresentation() {
    if #available(iOS 26.0, *) {
        ActionSheetController.makePresentation = { rows, measure, dismiss in
            GlassActionSheet(rows: rows, measure: measure, dismiss: dismiss)
        }
        ActionSheetController.makeBodyPresentation = { GlassActionBody(theme: $0) }
        ActionSheetController.makeButtonPresentation = { GlassActionButton(theme: $0) }
    }
}

private final class GlassActionBody: ActionSheetBodyPresentation {
    let view = UIView()
    private let text = ComponentView<AlertComponentEnvironment>()
    private let environment: AlertComponentEnvironment

    init(theme: ActionSheetControllerTheme) {
        self.environment = AlertComponentEnvironment(sheetTheme: theme)
    }

    func update(item: ActionSheetTextItem, width: CGFloat, startsParagraphs: Bool, endsParagraphs: Bool) -> CGFloat {
        typealias Layout = AlertScreenComponent.Layout
        // The host already supplies the action inset and the space between rows.
        let side = Layout.contentInsets.left - Layout.actionInset
        let top = startsParagraphs ? Layout.contentInsets.top - Layout.actionInset : 0.0
        let bottom = endsParagraphs ? Layout.contentInsets.bottom - Layout.spacing : 0.0
        let size = self.text.update(transition: .immediate,
            component: AnyComponent(AlertTextComponent.body(for: item, palette: self.environment.actionSheet)),
            environment: { self.environment },
            containerSize: CGSize(width: max(0.0, width - 2.0 * side), height: .greatestFiniteMagnitude))
        if let textView = self.text.view {
            if textView.superview == nil { self.view.addSubview(textView) }
            textView.frame = CGRect(origin: CGPoint(x: side, y: top), size: size)
        }
        return top + size.height + bottom
    }
}

/// The original nodes keep their gestures, accessibility and callbacks. Only the
/// visible face of each action comes from Telegram's alert button component.
private final class GlassActionButton: ActionSheetButtonPresentation {
    let view = UIView()
    func height(for item: ActionSheetButtonItem, width: CGFloat) -> CGFloat {
        return AlertActionComponent.wrappedHeight(title: item.title, width: width)
    }
    private let environment: AlertComponentEnvironment
    private var button = ComponentView<AlertComponentEnvironment>()
    private var enabled: Bool?

    init(theme: ActionSheetControllerTheme) {
        self.environment = AlertComponentEnvironment(sheetTheme: theme)
    }

    func update(item: ActionSheetButtonItem, size: CGSize, highlighted: Bool) {
        guard size.width > 0.0, size.height > 0.0 else { return }
        if self.enabled != item.enabled {
            self.enabled = item.enabled
            self.button.view?.removeFromSuperview()
            self.button = ComponentView()
        }
        let palette = self.environment.actionSheet
        let theme: AlertActionComponent.Theme
        switch item.color {
        case .accent:
            theme = .generic(palette)
        case .destructive:
            theme = .destructive(palette, color: palette.destructiveActionTextColor)
        case .disabled:
            theme = .generic(palette, foreground: palette.disabledActionTextColor)
        }
        let _ = self.button.update(transition: .immediate, component: AnyComponent(AlertActionComponent(
            theme: theme,
            title: item.title, isHighlighted: highlighted, isEnabled: .single(item.enabled), progress: .single(false), wrapsTitle: true
        )), environment: { self.environment }, containerSize: size)
        if let buttonView = self.button.view as? AlertActionComponent.View {
            if buttonView.superview == nil { self.view.addSubview(buttonView) }
            buttonView.applySize(size: size, transition: .immediate)
            buttonView.frame = CGRect(origin: .zero, size: size)
        }
    }
}

private final class GlassActionSheet: ActionSheetPresentation {
    let itemSpacing = AlertScreenComponent.Layout.spacing
    private let panel = AlertScreenComponent.View(frame: .zero)
    var view: UIView { self.panel }
    private let clippingView = UIView()
    private let scrollView = UIScrollView()
    private let rows: UIView
    private let measure: (CGSize) -> CGSize
    private var appeared = false
    private var pendingEntrance: (() -> Void)?

    init(rows: UIView, measure: @escaping (CGSize) -> CGSize, dismiss: @escaping (Bool) -> Void) {
        self.rows = rows
        self.measure = measure
        rows.insetsLayoutMarginsFromSafeArea = false
        let inset = AlertScreenComponent.Layout.actionInset
        rows.layoutMargins = UIEdgeInsets(top: 0.0, left: inset, bottom: 0.0, right: inset)
        self.scrollView.contentInsetAdjustmentBehavior = .never
        self.scrollView.alwaysBounceVertical = false
        self.scrollView.delaysContentTouches = false
        self.scrollView.scrollsToTop = false
        self.scrollView.addSubview(rows)
        self.clippingView.clipsToBounds = true
        self.clippingView.layer.cornerCurve = .continuous
        self.clippingView.layer.cornerRadius = AlertScreenComponent.Layout.panelCornerRadius
        self.clippingView.addSubview(self.scrollView)
        self.panel.attachActionRows(self.clippingView)
        self.panel.dismissHostedActions = { dismiss(true) }
        self.panel.accessibilityViewIsModal = true
    }

    func update(layout: ContainerViewLayout, theme: ActionSheetControllerTheme, allowInputInset: Bool) {
        let inset = AlertScreenComponent.Layout.actionInset
        let keyboard = allowInputInset ? layout.inputHeight ?? 0.0 : 0.0
        let status = layout.statusBarHeight ?? 0.0
        let width = min(AlertScreenComponent.View.preferredWidth, max(0.0, layout.size.width - layout.safeInsets.left - layout.safeInsets.right - 2.0 * inset))
        let size = self.measure(CGSize(width: width, height: .greatestFiniteMagnitude))
        let viewportHeight = max(0.0, layout.size.height - max(status, layout.safeInsets.top) - max(keyboard, layout.intrinsicInsets.bottom) - 4.0 * inset)
        let height = min(viewportHeight, size.height)
        let panelSize = CGSize(width: width, height: height + 2.0 * inset)
        self.clippingView.frame = CGRect(origin: .zero, size: panelSize)
        self.scrollView.frame = CGRect(x: 0.0, y: inset, width: width, height: height)
        self.scrollView.contentSize = size
        self.scrollView.isScrollEnabled = size.height > height
        self.rows.frame = CGRect(origin: .zero, size: size)
        self.panel.overrideUserInterfaceStyle = theme.backgroundType == .dark ? .dark : .light
        self.panel.layoutPanel(size: panelSize, in: layout.size,
            statusBarHeight: status, inputInset: keyboard, safeInsets: layout.safeInsets,
            reservedCorners: layout.reservedCorners, isDark: theme.backgroundType == .dark, transition: .immediate)
        if let completion = self.pendingEntrance {
            self.pendingEntrance = nil
            self.panel.animateIn(completion: completion)
        }
    }

    func animateIn(completion: @escaping () -> Void) {
        if self.appeared { completion(); return }
        self.appeared = true
        if self.scrollView.bounds.width > 0.0 {
            self.panel.animateIn(completion: completion)
        } else {
            self.pendingEntrance = completion
        }
    }

    func animateOut(completion: @escaping () -> Void) {
        self.panel.animateOut(completion: completion)
    }
}
