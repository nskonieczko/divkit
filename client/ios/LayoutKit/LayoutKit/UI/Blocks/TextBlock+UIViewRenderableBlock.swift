#if os(iOS) || os(tvOS)
import Foundation
import UIKit
import VGSL

typealias StringLayout = AttributedStringLayout<RunWithBoundsAttribute>

extension TextBlock {
  public static func makeBlockView() -> BlockView { TextBlockContainer() }

  public func configureBlockView(
    _ view: BlockView,
    observer _: ElementStateObserver?,
    overscrollDelegate _: ScrollDelegate?,
    renderingDelegate _: RenderingDelegate?
  ) {
    let textBlockContainer = view as! TextBlockContainer
    textBlockContainer.textGradientModel = gradientModel

    let intrinsicHeight: GetIntrinsicTextHeight? = if autoEllipsize {
      nil
    } else {
      { [weak self] width in
        self?.calculateTextIntrinsicContentHeight(for: width)
      }
    }

    textBlockContainer.model = .init(
      images: images + truncationImages,
      attachments: attachments + truncationAttachments,
      text: text,
      verticalPosition: verticalAlignment.position,
      source: Variable { [weak self] in self },
      accessibility: accessibilityElement,
      truncationToken: truncationToken,
      truncationPolicy: truncationPolicy,
      canSelect: canSelect,
      additionalTextInsets: additionalTextInsets,
      intrinsicHeight: intrinsicHeight,
      isFocused: isFocused
    )
  }

  public func canConfigureBlockView(_ view: BlockView) -> Bool {
    view is TextBlockContainer
  }
}

private final class TextBlockContainer: BlockView, VisibleBoundsTrackingLeaf {
  var layoutReporter: LayoutReporter?
  var textGradientModel: TextBlock.GradientModel? {
    didSet {
      guard textGradientModel == nil || textGradientModel != oldValue else {
        return
      }

      let isAnimated = textGradientModel?.animation != nil
      textBlockView.animatedGradientModel = isAnimated ? textGradientModel : nil
      textBlockView.animatedGradientView?.isWithinVisibleBounds = isTextVisible
      gradientContainerView = GradientContainerView(
        model: isAnimated ? nil : textGradientModel, mask: textBlockView
      )
      currentView = gradientContainerView ?? textBlockView
    }
  }

  var model: TextBlockView.Model! {
    didSet {
      guard model == nil || model != oldValue else {
        return
      }
      textBlockView.model = model
      gradientContainerView?.configureRangedTextColor(textBlockViewModel: model)
      isUserInteractionEnabled = model.isUserInteractionEnabled
      applyAccessibilityFromScratch(model.accessibility)
    }
  }

  private let textBlockView = TextBlockView()
  private var gradientContainerView: GradientContainerView?
  private var isTextVisible = true

  private var currentView: UIView? {
    didSet {
      guard currentView !== oldValue else {
        return
      }
      oldValue?.removeFromSuperview()
      if let currentView {
        addSubview(currentView)
      }
      setNeedsLayout()
    }
  }

  var effectiveBackgroundColor: UIColor? { backgroundColor }

  override init(frame: CGRect) {
    super.init(frame: frame)
    backgroundColor = .clear
    isUserInteractionEnabled = false
    layer.contentsGravity = .center
  }

  @available(*, unavailable)
  required init(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    layoutReporter?.willLayoutSubviews()

    let textFrame = if let intrinsicHeight = model.intrinsicHeight?(bounds.width),
                       intrinsicHeight > bounds.height {
      CGRect(
        origin: bounds.origin,
        size: CGSize(
          width: bounds.width,
          height: intrinsicHeight
        )
      )
    } else {
      bounds
    }
    textBlockView.frame = textFrame
    gradientContainerView?.frame = textFrame
    layoutReporter?.didLayoutSubviews()
  }

  func onVisibleBoundsChanged(from _: CGRect, to: CGRect) {
    isTextVisible = !to.isEmpty
    textBlockView.animatedGradientView?.isWithinVisibleBounds = isTextVisible
  }
}

