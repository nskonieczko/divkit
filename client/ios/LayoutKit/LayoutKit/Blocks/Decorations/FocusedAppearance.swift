import Foundation

/// Focus-engine decoration of a block (tvOS): the `focus.border` to draw while the element is
/// focused, and whether focus changes have to be reported so that `focus.border` and
/// `focus.background` are applied through `updated(path:isFocused:)`.
public struct FocusedAppearance: Equatable {
  /// Div ids of the elements that receive the focus when the remote moves it from the element,
  /// see `focus.next_focus_ids`.
  public struct NextFocusIds: Equatable {
    public let up: String?
    public let down: String?
    public let left: String?
    public let right: String?

    public init(up: String? = nil, down: String? = nil, left: String? = nil, right: String? = nil) {
      self.up = up
      self.down = down
      self.left = left
      self.right = right
    }

    public var isEmpty: Bool {
      up == nil && down == nil && left == nil && right == nil
    }

    func merged(with other: NextFocusIds?) -> NextFocusIds {
      NextFocusIds(
        up: up ?? other?.up,
        down: down ?? other?.down,
        left: left ?? other?.left,
        right: right ?? other?.right
      )
    }
  }

  public let border: BlockBorder?
  public let reportsFocus: Bool
  public let nextFocusIds: NextFocusIds?

  public init(
    border: BlockBorder? = nil,
    reportsFocus: Bool = false,
    nextFocusIds: NextFocusIds? = nil
  ) {
    self.border = border
    self.reportsFocus = reportsFocus
    self.nextFocusIds = nextFocusIds?.isEmpty == true ? nil : nextFocusIds
  }

  /// Whether the element has a focused look and must be focusable for it.
  var hasAppearance: Bool {
    border != nil || reportsFocus
  }

  func merged(with other: FocusedAppearance?) -> FocusedAppearance {
    guard let other else { return self }
    return FocusedAppearance(
      border: border ?? other.border,
      reportsFocus: reportsFocus || other.reportsFocus,
      nextFocusIds: nextFocusIds?.merged(with: other.nextFocusIds) ?? other.nextFocusIds
    )
  }
}
