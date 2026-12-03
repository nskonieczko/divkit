#if os(tvOS)
@_spi(Legacy) import DivKit
@testable import LayoutKit
import UIKit
import XCTest

final class DivKitTVOSFocusTests: XCTestCase {
  private var window: UIWindow!
  private var hostController: FocusHostViewController!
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
    hostController = FocusHostViewController(divView: divView)
    window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080))
    window.rootViewController = hostController
    window.makeKeyAndVisible()

    divView.setSource(
      DivViewSource(kind: .json(Self.card), cardId: DivCardID(rawValue: "tvos_focus_test"))
    )
    waitUntil { self.actionableViews.count == 3 }
  }

  override func tearDown() {
    window.isHidden = true
    window = nil
    hostController = nil
    divView = nil
    super.tearDown()
  }

  func test_galleryItemsWithActions_areFocusable() {
    XCTAssertEqual(actionableViews.count, 3)
    XCTAssertTrue(actionableViews.allSatisfy(\.canBecomeFocused))
  }

  func test_galleryCells_doNotTakeFocusThemselves() {
    let cells = divView.allSubviews.compactMap { $0 as? GenericCollectionViewCell }
    XCTAssertEqual(cells.count, 3)
    XCTAssertTrue(cells.allSatisfy { !$0.canBecomeFocused })
  }

  func test_blocksWithoutActions_areNotFocusable() {
    let focusable = divView.allSubviews.filter(\.canBecomeFocused)
    XCTAssertEqual(focusable.count, 3)
  }

  func test_selectPress_performsTapActions() {
    let item = actionableViews[1]

    item.pressesBegan([TestPress(type: .select)], with: nil)
    item.pressesEnded([TestPress(type: .select)], with: nil)

    waitUntil { !self.handledURLs.isEmpty }
    XCTAssertEqual(handledURLs, [URL(string: "tvtest://item/1")!])
  }

  func test_cancelledSelectPress_doesNotPerformActions() {
    let item = actionableViews[0]

    item.pressesBegan([TestPress(type: .select)], with: nil)
    item.pressesCancelled([TestPress(type: .select)], with: nil)

    XCTAssertTrue(handledURLs.isEmpty)
  }

  func test_otherPresses_doNotPerformActions() {
    let item = actionableViews[2]

    item.pressesBegan([TestPress(type: .playPause)], with: nil)
    item.pressesEnded([TestPress(type: .playPause)], with: nil)

    XCTAssertTrue(handledURLs.isEmpty)
  }

  func test_focusEngine_focusesItem_scalesIt_andPerformsOnFocusActions() throws {
    let first = actionableViews[0]
    hostController.preferredFocusTarget = first
    hostController.setNeedsFocusUpdate()
    hostController.updateFocusIfNeeded()
    waitUntil { first.isFocused }
    try XCTSkipUnless(first.isFocused, "Focus engine is not active in this test host")

    waitUntil { abs(first.transform.a - 1.08) < 0.001 }
    XCTAssertEqual(first.transform.a, 1.08, accuracy: 0.001)
    waitUntil { self.handledURLs.contains(URL(string: "tvtest://focus/0")!) }
    XCTAssertTrue(handledURLs.contains(URL(string: "tvtest://focus/0")!))

    let second = actionableViews[1]
    hostController.preferredFocusTarget = second
    hostController.setNeedsFocusUpdate()
    hostController.updateFocusIfNeeded()
    waitUntil { second.isFocused && first.transform.isIdentity }
    XCTAssertTrue(second.isFocused)
    XCTAssertTrue(first.transform.isIdentity)
    XCTAssertTrue(handledURLs.contains(URL(string: "tvtest://blur/0")!))
  }

  func test_focusChange_scalesItem_andPerformsOnFocusAndOnBlurActions() throws {
    let first = try XCTUnwrap(actionableViews[0] as? FocusChangeHandling)

    first.handleFocusChange(isFocused: true, coordinator: nil)
    XCTAssertEqual(first.transform.a, 1.08, accuracy: 0.001)
    waitUntil { self.handledURLs.contains(URL(string: "tvtest://focus/0")!) }
    XCTAssertEqual(handledURLs, [URL(string: "tvtest://focus/0")!])

    first.handleFocusChange(isFocused: false, coordinator: nil)
    XCTAssertTrue(first.transform.isIdentity)
    waitUntil { self.handledURLs.contains(URL(string: "tvtest://blur/0")!) }
    XCTAssertEqual(
      handledURLs,
      [URL(string: "tvtest://focus/0")!, URL(string: "tvtest://blur/0")!]
    )
  }

  // MARK: - Helpers

  private var actionableViews: [UIView] {
    divView.allSubviews
      .filter { String(describing: type(of: $0)) == "DecoratingView" && $0.canBecomeFocused }
      .sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
  }

  private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition(), Date() < deadline {
      divView.setNeedsLayout()
      divView.layoutIfNeeded()
      RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }
  }

  private static func item(_ index: Int) -> [String: Any] {
    var item: [String: Any] = [
      "type": "container",
      "width": ["type": "fixed", "value": 400],
      "height": ["type": "fixed", "value": 225],
      "background": [["type": "solid", "color": "#FF3366"]],
      "action": ["log_id": "item_\(index)", "url": "tvtest://item/\(index)"],
      "items": [["type": "text", "text": "Item \(index)"]],
    ]
    if index == 0 {
      item["focus"] = [
        "on_focus": [["log_id": "focus_0", "url": "tvtest://focus/0"]],
        "on_blur": [["log_id": "blur_0", "url": "tvtest://blur/0"]],
      ]
    }
    return item
  }

  private static let card: [String: Any] = [
    "card": [
      "log_id": "tvos_focus_test",
      "states": [[
        "state_id": 0,
        "div": [
          "type": "gallery",
          "width": ["type": "match_parent"],
          "height": ["type": "fixed", "value": 300],
          "item_spacing": 40,
          "items": (0..<3).map(item),
        ],
      ]],
    ],
  ]
}

private final class FocusHostViewController: UIViewController {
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

private final class TestPress: UIPress {
  private let pressType: UIPress.PressType

  init(type: UIPress.PressType) {
    pressType = type
    super.init()
  }

  override var type: UIPress.PressType { pressType }
}

extension UIView {
  var allSubviews: [UIView] {
    subviews + subviews.flatMap(\.allSubviews)
  }
}
#endif
