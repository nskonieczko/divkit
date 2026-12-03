import Foundation

/// Focus-engine decoration of a block (tvOS): the `focus.border` to draw while the element is
/// focused, and whether focus changes have to be reported so that `focus.border` and
/// `focus.background` are applied through `updated(path:isFocused:)`.
public struct FocusedAppearance: Equatable {
  public let border: BlockBorder?
  public let reportsFocus: Bool

  public init(border: BlockBorder? = nil, reportsFocus: Bool = false) {
    self.border = border
    self.reportsFocus = reportsFocus
  }

  func merged(with other: FocusedAppearance?) -> FocusedAppearance {
    guard let other else { return self }
    return FocusedAppearance(
      border: border ?? other.border,
      reportsFocus: reportsFocus || other.reportsFocus
    )
  }
}
