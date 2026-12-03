#if os(tvOS)
@_spi(Legacy) import DivKit
@testable import LayoutKit
import UIKit
import XCTest

/// Select presses on the Siri Remote: `doubletap_actions` and `action_animation`.
final class DivKitTVOSPressTests: XCTestCase {
  private var window: UIWindow!
  private var divView: DivView!
  private var handledURLs: [URL] = []

  override func setUp() {
    super.setUp()
    handledURLs = []
    let components = DivKitComponents(
      urlHandler: DivUrlHandlerDelegate { [weak self] url in
        self?.handledURLs.append(url)
      }
    )
    divView = DivView(divKitComponents: components)
    window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080))
    window.rootViewController = TVFocusHostViewController(divView: divView)
    window.makeKeyAndVisible()

    divView.setSource(
      DivViewSource(kind: .json(Self.card), cardId: DivCardID(rawValue: "tvos_press_test"))
    )
    waitUntil { self.focusableViews.count == 3 }
  }

  override func tearDown() {
    window.isHidden = true
    window = nil
    divView = nil
    super.tearDown()
  }

  func test_twoSelectPresses_performDoubleTapActions_only() {
    let item = focusableViews[0]

    press(item)
    press(item)

    waitUntil { !self.handledURLs.isEmpty }
    wait(seconds: 0.5)
    XCTAssertEqual(handledURLs, [URL(string: "tvtest://double")!])
  }

  func test_singleSelectPress_onElementWithDoubleTap_performsActionsAfterInterval() {
    let item = focusableViews[0]

    press(item)
    XCTAssertTrue(handledURLs.isEmpty, "Must wait for a possible second press")

    waitUntil { !self.handledURLs.isEmpty }
    XCTAssertEqual(handledURLs, [URL(string: "tvtest://single")!])
  }

  func test_slowSelectPresses_performActionsTwice() {
    let item = focusableViews[0]

    press(item)
    wait(seconds: 0.5)
    press(item)
    wait(seconds: 0.5)

    XCTAssertEqual(
      handledURLs,
      [URL(string: "tvtest://single")!, URL(string: "tvtest://single")!]
    )
  }

  func test_selectPress_onElementWithoutDoubleTap_performsActionsImmediately() {
    press(focusableViews[1])

    waitUntil { !self.handledURLs.isEmpty }
    XCTAssertEqual(handledURLs, [URL(string: "tvtest://fade")!])
  }

  func test_selectPress_playsDefaultFadeActionAnimation() {
    let item = focusableViews[1]

    item.pressesBegan([TestPress(type: .select)], with: nil)
    XCTAssertEqual(item.alpha, 0.6, accuracy: 0.001)

    item.pressesEnded([TestPress(type: .select)], with: nil)
    waitUntil { item.alpha == 1 }
    XCTAssertEqual(item.alpha, 1, accuracy: 0.001)
  }

  func test_selectPress_playsScaleActionAnimation_andRestoresFocusScale() throws {
    let item = try XCTUnwrap(focusableViews[2] as? FocusChangeHandling)
    item.handleFocusChange(isFocused: true, coordinator: nil)

    item.pressesBegan([TestPress(type: .select)], with: nil)
    waitUntil { abs(item.transform.a - 0.8) < 0.001 }
    XCTAssertEqual(item.transform.a, 0.8, accuracy: 0.001)

    item.pressesEnded([TestPress(type: .select)], with: nil)
    waitUntil { abs(item.transform.a - 1.08) < 0.001 }
    XCTAssertEqual(item.transform.a, 1.08, accuracy: 0.001)
  }

  // MARK: - Helpers

  private var focusableViews: [UIView] {
    divView.allSubviews
      .filter { String(describing: type(of: $0)) == "DecoratingView" && $0.canBecomeFocused }
      .sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
  }

  private func press(_ view: UIView) {
    view.pressesBegan([TestPress(type: .select)], with: nil)
    view.pressesEnded([TestPress(type: .select)], with: nil)
  }

  private func wait(seconds: TimeInterval) {
    RunLoop.main.run(until: Date().addingTimeInterval(seconds))
  }

  private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition(), Date() < deadline {
      divView.setNeedsLayout()
      divView.layoutIfNeeded()
      RunLoop.main.run(until: Date().addingTimeInterval(0.02))
    }
  }

  private static func item(id: String, extra: [String: Any]) -> [String: Any] {
    [
      "type": "text",
      "id": id,
      "text": id,
      "margins": ["right": 40],
      "width": ["type": "fixed", "value": 400],
      "height": ["type": "fixed", "value": 225],
    ].merging(extra) { $1 }
  }

  private static let card: [String: Any] = [
    "card": [
      "log_id": "tvos_press_test",
      "states": [[
        "state_id": 0,
        "div": [
          "type": "container",
          "orientation": "horizontal",
          "items": [
            item(id: "double", extra: [
              "action": ["log_id": "single", "url": "tvtest://single"],
              "doubletap_actions": [["log_id": "double", "url": "tvtest://double"]],
            ]),
            item(id: "fade", extra: [
              "action": ["log_id": "fade", "url": "tvtest://fade"],
            ]),
            item(id: "scale", extra: [
              "action": ["log_id": "scale", "url": "tvtest://scale"],
              "action_animation": [
                "name": "scale",
                "start_value": 1.0,
                "end_value": 0.8,
                "duration": 50,
              ],
            ]),
          ],
        ],
      ]],
    ],
  ]
}

final class TestPress: UIPress {
  private let pressType: UIPress.PressType

  init(type: UIPress.PressType) {
    pressType = type
    super.init()
  }

  override var type: UIPress.PressType { pressType }
}
#endif