typealias GetIntrinsicTextHeight = (CGFloat) -> CGFloat?

final class TextBlockView: UIView {
  struct Model: ReferenceEquatable {
    let images: [TextBlock.InlineImage]
    let attachments: [TextAttachment]
    let text: NSAttributedString
    let verticalPosition: NSAttributedString.VerticalPosition
    let source: Variable<AnyObject?>
    let accessibility: AccessibilityElement?
    let truncationToken: NSAttributedString?
    let truncationPolicy: TextTruncationPolicy
    let canSelect: Bool
    let additionalTextInsets: EdgeInsets
    let intrinsicHeight: GetIntrinsicTextHeight?
    let isFocused: Bool
  }

  override var canBecomeFirstResponder: Bool {
    model.canSelect
  }

  var model: Model! {
    didSet {
      guard model == nil || model != oldValue else {
        return
      }

      precondition(model.images.count == model.attachments.count)

      if model.images == oldValue?.images {
        imageRequests = model.images.indices
          .filter { model.attachments[$0].image == nil }
          .compactMap(requestImage)
      } else {
        imagesReferences = Array(repeating: nil, times: UInt(model.images.count))
        imageRequests = model.images.indices.compactMap(requestImage)
      }

      isUserInteractionEnabled = model.isUserInteractionEnabled

      configureRecognizers()
      selection = nil
      if model.text != oldValue?.text || model.truncationToken != oldValue?.truncationToken
        || model.verticalPosition != oldValue?.verticalPosition
        || model.additionalTextInsets != oldValue?.additionalTextInsets {
        animatedTextImage = nil
      }
      if animatedGradientView != nil {
        setNeedsLayout()
      }
      setNeedsDisplay()
    }
  }

  var animatedGradientModel: TextBlock.GradientModel? {
    didSet {
      guard animatedGradientModel != oldValue else {
        return
      }
      if let gradientModel = animatedGradientModel {
        if let animatedGradientView {
          animatedGradientView.model = gradientModel
        } else {
          animatedTextImage = nil
          let view = AnimatedTextGradientView(model: gradientModel)
          animatedGradientView = view
          addSubview(view)
          addSubview(selectionOverlayView)
        }
      } else {
        animatedGradientView?.removeFromSuperview()
        animatedGradientView = nil
        selectionOverlayView.removeFromSuperview()
      }
      setNeedsDisplay()
      setNeedsLayout()
    }
  }

  var animatedGradientView: AnimatedTextGradientView?

  var animatedTextImage: UIImage?
  var renderedBounds: CGRect = .zero
  var renderedScale: CGFloat = 0

  var selection: TextSelection? {
    didSet {
      selectionOverlayView.selection = selection
      setNeedsDisplay()
    }
  }

  var textLayout: StringLayout? {
    didSet {
      let runsWithMasks = textLayout?.runsWithMasks ?? []
      if oldValue?.runsWithMasks != runsWithMasks {
        updateMasksLayer(with: runsWithMasks)
      }
    }
  }

  private let selectionOverlayView = TextSelectionOverlayView()

  private var lastElementIndex: Int?

  private var masksLayer: TextMasksLayer?

  private var tapRecognizer: UITapGestureRecognizer? {
    didSet {
      oldValue.flatMap(removeGestureRecognizer(_:))
      tapRecognizer.flatMap(addGestureRecognizer(_:))
    }
  }

  private var hideSelectionMenuTapRecognizer: UITapGestureRecognizer? {
    didSet {
      oldValue.flatMap(removeGestureRecognizer(_:))
      hideSelectionMenuTapRecognizer.flatMap(addGestureRecognizer(_:))
    }
  }

  private var doubleTapSelectionRecognizer: UITapGestureRecognizer? {
    didSet {
      oldValue.flatMap(removeGestureRecognizer(_:))
      doubleTapSelectionRecognizer.flatMap(addGestureRecognizer(_:))
    }
  }

