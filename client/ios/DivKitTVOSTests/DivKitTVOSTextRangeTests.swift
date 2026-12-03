#if os(tvOS)
@_spi(Legacy) import DivKit
@testable import LayoutKit
import UIKit
import XCTest

/// `text.ranges[].actions` have no pointer to tap them on tvOS, so the text is focusable and a
/// Select press performs its range action, or offers a choice when there are several.
final class DivKitTVOSTextRangeTests: XCTestCase {
  private var window: UIWindow!
  private var hostController: TVFocusHostViewController!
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
    hostController = TVFocusHostViewController(divView: divView)
    window = UIWindow.makeTVTestWindow()
    window.rootViewController = hostController
    window.makeKeyAndVisible()

    divView.setSource(
      DivViewSource(kind: .json(Self.card), cardId: DivCardID(rawValue: "tvos_text_range_test"))
    )
    waitUntil { self.textViews.count == 3 }
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    handledURLs = []
  }

  override func tearDown() {
    hostController.presentedViewController?.dismiss(animated: false)
    window.isHidden = true
    window = nil
    hostController = nil
    divView = nil
    super.tearDown()
  }

  func test_onlyTextWithRangeActions_isFocusable() {
    XCTAssertEqual(textViews.filter(\.canBecomeFocused).count, 2)
  }

  func test_textWithRangeActions_hasNoTapRecognizer() throws {
    let view = try XCTUnwrap(textView(withRuns: 1))

    XCTAssertTrue(view.gestureRecognizers?.isEmpty ?? true)
  }

  func test_rangeActionRuns_listRangeTextsInOrder() throws {
    let view = try XCTUnwrap(textView(withRuns: 2))

    XCTAssertEqual(view.rangeActionRuns.map(\.text), ["terms", "privacy policy"])
  }

  func test_singleRange_isPerformedDirectly() throws {
    let view = try XCTUnwrap(textView(withRuns: 1))

    view.performRangeActions()

    waitUntil { !self.handledURLs.isEmpty }
    XCTAssertEqual(handledURLs, [URL(string: "tvtest://more")!])
  }

  func test_severalRanges_presentChoice() throws {
    try XCTSkipUnless(isHostedInApplication, "Presenting needs a host application")
    let view = try XCTUnwrap(textView(withRuns: 2))

    view.performRangeActions()

    waitUntil { self.hostController.presentedViewController is UIAlertController }
    let alert = try XCTUnwrap(hostController.presentedViewController as? UIAlertController)
    XCTAssertEqual(alert.actions.map(\.title), ["terms", "privacy policy", "Cancel"])
    XCTAssertTrue(handledURLs.isEmpty)
  }

  func test_focus_showsGlowWithoutTransform() throws {
    let view = try XCTUnwrap(textView(withRuns: 1))

    view.applyRangeActionFocusAppearance(isFocused: true)

    XCTAssertEqual(view.layer.shadowOpacity, TextBlockView.rangeActionFocusShadowOpacity)
    XCTAssertTrue(view.transform.isIdentity)

    view.applyRangeActionFocusAppearance(isFocused: false)

    XCTAssertEqual(view.layer.shadowOpacity, 0)
  }

  func test_focusEngine_focusesText() throws {
    try XCTSkipUnless(isHostedInApplication, "The focus engine needs a host application")
    let view = try XCTUnwrap(textView(withRuns: 1))

    hostController.preferredFocusTarget = view
    hostController.setNeedsFocusUpdate()
    hostController.updateFocusIfNeeded()

    waitUntil { view.isFocused }
    XCTAssertTrue(view.isFocused)
  }

  // MARK: - Helpers

  private var textViews: [TextBlockView] {
    divView.allSubviews.compactMap { $0 as? TextBlockView }
  }

  private func textView(withRuns count: Int) -> TextBlockView? {
    textViews.first { $0.rangeActionRuns.count == count }
  }

  private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition(), Date() < deadline {
      divView.setNeedsLayout()
      divView.layoutIfNeeded()
      RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }
  }

  private static func action(_ url: String) -> [[String: Any]] {
    [["log_id": url, "url": url]]
  }

  private static let card: [String: Any] = [
    "card": [
      "log_id": "tvos_text_range_test",
      "states": [
        [
          "state_id": 0,
          "div": [
            "type": "container",
            "items": [
              ["type": "text", "text": "Plain text"],
              [
                "type": "text",
                "text": "Read more",
                "ranges": [
                  ["start": 5, "end": 9, "actions": action("tvtest://more")],
                ],
              ],
              [
                "type": "text",
                "text": "Accept terms and privacy policy",
                "ranges": [
                  ["start": 7, "end": 12, "actions": action("tvtest://terms")],
                  ["start": 17, "end": 31, "actions": action("tvtest://privacy")],
                ],
              ],
            ],
          ],
        ],
      ],
    ],
  ]
}
#endif
