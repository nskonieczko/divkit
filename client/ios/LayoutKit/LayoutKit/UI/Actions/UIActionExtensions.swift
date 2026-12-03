#if os(iOS) || os(tvOS)
import UIKit
import VGSL
#endif

extension UserInterfaceAction {
  #if os(iOS) || os(tvOS)
  public typealias ResponderType = UIResponder
  #else
  public typealias ResponderType = AnyObject
  #endif

  public func perform(sendingFrom sender: ResponderType) {
    #if os(iOS) || os(tvOS)
    AnalyticsTouchEvent(touchType: .click, path: path).sendFrom(sender)
    UIActionEvent(uiAction: self, originalSender: sender).sendFrom(sender)
    #endif
  }

  public func performLongPress(sendingFrom sender: ResponderType) {
    #if os(iOS) || os(tvOS)
    AnalyticsTouchEvent(touchType: .longPress, path: path).sendFrom(sender)
    UIActionEvent(uiAction: self, originalSender: sender).sendFrom(sender)
    #endif
  }
}

extension [UserInterfaceAction] {
  public func perform(sendingFrom sender: UserInterfaceAction.ResponderType) {
    #if os(iOS) || os(tvOS)
    forEach {
      AnalyticsTouchEvent(touchType: .click, path: $0.path).sendFrom(sender)
    }

    map { UIActionEvent(uiAction: $0, originalSender: sender) }.sendFrom(sender)
    #endif
  }
}

#if os(iOS) || os(tvOS)
extension [Variable<UserInterfaceAction?>] {
  func perform(sendingFrom sender: UIResponder) {
    var actionHandler: UIActionEvent.Handler?
    var analyticsHandler: AnalyticsTouchEvent.Handler?
    var handlersResolved = false

    for provider in self {
      guard let action = provider.value else { continue }
      let event = UIActionEvent(uiAction: action, originalSender: sender)
      let analyticsEvent = AnalyticsTouchEvent(touchType: .click, path: action.path)
      if !handlersResolved {
        let responders = sequence(first: sender, next: { $0.next }).dropFirst()
        let actionTarget = responders.first { $0 is UIActionEventPerforming }
        let analyticsTarget = responders.first { $0 is AnalyticsTouchEventHandling }
        actionHandler = actionTarget.flatMap { event.makeHandler(responder: $0) }
        analyticsHandler = analyticsTarget.flatMap {
          analyticsEvent.makeHandler(responder: $0)
        }
        handlersResolved = true
      }
      analyticsHandler?(analyticsEvent, sender)
      actionHandler?(event, sender)
    }
  }
}
#endif
