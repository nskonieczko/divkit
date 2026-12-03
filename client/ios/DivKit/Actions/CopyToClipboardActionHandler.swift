import Foundation

#if os(iOS) || os(tvOS)
import UIKit
#endif

final class CopyToClipboardActionHandler {
  func handle(
    _ action: DivActionCopyToClipboard,
    context: DivActionHandlingContext
  ) {
    // tvOS has no pasteboard, so the action is a no-op there.
    #if os(iOS)
    let pasteboard = UIPasteboard.general
    switch action.content {
    case let .contentText(text):
      if let text = text.resolveValue(context.expressionResolver) {
        pasteboard.string = text
      }
    case let .contentUrl(url):
      if let url = url.resolveValue(context.expressionResolver) {
        pasteboard.url = url
      }
    }
    #endif
  }
}
