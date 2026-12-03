#if os(tvOS)
import UIKit

/// A view that can move the focus to any of its descendants, e.g. `DivView`.
///
/// The focus engine moves the focus only to an item preferred by the environment that requests
/// the update, so `focus.next_focus_ids` targets are focused through the hosting view.
public protocol FocusRedirectHost: UIView {
  func redirectFocus(to target: UIView)
}

extension UIView {
  /// The focusable view of the element with the div id (accessibility identifier) `id`.
  func focusTarget(withID id: String) -> UIView? {
    guard let view = firstSubview(withAccessibilityID: id) else { return nil }
    return sequence(first: view, next: { $0 === self ? nil : $0.superview })
      .first { $0.canBecomeFocused } ?? view
  }

  private func firstSubview(withAccessibilityID id: String) -> UIView? {
    if accessibilityIdentifier == id {
      return self
    }
    for subview in subviews {
      if let found = subview.firstSubview(withAccessibilityID: id) {
        return found
      }
    }
    return nil
  }
}
#endif