  private var longTapSelectionRecognizer: UILongPressGestureRecognizer? {
    didSet {
      oldValue.flatMap(removeGestureRecognizer(_:))
      longTapSelectionRecognizer.flatMap(addGestureRecognizer(_:))
    }
  }

  private var panSelectionRecognizer: UIPanGestureRecognizer? {
    didSet {
      oldValue.flatMap(removeGestureRecognizer(_:))
      panSelectionRecognizer.flatMap(addGestureRecognizer(_:))
    }
  }

  private var delayedSelectionTapGesture: UITapGestureRecognizer?

  private var imageRequests: [Cancellable] = [] {
    didSet {
      oldValue.forEach { $0.cancel() }
    }
  }

  private var imagesReferences: [UIImage?] = []

  override init(frame: CGRect) {
    super.init(frame: frame)

    contentMode = .redraw
    backgroundColor = .clear
    isUserInteractionEnabled = false
    layer.contentsGravity = .center
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if renderedScale != contentScaleFactor {
      animatedTextImage = nil
      setNeedsLayout()
      setNeedsDisplay()
    }
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    animatedGradientView?.frame = bounds
    selectionOverlayView.frame = bounds
    if renderedBounds != bounds || renderedScale != contentScaleFactor {
      animatedTextImage = nil
      renderedBounds = bounds
      renderedScale = contentScaleFactor
    }
    prepareAnimatedTextIfNeeded()
  }

  override func draw(_ rect: CGRect) {
    guard model != nil, let context = UIGraphicsGetCurrentContext() else {
      return
    }
    if animatedGradientView != nil {
      prepareAnimatedTextIfNeeded()
      animatedTextImage?.draw(in: bounds)
    } else {
      textLayout = drawText(in: context, rect: rect, glyphRenderer: nil)
      selection?.draw(rect)
    }
  }

  override func point(inside point: CGPoint, with _: UIEvent?) -> Bool {
    guard let textLayout else {
      return false
    }
    return model.canSelect && bounds.contains(point)
      || textLayout.runsWithAction.contains { $0.rect.contains(point) }
  }

  override func resignFirstResponder() -> Bool {
    let result = super.resignFirstResponder()
    #if !os(tvOS)
    NotificationCenter.default.removeObserver(
      self,
      name: UIMenuController.willHideMenuNotification,
      object: nil
    )
    #endif
    return result
  }

  override func canPerformAction(_ action: Selector, withSender _: Any?) -> Bool {
    action == #selector(copy(_:))
  }

  override func copy(_: Any?) {
    #if !os(tvOS)
    if let selection {
      UIPasteboard.general.string = selection.getSelectedText()
    }
    #endif

    selection = nil
    setNeedsDisplay()
  }

  func handleSelectionTapBegan(_ gesture: UIGestureRecognizer) {
    becomeFirstResponder()

    guard let textLayout else { return }

    #if !os(tvOS)
    UIMenuController.shared.hideMenu(animated: true)
    #endif
    let textModel = TextSelection.TextModel(layout: textLayout, text: model.text)
    let point = TextSelection.Point(
      point: gesture.location(in: gesture.view),
      viewBounds: bounds
    )

    selection = TextSelection(textModel: textModel, point: point) { [weak self] in
      guard let delayedSelectionTapGesture = self?.delayedSelectionTapGesture else { return }
      self?.handleSelectionTapEnded(delayedSelectionTapGesture)
      self?.delayedSelectionTapGesture = nil
    }
  }

