#if os(iOS) || os(tvOS)
import Foundation
import VGSL

public protocol BlockViewProtocol: AnyObject, VisibleBoundsTracking,
  EffectiveBackgroundColorProviding, LayoutReporterProvider {}
#endif
