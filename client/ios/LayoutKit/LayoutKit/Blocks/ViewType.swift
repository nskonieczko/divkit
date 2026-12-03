#if os(iOS) || os(tvOS)
import UIKit
#endif

#if os(iOS) || os(tvOS)
public typealias ViewType = UIView
#else
public typealias ViewType = AnyObject
#endif