  func handleSelectionTapEnded(_: UIGestureRecognizer) {
    #if !os(tvOS)
    guard let selectionRect = selection?.rect else {
      return
    }
    UIMenuController.shared.presentMenu(from: self, in: selectionRect)
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(resetSelecting),
      name: UIMenuController.willHideMenuNotification,
      object: nil
    )
    #endif
  }

  func drawText(
    in context: CGContext, rect: CGRect, glyphRenderer: GlyphRenderer?
  ) -> StringLayout {
    model.text.drawAndGetLayout(
      inContext: context,
      verticalPosition: model.verticalPosition,
      rect: rect,
      textInsets: model.additionalTextInsets,
      truncationToken: model.truncationToken,
      truncationPolicy: model.truncationPolicy,
      actionKey: RunWithBoundsAttribute.Key,
      backgroundKey: BackgroundAttribute.Key,
      borderKey: BorderAttribute.Key,
      rangeVerticalAlignmentKey: RangeVerticalAlignmentAttribute.Key,
      selectedRange: selection?.range,
      glyphRenderer: glyphRenderer
    )
  }

  private func updateMasksLayer(with runs: [MaskRun]) {
    guard !runs.isEmpty else {
      masksLayer?.removeFromSuperlayer()
      masksLayer = nil
      return
    }

    if masksLayer == nil {
      let maskLayer = TextMasksLayer()
      self.masksLayer = maskLayer
      layer.addSublayer(maskLayer)
    }

    masksLayer?.frame = bounds
    masksLayer?.update(with: runs)
  }

  // Text selection relies on touch gestures and the edit menu, which tvOS lacks.
  private static var isTextSelectionSupported: Bool {
    #if os(tvOS)
    false
    #else
    true
    #endif
  }

  // tvOS has no pointer to tap a range with, so the text gets focus and Select performs it.
  fileprivate static var isRangeActionFocusSupported: Bool {
    #if os(tvOS)
    true
    #else
    false
    #endif
  }

  #if os(tvOS)
  static let rangeActionFocusShadowRadius: CGFloat = 8
  static let rangeActionFocusShadowOpacity: Float = 0.9

  /// Range action titles and actions that a Select press on the focused text offers.
  var rangeActionRuns: [(text: String, actions: [UserInterfaceAction])] {
    model?.rangeActionRuns ?? []
  }

  override var canBecomeFocused: Bool {
    model?.hasRangeActions == true
  }

  override func didUpdateFocus(
    in context: UIFocusUpdateContext,
    with coordinator: UIFocusAnimationCoordinator
  ) {
    super.didUpdateFocus(in: context, with: coordinator)
    guard context.nextFocusedView === self || context.previouslyFocusedView === self else {
      return
    }
    let isFocused = context.nextFocusedView === self
    coordinator.addCoordinatedAnimations { [weak self] in
      self?.applyRangeActionFocusAppearance(isFocused: isFocused)
    }
  }

  /// A glow rather than a scale transform keeps the text frame untouched for layout.
  func applyRangeActionFocusAppearance(isFocused: Bool) {
    layer.shadowColor = UIColor.white.cgColor
    layer.shadowOffset = .zero
    layer.shadowRadius = Self.rangeActionFocusShadowRadius
    layer.shadowOpacity = isFocused ? Self.rangeActionFocusShadowOpacity : 0
  }

  override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
    guard presses.contains(where: { $0.type == .select }), model?.hasRangeActions == true else {
      super.pressesEnded(presses, with: event)
      return
    }
    performRangeActions()
  }

  /// Performs the only range action directly, or offers a choice when the text has several.
  func performRangeActions() {
    let runs = rangeActionRuns
    if runs.count == 1 {
      runs[0].actions.perform(sendingFrom: self)
      return
    }
    guard runs.count > 1,
          let presenter = window?.rootViewController?.topmostPresentedController,
          !(presenter is UIAlertController) else {
      return
    }
    let alert = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
    for run in runs {
      alert.addAction(UIAlertAction(title: run.text, style: .default) { [weak self] _ in
        guard let self else { return }
        run.actions.perform(sendingFrom: self)
      })
    }
    alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
    presenter.present(alert, animated: true)
  }
  #endif

  private func configureRecognizers() {
    if Self.isTextSelectionSupported, model.canSelect {
      let doubleTapSelectionRecognizer = UITapGestureRecognizer(
        target: self,
        action: #selector(handleSelectionDoubleTap(_:))
      )
      doubleTapSelectionRecognizer.numberOfTapsRequired = 2
      self.doubleTapSelectionRecognizer = doubleTapSelectionRecognizer

      self.longTapSelectionRecognizer = UILongPressGestureRecognizer(
        target: self,
        action: #selector(handleSelectionLongTap(_:))
      )

      let panSelectionRecognizer = UIPanGestureRecognizer(
        target: self,
        action: #selector(handleSelectionPan(_:))
      )
      panSelectionRecognizer.delegate = self
      self.panSelectionRecognizer = panSelectionRecognizer

      hideSelectionMenuTapRecognizer = UITapGestureRecognizer(
        target: self,
        action: #selector(handleHideSelectionMenuTap(_:))
      )
    } else {
      self.doubleTapSelectionRecognizer = nil
      self.longTapSelectionRecognizer = nil
      self.panSelectionRecognizer = nil
      self.hideSelectionMenuTapRecognizer = nil
    }

    // On tvOS range actions are performed by a Select press on the focused text instead.
    tapRecognizer = if !Self.isRangeActionFocusSupported, model.hasRangeActions {
      UITapGestureRecognizer(
        target: self,
        action: #selector(handleTap(_:))
      )
    } else {
      nil
    }
  }

  @objc private func handleHideSelectionMenuTap(_: UITapGestureRecognizer) {
    #if !os(tvOS)
    UIMenuController.shared.hideMenu(animated: true)
    #endif
  }

  @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
    guard gesture.state == .ended, let textLayout else {
      return
    }
    let tapLocation = gesture.location(in: gesture.view)
    for run in textLayout.runsWithAction {
      if run.rect.contains(tapLocation) {
        run.action.actions.perform(sendingFrom: self)
      }
    }
  }

  @objc private func handleSelectionLongTap(_ gesture: UILongPressGestureRecognizer) {
    switch gesture.state {
    case .began:
      handleSelectionTapBegan(gesture)
    case .ended:
      handleSelectionTapEnded(gesture)
    default:
      return
    }
  }

  @objc private func handleSelectionDoubleTap(_ gesture: UITapGestureRecognizer) {
    switch gesture.state {
    case .ended:
      delayedSelectionTapGesture = gesture
      handleSelectionTapBegan(gesture)
    default:
      return
    }
  }

  @objc private func handleSelectionPan(_ gesture: UIPanGestureRecognizer) {
    updateSelection(forPanAt: gesture.location(in: gesture.view), state: gesture.state)
  }

  func updateSelection(forPanAt point: CGPoint, state: UIGestureRecognizer.State) {
    let selectionPoint = TextSelection.Point(
      point: point,
      viewBounds: bounds
    )
    switch state {
    case .began:
      guard let selection else {
        return
      }

      selection.setActivePointer(to: selectionPoint)
      lastElementIndex = nil
    case .changed:
      guard let selection,
            let elementIndex = selection.elementIndex(at: selectionPoint.verticallyInverted),
            elementIndex != lastElementIndex else {
        return
      }

      lastElementIndex = elementIndex
      selection.moveSelection(elementIndex)
      selectionOverlayView.setNeedsDisplay()
    case .ended, .cancelled, .failed:
      lastElementIndex = nil
      selection?.showMenu(from: self)
    default:
      return
    }
    setNeedsDisplay()
  }

  @objc private func resetSelecting() {
    selection = nil
  }

  private func requestImage(at index: Int) -> Cancellable? {
    let modelImage = model.images[index]

    return modelImage.holder.requestImageWithCompletion {
      [source = model.source, weak self] in
      guard let strongSelf = self, let image = $0,
            strongSelf.model.source.value === source.value else { return }

      let tintedImage = image.withTintColor(
        modelImage.tintColor,
        mode: modelImage.tintMode
      )

      strongSelf.model.attachments[index].image = tintedImage
      strongSelf.imagesReferences[index] = image
      strongSelf.animatedTextImage = nil
      if strongSelf.animatedGradientView != nil {
        strongSelf.setNeedsLayout()
      }
      strongSelf.setNeedsDisplay()
    }
  }
}

