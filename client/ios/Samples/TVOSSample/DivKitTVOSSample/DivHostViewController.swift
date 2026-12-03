import DivKit
import UIKit

/// Renders `Sample.json`, a card that shows DivKit elements controlled with the Siri Remote.
final class DivHostViewController: UIViewController {
  private let divKitComponents = DivKitComponents()
  private lazy var divView = DivView(divKitComponents: divKitComponents)

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .black
    view.addSubview(divView)

    Task {
      await loadSample()
    }
  }

  override func viewWillLayoutSubviews() {
    super.viewWillLayoutSubviews()
    divView.frame = view.bounds
  }

  private func loadSample() async {
    guard let url = Bundle.main.url(forResource: "Sample", withExtension: "json"),
          let data = try? Data(contentsOf: url) else {
      assertionFailure("Sample.json is missing")
      return
    }
    await divView.setSource(DivViewSource(kind: .data(data), cardId: "TVOSSample"))
  }

  override var preferredFocusEnvironments: [UIFocusEnvironment] {
    [divView]
  }
}
