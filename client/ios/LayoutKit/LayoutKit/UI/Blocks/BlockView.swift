#if os(iOS) || os(tvOS)
import UIKit

public typealias BlockView = BlockViewProtocol & UIView
#else
public typealias BlockView = AnyObject
#endif
