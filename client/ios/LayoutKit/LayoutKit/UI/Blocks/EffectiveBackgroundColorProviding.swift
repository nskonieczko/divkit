#if os(iOS) || os(tvOS)
import UIKit
import VGSL

public protocol EffectiveBackgroundColorProviding {
  var effectiveBackgroundColor: UIColor? { get }
}
#endif
