#if os(tvOS)
@_spi(Legacy) import DivKit
@testable import LayoutKit
import UIKit
import XCTest

/// `focus.border` and `focus.background` applied by the tvOS focus engine.
final class DivKitTVOSFocusAppearanceTests: XCTestCase {
  private var window: UIWindow!
  private var hostController: TVFocusHostViewController!
  private var divView: DivView!

  override func setUp() {
    super.setUp()
    divView = DivView(divKitComponents: DivKitComponents())
    hostController = TVFocusHostViewController(divView: divView)
    window = UIWindow.makeTVTestWindow()
    window.rootViewController = hostController
    window.makeKeyAndVisible()

    divView.setSource(
      DivViewSource(kind: .json(Self.card), cardId: DivCardID(rawValue: "tvos_focus_appearance"))
    )
    waitUntil { self.focusableViews.count == 2 }
  }

  override func tearDown() {
    window.isHidden = true
    window = nil
    hostController = nil
    divView = nil
    super.tearDown()
  }

  func test_elementWithFocusDecorationsOnly_isFocusable() {
    XCTAssertEqual(focusableViews.count, 2)
  }

  func test_focusEngine_appliesFocusBorderAndBackground_andRestoresThemOnBlur() throws {
    let decorated = focusableViews[0]
    XCTAssertEqual(decorated.layer.borderWidth, 0)
    XCTAssertTrue(hasBackground(Self.normalColor, in: decorated))

    focus(decorated)
    try XCTSkipUnless(decorated.isFocused, "Focus engine is not active in this test host")

    waitUntil { self.focusableViews[0].layer.borderWidth == 6 }
    let focused = focusableViews[0]
    XCTAssertEqual(focused.layer.borderWidth, 6)
    XCTAssertTrue(sameColor(focused.layer.borderColor, Self.borderColor))
    waitUntil { self.hasBackground(Self.focusedColor, in: self.focusableViews[0]) }
    XCTAssertTrue(hasBackground(Self.focusedColor, in: focusableViews[0]))
    XCTAssertTrue(focusableViews[0].isFocused, "Re-rendering must keep the focused view")

    focus(focusableViews[1])
    waitUntil { self.focusableViews[0].layer.borderWidth == 0 }
    XCTAssertEqual(focusableViews[0].layer.borderWidth, 0)
    XCTAssertTrue(hasBackground(Self.normalColor, in: focusableViews[0]))
  }

  func test_focusUpdate_appliesFocusBorderAndBackground_andRestoresThemOnBlur() {
    let decorated = focusableViews[0]
    let plain = focusableViews[1]
    XCTAssertEqual(decorated.layer.borderWidth, 0)
    XCTAssertTrue(hasBackground(Self.normalColor, in: decorated))

    simulateFocusUpdate(from: nil, to: decorated)
    waitUntil { self.focusableViews[0].layer.borderWidth == 6 }
    XCTAssertTrue(focusableViews[0] === decorated, "Re-rendering must reuse the focused view")
    XCTAssertEqual(decorated.layer.borderWidth, 6)
    XCTAssertTrue(sameColor(decorated.layer.borderColor, Self.borderColor))
    waitUntil { self.hasBackground(Self.focusedColor, in: decorated) }
    XCTAssertTrue(hasBackground(Self.focusedColor, in: decorated))

    simulateFocusUpdate(from: decorated, to: plain)
    waitUntil { decorated.layer.borderWidth == 0 }
    XCTAssertEqual(decorated.layer.borderWidth, 0)
    waitUntil { self.hasBackground(Self.normalColor, in: decorated) }
    XCTAssertTrue(hasBackground(Self.normalColor, in: decorated))
  }

  // MARK: - Helpers

  /// Mirrors `didUpdateFocus(in:with:)` without a focus system, which a hostless test bundle
  /// doesn't have.
  private func simulateFocusUpdate(from previous: UIView?, to next: UIView?) {
    (previous as? FocusChangeHandling)?.handleFocusChange(isFocused: false, coordinator: nil)
    (next as? FocusChangeHandling)?.handleFocusChange(isFocused: true, coordinator: nil)
  }

