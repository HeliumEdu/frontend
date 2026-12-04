import Flutter
import UIKit

/// On a Mac, the Edit menu takes Cmd+C, Cmd+X and Cmd+V before Flutter sees
/// the keys and hands them to Flutter's text view, which copies and pastes
/// plain text only. This passes each to Flutter's own copy, cut or paste for
/// the focused field instead, so a note's formatting comes along. If Flutter
/// doesn't take it, the text view's own handling runs.
///
/// It replaces methods on the engine's private `FlutterTextInputView`: if a
/// future engine renames the class, the plain-text handling returns rather than
/// the app crashing.
enum MacEditMenu {
  private typealias EditAction = @convention(c) (AnyObject, Selector, AnyObject?) -> Void

  private static let actions = ["copy:": "copy", "cut:": "cut", "paste:": "paste"]

  static func install(channel: FlutterMethodChannel) {
    guard ProcessInfo.processInfo.isiOSAppOnMac,
      let textInputView = NSClassFromString("FlutterTextInputView")
    else { return }

    for (selectorName, action) in actions {
      let selector = NSSelectorFromString(selectorName)
      guard let method = class_getInstanceMethod(textInputView, selector) else { continue }
      let original = method_getImplementation(method)
      let forward: @convention(block) (AnyObject, AnyObject?) -> Void = { view, sender in
        channel.invokeMethod("editMenuAction", arguments: action) { handled in
          guard (handled as? Bool) != true else { return }
          unsafeBitCast(original, to: EditAction.self)(view, selector, sender)
        }
      }
      method_setImplementation(method, imp_implementationWithBlock(forward))
    }
  }
}
