#if os(tvOS)
@_spi(Legacy) import DivKit
@testable import LayoutKit
import UIKit
import VGSL
import XCTest

/// `div-select` on tvOS: options are presented in an action sheet instead of `UIPickerView`.
final class DivKitTVOSSelectTests: XCTestCase {
  private var window: UIWindow!
  private var components: DivKitComponents!
  private var divView: DivView!
  private var handledURLs: [URL] = []
  private let cardId = DivCardID(rawValue: "tvos_select_test")

  override func setUp() {
    super.setUp()
    handledURLs = []
    components = DivKitComponents(
      urlHandler: DivUrlHandlerDelegate { [weak self] url in
        self?.handledURLs.append(url)
      }
    )
    divView = DivView(divKitComponents: components)
    window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080))
    window.rootViewController = TVFocusHostViewController(divView: divView)
    window.makeKeyAndVisible()

    divView.setSource(DivViewSource(kind: .json(Self.card), cardId: cardId))
    waitUntil { self.selectView != nil }
  }

  override func tearDown() {
    window.rootViewController?.dismiss(animated: false)
    window.isHidden = true
    window = nil
    divView = nil
    components = nil
    super.tearDown()
  }

  func test_select_showsSelectedOptionText() throws {
    let textField = try XCTUnwrap(selectTextField)

    XCTAssertEqual(textField.text, "Second")
  }

  func test_beginEditing_presentsActionSheetWithOptions_insteadOfKeyboard() throws {
    let textField = try XCTUnwrap(selectTextField)

    let shouldBeginEditing = textField.delegate?.textFieldShouldBeginEditing?(textField)

    XCTAssertEqual(shouldBeginEditing, false)
    let alert = try XCTUnwrap(presentedAlert)
    XCTAssertEqual(alert.preferredStyle, .actionSheet)
    XCTAssertEqual(alert.title, "Pick a value")
    XCTAssertEqual(alert.actions.map(\.title), ["First", "Second", "Third", "Cancel"])
    XCTAssertEqual(alert.preferredAction?.title, "Second")
  }

  func test_presentSelection_performsOnFocusActions() throws {
    let view = try XCTUnwrap(selectView)

    view.presentSelection()

    waitUntil { !self.handledURLs.isEmpty }
    XCTAssertEqual(handledURLs, [URL(string: "tvtest://focus")!])
  }

  func test_presentSelection_isNotPresentedTwice() throws {
    let view = try XCTUnwrap(selectView)

    view.presentSelection()
    let alert = presentedAlert
    view.presentSelection()

    XCTAssertNotNil(alert)
    XCTAssertTrue(presentedAlert === alert)
  }

  func test_selectItem_updatesVariable_andPerformsOnBlurActions() throws {
    let view = try XCTUnwrap(selectView)
    view.presentSelection()

    view.selectItem(at: 2)

    waitUntil { self.value == "third" }
    XCTAssertEqual(value, "third")
    waitUntil { self.selectTextField?.text == "Third" }
    XCTAssertEqual(selectTextField?.text, "Third")
    XCTAssertEqual(
      handledURLs,
      [URL(string: "tvtest://focus")!, URL(string: "tvtest://blur")!]
    )
  }

  func test_selectItem_ignoresInvalidIndex() throws {
    let view = try XCTUnwrap(selectView)

    view.selectItem(at: 10)

    XCTAssertEqual(value, "second")
  }

  // MARK: - Helpers

  private var selectView: SelectionInputPresenting? {
    divView.allSubviews.lazy.compactMap { $0 as? SelectionInputPresenting }.first
  }

  private var selectTextField: UITextField? {
    selectView?.allSubviews.lazy.compactMap { $0 as? UITextField }.first { !$0.isHidden }
  }

  private var presentedAlert: UIAlertController? {
    window.rootViewController?.presentedViewController as? UIAlertController
  }

  private var value: String? {
    components.variablesStorage.getVariableValue(
      cardId: cardId,
      name: DivVariableName(rawValue: "choice")
    )
  }

  private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition(), Date() < deadline {
      divView.setNeedsLayout()
      divView.layoutIfNeeded()
      RunLoop.main.run(until: Date().addingTimeInterval(0.02))
    }
  }

  private static let card: [String: Any] = [
    "card": [
      "log_id": "tvos_select_test",
      "variables": [
        ["type": "string", "name": "choice", "value": "second"],
      ],
      "states": [[
        "state_id": 0,
        "div": [
          "type": "select",
          "id": "select",
          "width": ["type": "fixed", "value": 600],
          "value_variable": "choice",
          "hint_text": "Pick a value",
          "options": [
            ["value": "first", "text": "First"],
            ["value": "second", "text": "Second"],
            ["value": "third", "text": "Third"],
          ],
          "focus": [
            "on_focus": [["log_id": "focus", "url": "tvtest://focus"]],
            "on_blur": [["log_id": "blur", "url": "tvtest://blur"]],
          ],
        ],
      ]],
    ],
  ]
}
#endif
