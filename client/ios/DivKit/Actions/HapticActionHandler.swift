import Foundation

#if os(iOS) || os(tvOS)
import UIKit
#endif

final class HapticActionHandler {
  func handle(_ action: DivActionHaptic, context: DivActionHandlingContext) {
    let feedback = action.resolveFeedback(context.expressionResolver)
    #if os(iOS)
    switch feedback {
    case .light:
      UIImpactFeedbackGenerator(style: .light).impactOccurred()
    case .medium:
      UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    case .heavy:
      UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    case .success:
      UINotificationFeedbackGenerator().notificationOccurred(.success)
    case .error:
      UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
    #else
    // tvOS has no haptic feedback generators. The feedback is still resolved so that
    // expression errors are reported the same way as on iOS.
    _ = feedback
    #endif
  }
}
