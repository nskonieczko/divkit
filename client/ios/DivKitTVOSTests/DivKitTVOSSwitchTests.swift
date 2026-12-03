#if os(tvOS)
@_spi(Legacy) import DivKit
@testable import LayoutKit
import UIKit
import VGSL
import XCTest

/// `div-switch` on tvOS is drawn by a focusable control that toggles on Select,
/// because `UISwitch` is unavailable.
final class DivKitTVOSSwitchTests: XCTestCase {
  private var window: UIWindow!
  private var hostController: TVFocusHostViewController!
  private var components: DivKitComponents!
  private var divView: DivView!
  private let cardId = DivCardID(rawValue: "tvos_switch_test")

  override func setUp() {
    super.setUp()
    components = DivKitComponents()
    divView = DivView(divKitComponents: components)
    hostController = TVFocusHostViewController(divView: divView)
    window = UIWindow.makeTVTestWindow()
    window.rootViewController = hostController
    window.makeKeyAndVisible()

    divView.setSource(DivViewSource(kind: .json(Self.card), cardId: cardId))
    waitUntil { self.switches.count == 2 }
  }

  override func tearDown() {
    window.isHidden = true
    window = nil
    hostController = nil
    divView = nil
    components = nil
    super.tearDown()
  }

  func test_switch_usesTVMetrics() throws {
    let control = try XCTUnwrap(switches.first)

    XCTAssertEqual(control.bounds.size, CGSize(width: 80, height: 48))
    XCTAssertEqual(control.layer.cornerRadius, 24)
  }

  func test_onlyEnabledSwitch_isFocusable() {
    XCTAssertEqual(switches.map(\.canBecomeFocused), [true, false])
  }

  func test_toggle_updatesVariable() throws {
    try XCTSkipUnless(isHostedInApplication, "UIControl actions need a host application")
    let control = try XCTUnwrap(switches.first)

    toggle(control)

    waitUntil { self.isOn == true }
    XCTAssertEqual(isOn, true)

    toggle(control)

    waitUntil { self.isOn == false }
    XCTAssertEqual(isOn, false)
  }

  func test_toggle_ignoresDisabledSwitch() throws {
    let control = try XCTUnwrap(switches.last)

    toggle(control)

    XCTAssertEqual(isDisabledOn, false)
  }

  func test_selectPress_isHandledByTapRecognizer() throws {
    let control = try XCTUnwrap(switches.first)
    let recognizers = control.gestureRecognizers?.compactMap { $0 as? UITapGestureRecognizer }

    XCTAssertEqual(
      recognizers?.first?.allowedPressTypes,
      [NSNumber(value: UIPress.PressType.select.rawValue)]
    )
  }

  func test_focusEngine_scalesFocusedSwitch() throws {
    let control = try XCTUnwrap(switches.first)
    hostController.preferredFocusTarget = control
    hostController.setNeedsFocusUpdate()
    hostController.updateFocusIfNeeded()
    waitUntil { control.isFocused }
    try XCTSkipUnless(control.isFocused, "Focus engine is not active in this test host")

    waitUntil { abs(control.transform.a - 1.08) < 0.001 }
    XCTAssertEqual(control.transform.a, 1.08, accuracy: 0.001)
  }

  // MARK: - Helpers

  private var switches: [UIControl] {
    ["enabled_switch", "disabled_switch"].compactMap(switchControl(withID:))
  }

  private func switchControl(withID id: String) -> UIControl? {
    divView.allSubviews
      .first { $0.accessibilityIdentifier == id }?
      .allSubviews
      .lazy
      .compactMap { $0 as? UIControl }
      .first { String(describing: type(of: $0)) == "TVSwitch" }
  }

  private func toggle(_ control: UIControl) {
    control.perform(NSSelectorFromString("toggle"))
  }

  private var isOn: Bool? {
    components.variablesStorage.getVariableValue(
      cardId: cardId,
      name: DivVariableName(rawValue: "is_on")
    )
  }

  private var isDisabledOn: Bool? {
    components.variablesStorage.getVariableValue(
      cardId: cardId,
      name: DivVariableName(rawValue: "disabled_on")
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
      "log_id": "tvos_switch_test",
      "variables": [
        ["type": "boolean", "name": "is_on", "value": false],
        ["type": "boolean", "name": "disabled_on", "value": false],
      ],
      "states": [[
        "state_id": 0,
        "div": [
          "type": "container",
          "items": [
            [
              "type": "switch",
              "id": "enabled_switch",
              "width": ["type": "wrap_content"],
              "is_on_variable": "is_on",
            ],
            [
              "type": "switch",
              "id": "disabled_switch",
              "width": ["type": "wrap_content"],
              "is_on_variable": "disabled_on",
              "is_enabled": false,
              "margins": ["top": 40],
            ],
          ],
        ],
      ]],
    ],
  ]
}
#endif
