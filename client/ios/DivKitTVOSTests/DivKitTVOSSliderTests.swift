#if os(tvOS)
@_spi(Legacy) import DivKit
@testable import LayoutKit
import UIKit
import VGSL
import XCTest

/// `div-slider` controlled with the Siri Remote: arrows step the value, Select switches thumbs.
final class DivKitTVOSSliderTests: XCTestCase {
  private var window: UIWindow!
  private var components: DivKitComponents!
  private var divView: DivView!
  private let cardId = DivCardID(rawValue: "tvos_slider_test")

  override func setUp() {
    super.setUp()
    setUpView(layoutDirection: .leftToRight)
  }

  private func setUpView(layoutDirection: UserInterfaceLayoutDirection) {
    components = DivKitComponents(layoutDirection: layoutDirection)
    divView = DivView(divKitComponents: components)
    window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080))
    window.rootViewController = TVFocusHostViewController(divView: divView)
    window.makeKeyAndVisible()
  }

  override func tearDown() {
    window.isHidden = true
    window = nil
    divView = nil
    components = nil
    super.tearDown()
  }

  func test_slider_isFocusable() throws {
    let slider = try loadSlider()

    XCTAssertTrue(slider.canBecomeFocused)
  }

  func test_disabledSlider_isNotFocusable() throws {
    let slider = try loadSlider(extra: ["is_enabled": false])

    XCTAssertFalse(slider.canBecomeFocused)
  }

  func test_rightArrow_increasesValueByRemoteStep() throws {
    let slider = try loadSlider()

    press(slider, .rightArrow)

    waitUntil { self.value("first") == 55 }
    XCTAssertEqual(value("first"), 55)
  }

  func test_leftArrow_decreasesValueByRemoteStep() throws {
    let slider = try loadSlider()

    press(slider, .leftArrow)
    press(slider, .leftArrow)

    waitUntil { self.value("first") == 40 }
    XCTAssertEqual(value("first"), 40)
  }

  func test_arrows_clampValueToRange() throws {
    let slider = try loadSlider()

    for _ in 0..<30 {
      press(slider, .rightArrow)
    }

    waitUntil { self.value("first") == 100 }
    XCTAssertEqual(value("first"), 100)
  }

  func test_smallRange_stepsByOne() throws {
    let slider = try loadSlider(extra: ["min_value": 0, "max_value": 5], initialValue: 2)

    press(slider, .rightArrow)

    waitUntil { self.value("first") == 3 }
    XCTAssertEqual(value("first"), 3)
  }

  func test_rtlSlider_rightArrowDecreasesValue() throws {
    window.isHidden = true
    setUpView(layoutDirection: .rightToLeft)
    let slider = try loadSlider()

    press(slider, .rightArrow)

    waitUntil { self.value("first") == 45 }
    XCTAssertEqual(value("first"), 45)
  }

  func test_select_switchesActiveThumb_onRangeSlider() throws {
    let slider = try loadSlider(
      extra: [
        "thumb_secondary_value_variable": "second",
        "thumb_secondary_style": Self.thumb,
      ],
      initialValue: 20
    )

    press(slider, .select)
    press(slider, .rightArrow)

    waitUntil { self.value("second") == 85 }
    XCTAssertEqual(value("first"), 20)
    XCTAssertEqual(value("second"), 85)
  }

  func test_select_doesNothing_onSingleThumbSlider() throws {
    let slider = try loadSlider()

    press(slider, .select)
    press(slider, .rightArrow)

    waitUntil { self.value("first") == 55 }
    XCTAssertEqual(value("first"), 55)
  }

  // MARK: - Helpers

  private func loadSlider(
    extra: [String: Any] = [:],
    initialValue: Int = 50
  ) throws -> UIView {
    let slider: [String: Any] = [
      "type": "slider",
      "width": ["type": "fixed", "value": 800],
      "thumb_value_variable": "first",
      "thumb_style": Self.thumb,
      "track_inactive_style": Self.track("#000000"),
      "track_active_style": Self.track("#0000ff"),
    ].merging(extra) { $1 }
    let card: [String: Any] = [
      "card": [
        "log_id": "tvos_slider_test",
        "variables": [
          ["type": "integer", "name": "first", "value": initialValue],
          ["type": "integer", "name": "second", "value": 80],
        ],
        "states": [["state_id": 0, "div": slider]],
      ],
    ]
    divView.setSource(DivViewSource(kind: .json(card), cardId: cardId))
    waitUntil { self.sliderView != nil }
    return try XCTUnwrap(sliderView)
  }

  private var sliderView: UIView? {
    divView.allSubviews.first { $0 is SliderView }
  }

  private func value(_ name: String) -> Int? {
    components.variablesStorage.getVariableValue(
      cardId: cardId,
      name: DivVariableName(rawValue: name)
    )
  }

  private func press(_ view: UIView, _ type: UIPress.PressType) {
    view.pressesBegan([TestPress(type: type)], with: nil)
    view.pressesEnded([TestPress(type: type)], with: nil)
  }

  private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition(), Date() < deadline {
      divView.setNeedsLayout()
      divView.layoutIfNeeded()
      RunLoop.main.run(until: Date().addingTimeInterval(0.02))
    }
  }

  private static let thumb: [String: Any] = [
    "type": "shape_drawable",
    "shape": [
      "type": "rounded_rectangle",
      "item_width": ["type": "fixed", "value": 20],
      "item_height": ["type": "fixed", "value": 20],
    ],
    "color": "#ff0000",
  ]

  private static func track(_ color: String) -> [String: Any] {
    [
      "type": "shape_drawable",
      "shape": ["type": "rounded_rectangle"],
      "color": color,
    ]
  }
}
#endif