extension TextBlockView: UIGestureRecognizerDelegate {
  override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
    if gestureRecognizer == panSelectionRecognizer,
       selection == nil {
      false
    } else {
      super.gestureRecognizerShouldBegin(gestureRecognizer)
    }
  }
}

extension Image {
  fileprivate func withTintColor(_ color: Color?, mode: TintMode) -> Image {
    guard
      let color else {
      return self
    }

    if mode == .sourceIn {
      return self.redrawn(withTintColor: color)
    }

    guard
      let coloredImage = ImageGeneratorType.constantColor(color: color.ciColor).imageGenerator(),
      let ciImage = self.ciImage ?? CIImage(image: self) else {
      return self
    }

    let tintModeFilter = { mode.composerType.imageComposer($0)(coloredImage)
    }

    let contentRect = CIVector(
      x: 0,
      y: 0,
      z: ciImage.extent.width,
      w: ciImage.extent.height
    )

    guard let filteredCIImage = combine(
      tintModeFilter,
      ImageCropType.crop(rect: contentRect).imageFilter
    )(ciImage) else {
      return self
    }

    let ciContext = CIContext(options: nil)
    guard let cgImage = ciContext.createCGImage(filteredCIImage, from: filteredCIImage.extent)
    else {
      return self
    }

    return Image(cgImage: cgImage)
  }
}