  private static let normalColor = UIColor(red: 0.2, green: 0.2, blue: 0.2, alpha: 1)
  private static let focusedColor = UIColor(red: 1, green: 1, blue: 1, alpha: 1)
  private static let borderColor = UIColor(red: 1, green: 0.8, blue: 0, alpha: 1)

  private var focusableViews: [UIView] {
    divView.allSubviews
      .filter { String(describing: type(of: $0)) == "DecoratingView" && $0.canBecomeFocused }
      .sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
  }

  private func hasBackground(_ color: UIColor, in view: UIView) -> Bool {
    ([view] + view.allSubviews).contains {
      sameColor($0.backgroundColor?.cgColor, color) || sameColor($0.layer.backgroundColor, color)
    }
  }

  private func sameColor(_ cgColor: CGColor?, _ color: UIColor) -> Bool {
    let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let lhs = cgColor?.converted(to: sRGB, intent: .defaultIntent, options: nil)?.components,
          let rhs = color.cgColor.converted(to: sRGB, intent: .defaultIntent, options: nil)?
          .components,
          lhs.count == rhs.count else { return false }
    return zip(lhs, rhs).allSatisfy { abs($0 - $1) < 0.01 }
  }

  private func focus(_ view: UIView) {
    hostController.preferredFocusTarget = view
    hostController.setNeedsFocusUpdate()
    hostController.updateFocusIfNeeded()
    waitUntil { view.isFocused }
  }

  private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition(), Date() < deadline {
      divView.setNeedsLayout()
      divView.layoutIfNeeded()
      RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }
  }

  private static let card: [String: Any] = [
    "card": [
      "log_id": "tvos_focus_appearance",
      "states": [[
        "state_id": 0,
        "div": [
          "type": "container",
          "orientation": "horizontal",
          "items": [
            [
              "type": "text",
              "id": "decorated",
              "text": "Decorated",
              "width": ["type": "fixed", "value": 400],
              "height": ["type": "fixed", "value": 225],
              "background": [["type": "solid", "color": "#333333"]],
              "focus": [
                "border": ["stroke": ["color": "#FFCC00", "width": 6.0]],
                "background": [["type": "solid", "color": "#FFFFFF"]],
              ],
            ],
            [
              "type": "text",
              "id": "plain",
              "text": "Plain",
              "margins": ["left": 40],
              "width": ["type": "fixed", "value": 400],
              "height": ["type": "fixed", "value": 225],
              "action": ["log_id": "plain", "url": "tvtest://plain"],
            ],
          ],
        ],
      ]],
    ],
  ]
}

final class TVFocusHostViewController: UIViewController {
  let divView: DivView
  weak var preferredFocusTarget: UIView?

  init(divView: DivView) {
    self.divView = divView
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) { fatalError() }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.addSubview(divView)
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    divView.frame = view.bounds
  }

  override var preferredFocusEnvironments: [UIFocusEnvironment] {
    preferredFocusTarget.map { [$0] } ?? super.preferredFocusEnvironments
  }
}

extension XCTestCase {
  /// `true` when the tests run inside a host application with a window scene. The focus engine
  /// and `UIControl` target-action delivery are only available there.
  var isHostedInApplication: Bool {
    UIApplication.shared.connectedScenes.contains { $0 is UIWindowScene }
  }
}

extension UIWindow {
  /// A full HD window. In a host application it joins the active window scene, so the focus
  /// engine drives it; in the hostless SwiftPM test bundle the focus engine is unavailable.
  static func makeTVTestWindow() -> UIWindow {
    let frame = CGRect(x: 0, y: 0, width: 1920, height: 1080)
    guard let scene = UIApplication.shared.connectedScenes
      .compactMap({ $0 as? UIWindowScene }).first else {
      return UIWindow(frame: frame)
    }
    let window = UIWindow(windowScene: scene)
    window.frame = frame
    return window
  }
}
#endif
