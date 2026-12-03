@testable import LayoutKit
import VGSL
import XCTest

final class FocusedAppearanceTests: XCTestCase {
  private let path = UIElementPath("card") + "item"
  private let otherPath = UIElementPath("card") + "other"
  private let border = BlockBorder(color: .red, width: 1)
  private let focusedBorder = BlockBorder(color: .blue, width: 4)

  func test_decoratingBlock_drawsFocusedBorder_onlyWhileFocused() throws {
    let block = try XCTUnwrap(decoratedBlock() as? DecoratingBlock)
    XCTAssertEqual(block.effectiveBorder, border)

    let focused = try block.updated(path: path, isFocused: true)
    XCTAssertTrue(focused.isFocused)
    XCTAssertEqual(focused.effectiveBorder, focusedBorder)

    let blurred = try focused.updated(path: path, isFocused: false)
    XCTAssertEqual(blurred.effectiveBorder, border)
  }

  func test_decoratingBlock_ignoresFocusOfOtherElements() throws {
    let block = try XCTUnwrap(decoratedBlock() as? DecoratingBlock)
    let updated = try block.updated(path: otherPath, isFocused: true)
    XCTAssertTrue(updated === block)
  }

  func test_decoratingBlockWithoutFocusedBorder_keepsBorder() throws {
    let block = try XCTUnwrap(
      EmptyBlock.zeroSized.addingDecorations(border: border, path: path) as? DecoratingBlock
    )
    let updated = try block.updated(path: path, isFocused: true)
    XCTAssertTrue(updated === block)
    XCTAssertEqual(updated.effectiveBorder, border)
  }

  func test_addingDecorations_mergesFocusedAppearance() throws {
    let block = decoratedBlock().addingDecorations(
      focusedAppearance: FocusedAppearance(reportsFocus: true)
    )
    let decorating = try XCTUnwrap(block as? DecoratingBlock)
    XCTAssertEqual(
      decorating.focusedAppearance,
      FocusedAppearance(border: focusedBorder, reportsFocus: true)
    )
  }

  func test_backgroundBlock_drawsFocusedBackground_onlyWhileFocused() throws {
    let block = BackgroundBlock(
      background: .solidColor(.red),
      child: EmptyBlock.zeroSized,
      focusedBackground: BackgroundBlock.FocusedBackground(
        path: path,
        background: .solidColor(.blue),
        isFocused: false
      )
    )
    XCTAssertEqual(block.effectiveBackground, .solidColor(.red))

    let focused = try block.updated(path: path, isFocused: true)
    XCTAssertEqual(focused.effectiveBackground, .solidColor(.blue))
    XCTAssertTrue(try focused.updated(path: otherPath, isFocused: true) === focused)

    let blurred = try focused.updated(path: path, isFocused: false)
    XCTAssertEqual(blurred.effectiveBackground, .solidColor(.red))
  }

  func test_focusUpdate_reachesFocusedBackgroundThroughDecorations() throws {
    let block = BackgroundBlock(
      background: .solidColor(.red),
      child: EmptyBlock.zeroSized,
      focusedBackground: BackgroundBlock.FocusedBackground(
        path: path,
        background: .solidColor(.blue),
        isFocused: false
      )
    ).addingDecorations(border: border, path: path)

    let updated = try XCTUnwrap(
      block.updated(path: path, isFocused: true) as? DecoratingBlock
    )
    let background = try XCTUnwrap(updated.child as? BackgroundBlock)
    XCTAssertEqual(background.effectiveBackground, .solidColor(.blue))
  }

  private func decoratedBlock() -> Block {
    EmptyBlock.zeroSized.addingDecorations(
      border: border,
      path: path,
      isFocused: false,
      focusedAppearance: FocusedAppearance(border: focusedBorder)
    )
  }
}