extension TintMode {
  fileprivate var composerType: ImageComposerType {
    switch self {
    case .sourceIn:
      .sourceIn
    case .sourceAtop:
      .sourceAtop
    case .darken:
      .darken
    case .lighten:
      .lighten
    case .multiply:
      .multiply
    case .screen:
      .screen
    }
  }
}

extension Alignment {
  fileprivate var position: NSAttributedString.VerticalPosition {
    switch self {
    case .leading: .top
    case .center: .center
    case .trailing: .bottom
    }
  }
}

extension NSAttributedString {
  fileprivate var hasActions: Bool {
    var hasActions = false
    enumerateAttribute(
      RunWithBoundsAttribute.Key,
      in: NSRange(location: 0, length: length)
    ) { value, _, stop in
      if (value as? RunWithBoundsAttribute)?.actions.isEmpty == false {
        hasActions = true
        stop.pointee = true
      }
    }
    return hasActions
  }
}

extension NSAttributedString {
  /// Ranges of text that carry actions, in reading order.
  fileprivate var actionRuns: [(text: String, actions: [UserInterfaceAction])] {
    var runs: [(text: String, actions: [UserInterfaceAction])] = []
    enumerateAttribute(
      RunWithBoundsAttribute.Key,
      in: NSRange(location: 0, length: length)
    ) { value, range, _ in
      guard let actions = (value as? RunWithBoundsAttribute)?.actions, !actions.isEmpty else {
        return
      }
      let text = attributedSubstring(from: range).string
        .trimmingCharacters(in: .whitespacesAndNewlines)
      runs.append((text: text, actions: actions))
    }
    return runs
  }
}

extension TextBlockView.Model {
  fileprivate var hasRangeActions: Bool {
    text.hasActions || truncationToken?.hasActions == true
  }

  fileprivate var isUserInteractionEnabled: Bool {
    canSelect || hasRangeActions
  }

  fileprivate var rangeActionRuns: [(text: String, actions: [UserInterfaceAction])] {
    text.actionRuns + (truncationToken?.actionRuns ?? [])
  }

  func updated(with newText: NSAttributedString) -> Self {
    .init(
      images: images,
      attachments: attachments,
      text: newText,
      verticalPosition: verticalPosition,
      source: source,
      accessibility: accessibility,
      truncationToken: truncationToken,
      truncationPolicy: truncationPolicy,
      canSelect: canSelect,
      additionalTextInsets: additionalTextInsets,
      intrinsicHeight: intrinsicHeight,
      isFocused: isFocused
    )
  }
}
#if os(tvOS)
extension UIViewController {
  fileprivate var topmostPresentedController: UIViewController {
    presentedViewController?.topmostPresentedController ?? self
  }
}
#endif
#endif
