#if os(iOS) || os(tvOS)
import Foundation
import UIKit
import VGSL

extension SwitchBlock {
  public static func makeBlockView() -> BlockView { SwitchBlockView() }

  public func configureBlockView(
    _ view: BlockView,
    observer _: ElementStateObserver?,
    overscrollDelegate _: ScrollDelegate?,
    renderingDelegate _: RenderingDelegate?
  ) {
    (view as! SwitchBlockView).model = SwitchBlockView.Model(
      on: on,
      enabled: enabled,
      action: action,
      onTintColor: onTintColor,
      accessibility: accessibilityElement
    )
  }

  public func canConfigureBlockView(_ view: BlockView) -> Bool {
    view is SwitchBlockView
  }
}

private final class SwitchBlockView: BlockView, VisibleBoundsTrackingLeaf {
  struct Model {
    let on: Binding<Bool>
    let enabled: Bool
    let action: UserInterfaceAction?
    let onTintColor: Color?
    let accessibility: AccessibilityElement?
  }

  var model: Model! {
    didSet {
      if aSwitch.isOn != model.on.value {
        aSwitch.isOn = model.on.value
      }
      if aSwitch.isEnabled != model.enabled {
        aSwitch.isEnabled = model.enabled
      }
      if aSwitch.onTintColor != model.onTintColor?.systemColor {
        aSwitch.onTintColor = model.onTintColor?.systemColor
      }
      applyAccessibilityFromScratch(model.accessibility)
    }
  }

  private var aSwitch: SystemSwitch

  var effectiveBackgroundColor: UIColor? { backgroundColor }

  init() {
    aSwitch = SystemSwitch()
    #if os(tvOS)
    aSwitch.tintColor = UIColor(white: 0.5, alpha: 0.5)
    #else
    aSwitch.tintColor = UIColor(white: 0, alpha: 0.1)
    #endif
    #if !os(tvOS)
    aSwitch.isExclusiveTouch = true
    #endif

    super.init(frame: aSwitch.frame)

    addSubview(aSwitch)

    aSwitch.addTarget(
      self,
      action: #selector(handleTap),
      for: .valueChanged
    )
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func layoutSubviews() {
    super.layoutSubviews()

    aSwitch.center = bounds.center
  }

  @objc func handleTap() {
    if let action = model.action {
      action.perform(sendingFrom: self)
    }
    model.on.value = aSwitch.isOn
  }
}

#if os(tvOS)
private typealias SystemSwitch = TVSwitch

/// `UISwitch` is unavailable on tvOS. This is a minimal drawn replacement that
/// keeps the same metrics, can be focused and toggles on Select.
private final class TVSwitch: UIControl {
  var isOn = false {
    didSet { setNeedsLayout() }
  }

  var onTintColor: UIColor? {
    didSet { setNeedsLayout() }
  }

  override var isEnabled: Bool {
    didSet { alpha = isEnabled ? 1 : 0.5 }
  }

  override var canBecomeFocused: Bool { isEnabled }

  private let thumb = UIView()
  private let thumbInset: CGFloat = 4

  init() {
    super.init(frame: CGRect(origin: .zero, size: uiSwitchSize))
    layer.cornerRadius = bounds.height / 2
    thumb.backgroundColor = .white
    thumb.isUserInteractionEnabled = false
    addSubview(thumb)
    addGestureRecognizer(modified(UITapGestureRecognizer(
      target: self,
      action: #selector(toggle)
    )) {
      $0.allowedPressTypes = [NSNumber(value: UIPress.PressType.select.rawValue)]
    })
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    backgroundColor = isOn ? (onTintColor ?? .systemGreen) : (tintColor ?? .lightGray)
    layer.cornerRadius = bounds.height / 2
    let side = bounds.height - thumbInset * 2
    thumb.frame = CGRect(
      x: isOn ? bounds.width - side - thumbInset : thumbInset,
      y: thumbInset,
      width: side,
      height: side
    )
    thumb.layer.cornerRadius = side / 2
  }

  override func didUpdateFocus(
    in context: UIFocusUpdateContext,
    with coordinator: UIFocusAnimationCoordinator
  ) {
    super.didUpdateFocus(in: context, with: coordinator)
    let isFocused = context.nextFocusedView === self
    coordinator.addCoordinatedAnimations { [weak self] in
      self?.transform = isFocused ? CGAffineTransform(scaleX: 1.08, y: 1.08) : .identity
    }
  }

  @objc private func toggle() {
    guard isEnabled else { return }
    isOn.toggle()
    sendActions(for: .valueChanged)
  }
}
#else
private typealias SystemSwitch = UISwitch
#endif
#endif
