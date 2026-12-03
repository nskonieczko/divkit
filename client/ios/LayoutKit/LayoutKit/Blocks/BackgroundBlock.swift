import CoreGraphics
import Foundation
import VGSL

public final class BackgroundBlock: BlockWithLayout, WrapperBlock {
  typealias Layout = CGRect

  /// `focus.background` of an element, applied while the focus engine focuses it (tvOS).
  public struct FocusedBackground: Equatable {
    public let path: UIElementPath
    public let background: Background
    public let isFocused: Bool

    public init(path: UIElementPath, background: Background, isFocused: Bool) {
      self.path = path
      self.background = background
      self.isFocused = isFocused
    }
  }

  public let background: Background
  public let child: Block
  public let cornerRadius: CGFloat
  public let focusedBackground: FocusedBackground?

  /// The background to draw: `focus.background` while the element is focused, if it has one.
  public var effectiveBackground: Background {
    guard let focusedBackground, focusedBackground.isFocused else { return background }
    return focusedBackground.background
  }

  public init(
    background: Background,
    child: Block,
    cornerRadius: CGFloat = 0.0,
    focusedBackground: FocusedBackground? = nil
  ) {
    self.background = background
    self.child = child
    self.cornerRadius = cornerRadius
    self.focusedBackground = focusedBackground
  }

  public static func ==(lhs: BackgroundBlock, rhs: BackgroundBlock) -> Bool {
    lhs.background == rhs.background &&
      lhs.child == rhs.child &&
      lhs.cornerRadius == rhs.cornerRadius &&
      lhs.focusedBackground == rhs.focusedBackground
  }

  public func equals(_ other: Block) -> Bool {
    guard let other = other as? BackgroundBlock else {
      return false
    }

    return self == other
  }

  public func makeCopy(wrapping block: Block) -> BackgroundBlock {
    BackgroundBlock(
      background: background,
      child: block,
      cornerRadius: cornerRadius,
      focusedBackground: focusedBackground
    )
  }

  public func updated(path: UIElementPath, isFocused: Bool) throws -> BackgroundBlock {
    let newChild = try child.updated(path: path, isFocused: isFocused)
    var newFocusedBackground = focusedBackground
    if let focusedBackground, focusedBackground.path == path,
       focusedBackground.isFocused != isFocused {
      newFocusedBackground = FocusedBackground(
        path: path,
        background: focusedBackground.background,
        isFocused: isFocused
      )
    }
    guard newChild !== child || newFocusedBackground != focusedBackground else { return self }
    return BackgroundBlock(
      background: background,
      child: newChild,
      cornerRadius: cornerRadius,
      focusedBackground: newFocusedBackground
    )
  }

  func laidOutHierarchy(for size: CGSize) -> (BackgroundBlock, Layout) {
    let laidOutChild = child.laidOut(for: size)
    let block = BackgroundBlock(
      background: background,
      child: laidOutChild,
      cornerRadius: cornerRadius,
      focusedBackground: focusedBackground
    )
    return (block, CGRect(origin: .zero, size: size))
  }
}

extension BackgroundBlock {
  public func getImageHolders() -> [ImageHolder] {
    child.getImageHolders() + background.getImageHolders()
      + (focusedBackground?.background.getImageHolders() ?? [])
  }

  public func getRemoteURLs() -> [URL] {
    child.getRemoteURLs() + background.getRemoteURLs()
      + (focusedBackground?.background.getRemoteURLs() ?? [])
  }
}

extension Block {
  public func with(background: Background) -> BackgroundBlock {
    BackgroundBlock(background: background, child: self)
  }
}
