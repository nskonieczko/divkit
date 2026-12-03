import LayoutKit
import VGSL

protocol DivActionsHolder {
  var action: DivAction? { get }
  var actions: [DivAction]? { get }
  var actionAnimation: DivAnimation { get }
  var doubletapActions: [DivAction]? { get }
  var longtapActions: [DivAction]? { get }
  var pressStartActions: [DivAction]? { get }
  var pressEndActions: [DivAction]? { get }
  var hoverStartActions: [DivAction]? { get }
  var hoverEndActions: [DivAction]? { get }
  var focus: DivFocus? { get }

  func resolveCaptureFocusOnAction(_ resolver: ExpressionResolver) -> Bool
}

extension DivText: DivActionsHolder {}
extension DivImage: DivActionsHolder {}
extension DivSeparator: DivActionsHolder {}
extension DivGifImage: DivActionsHolder {}
extension DivContainer: DivActionsHolder {}
extension DivGrid: DivActionsHolder {}
extension DivState: DivActionsHolder {}

extension DivActionsHolder {
  fileprivate func makeActions(
    context: DivBlockModelingContext
  ) -> NonEmptyArray<UserInterfaceAction>? {
    (actions ?? action.asArray()).tapUIActions(context: context)
  }
}

extension Block {
  func addActions(
    context: DivBlockModelingContext,
    actionsHolder: DivActionsHolder?,
    clipToBounds: Bool
  ) -> Block {
    guard let actionsHolder else {
      return self
    }

    let actions = actionsHolder.makeActions(context: context)
    let doubletapActions = actionsHolder.doubletapActions?.nonEmptyUIActions(context: context)
    let longtapActions = actionsHolder.longtapActions?.nonEmptyUIActions(context: context)
      .map(LongTapActions.actions)
    let pressStartActions = actionsHolder.pressStartActions?.nonEmptyUIActions(context: context)
    let pressEndActions = actionsHolder.pressEndActions?.nonEmptyUIActions(context: context)
    let hoverStartActions = actionsHolder.hoverStartActions?.nonEmptyUIActions(context: context)
    let hoverEndActions = actionsHolder.hoverEndActions?.nonEmptyUIActions(context: context)
    #if os(tvOS)
    // On tvOS `focus.on_focus` / `focus.on_blur` are driven by the focus engine.
    let focusActions = actionsHolder.focus?.onFocus?.nonEmptyUIActions(context: context)
    let blurActions = actionsHolder.focus?.onBlur?.nonEmptyUIActions(context: context)
    // `focus.border` and `focus.background` are applied when the element reports its focus.
    let hasFocusedLook = actionsHolder.focus?.border != nil
      || actionsHolder.focus?.background != nil
    let nextFocusIds = actionsHolder.focus?.nextFocusIds.map {
      let resolver = context.expressionResolver
      return FocusedAppearance.NextFocusIds(
        up: $0.resolveUp(resolver),
        down: $0.resolveDown(resolver),
        left: $0.resolveLeft(resolver),
        right: $0.resolveRight(resolver)
      )
    }
    let focusedAppearance: FocusedAppearance? =
      hasFocusedLook || nextFocusIds?.isEmpty == false
        ? FocusedAppearance(reportsFocus: hasFocusedLook, nextFocusIds: nextFocusIds)
        : nil
    #else
    let focusActions: NonEmptyArray<UserInterfaceAction>? = nil
    let blurActions: NonEmptyArray<UserInterfaceAction>? = nil
    let focusedAppearance: FocusedAppearance? = nil
    #endif

    if actions == nil, doubletapActions == nil, longtapActions == nil,
       pressStartActions == nil, pressEndActions == nil,
       hoverStartActions == nil, hoverEndActions == nil,
       focusActions == nil, blurActions == nil, focusedAppearance == nil {
      return self
    }

    return addingDecorations(
      boundary: clipToBounds ? nil : .noClip,
      actions: actions,
      actionAnimation: actionsHolder.actionAnimation
        .resolveActionAnimation(context.expressionResolver),
      doubleTapActions: doubletapActions,
      longTapActions: longtapActions,
      pressStartActions: pressStartActions,
      pressEndActions: pressEndActions,
      hoverStartActions: hoverStartActions,
      hoverEndActions: hoverEndActions,
      path: context.path,
      captureFocusOnAction: actionsHolder.resolveCaptureFocusOnAction(context.expressionResolver),
      focusActions: focusActions,
      blurActions: blurActions,
      focusedAppearance: focusedAppearance
    )
  }
}
