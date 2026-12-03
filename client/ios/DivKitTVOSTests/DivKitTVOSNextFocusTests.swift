#if os(tvOS)
@_spi(Legacy) import DivKit
@testable import LayoutKit
import UIKit
import XCTest

/// `focus.next_focus_ids` moves the remote focus to the specified elements on tvOS.
final class DivKitTVOSNextFocusTests: XCTestCase {
  private var window: UIWindow!
  private var divView: DivView!

  override func setUp() {
    super.setUp()
    divView = DivView(divKitComponents: DivKitComponents())
    window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080))
    window.rootViewController = TVFocusHostViewController(divView: divView)
    window.makeKeyAndVisible()

    divView.setSource(
      DivViewSource(kind: .json(Self.card), cardId: DivCardID(rawValue: "tvos_next_focus_test"))
    )
    waitUntil { self.focusableViews.count == 4 }
  }

  override func tearDown() {
    window.isHidden = true
    window = nil
    divView = nil
    super.tearDown()
  }

  func test_nextFocusIds_resolveTargetsForHeadings() throws {
    let first = try handler(at: 0)

    XCTAssertTrue(first.nextFocusTarget(from: first, heading: .right) === focusableViews[3])
    XCTAssertTrue(first.nextFocusTarget(from: first, heading: .down) === focusableViews[2])
  }

  func test_headingWithoutNextFocusId_usesFocusEngine() throws {
    let first = try handler(at: 0)

    XCTAssertNil(first.nextFocusTarget(from: first, heading: .left))
    XCTAssertNil(first.nextFocusTarget(from: first, heading: .up))
  }

  func test_elementWithoutNextFocusIds_usesFocusEngine() throws {
    let second = try handler(at: 1)

    XCTAssertNil(second.nextFocusTarget(from: second, heading: .right))
  }

  func test_unknownNextFocusId_usesFocusEngine() throws {
    let third = try handler(at: 2)

    XCTAssertNil(third.nextFocusTarget(from: third, heading: .right))
  }

  func test_nextFocusIdsOnlyElement_isNotFocusable() {
    let views = divView.allSubviews.filter {
      String(describing: type(of: $0)) == "DecoratingView" && $0.accessibilityIdentifier == "plain"
    }

    XCTAssertFalse(views.contains { $0.canBecomeFocused })
  }

  func test_redirectFocus_makesTargetPreferredFocusEnvironment() {
    let target = focusableViews[3]

    divView.redirectFocus(to: target)

    XCTAssertTrue(divView.preferredFocusEnvironments.first === target)
  }

  func test_redirectFocus_ignoresViewsOutsideOfDivView() {
    divView.redirectFocus(to: UIView())

    XCTAssertFalse(divView.preferredFocusEnvironments.first is UIView)
  }

  func test_focusEngine_movesFocusToNextFocusId() throws {
    let hostController = try XCTUnwrap(window.rootViewController as? TVFocusHostViewController)
    hostController.preferredFocusTarget = focusableViews[0]
    hostController.setNeedsFocusUpdate()
    hostController.updateFocusIfNeeded()
    waitUntil(timeout: 1) { self.focusableViews[0].isFocused }
    try XCTSkipUnless(
      focusableViews[0].isFocused,
      "The focus engine is not active without a host application"
    )

    divView.redirectFocus(to: focusableViews[3])

    waitUntil { self.focusableViews[3].isFocused }
    XCTAssertTrue(focusableViews[3].isFocused)
  }

  // MARK: - Helpers

  private var focusableViews: [UIView] {
    divView.allSubviews
      .filter { String(describing: type(of: $0)) == "DecoratingView" && $0.canBecomeFocused }
      .sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
  }

  private func handler(at index: Int) throws -> FocusChangeHandling {
    try XCTUnwrap(focusableViews[index] as? FocusChangeHandling)
  }

  private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition(), Date() < deadline {
      divView.setNeedsLayout()
      divView.layoutIfNeeded()
      RunLoop.main.run(until: Date().addingTimeInterval(0.02))
    }
  }

  private static func item(id: String, focus: [String: Any]? = nil) -> [String: Any] {
    var item: [String: Any] = [
      "type": "text",
      "id": id,
      "text": id,
      "margins": ["right": 40],
      "width": ["type": "fixed", "value": 300],
      "height": ["type": "fixed", "value": 200],
      "action": ["log_id": id, "url": "tvtest://\(id)"],
    ]
    if let focus {
      item["focus"] = focus
    }
    return item
  }

  private static let card: [String: Any] = [
    "card": [
      "log_id": "tvos_next_focus_test",
      "states": [[
        "state_id": 0,
        "div": [
          "type": "container",
          "orientation": "horizontal",
          "items": [
            item(id: "first", focus: ["next_focus_ids": ["right": "fourth", "down": "third"]]),
            item(id: "second"),
            item(id: "third", focus: ["next_focus_ids": ["right": "missing"]]),
            item(id: "fourth"),
            [
              "type": "text",
              "id": "plain",
              "text": "plain",
              "focus": ["next_focus_ids": ["left": "first"]],
            ],
          ],
        ],
      ]],
    ],
  ]
}
#endif
