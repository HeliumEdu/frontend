import UIKit

/// On a Mac, the text system rewrites text the iPad app has already taken
/// (`--` into a dash, `...` into an ellipsis, a word into its correction, an
/// accepted inline prediction) without Flutter seeing the change, so every
/// keystroke after it lands off by the difference until a new line. Flutter's
/// text view answers "no" to each of those assists on a Mac; iPhone and iPad
/// keep them.
///
/// Every Flutter text field and rich-text editor shares that view, so this
/// covers all of them.
///
/// It replaces getters on the engine's private `FlutterTextInputView`: if a
/// future engine renames the class, the assists return rather than the app
/// crashing.
enum MacTypingAssists {
  private static var disabledTraits: [String: Int] {
    var traits = [
      "smartDashesType": UITextSmartDashesType.no.rawValue,
      "smartQuotesType": UITextSmartQuotesType.no.rawValue,
      "autocorrectionType": UITextAutocorrectionType.no.rawValue,
      "smartInsertDeleteType": UITextSmartInsertDeleteType.no.rawValue,
    ]
    if #available(iOS 17, *) {
      traits["inlinePredictionType"] = UITextInlinePredictionType.no.rawValue
    }
    return traits
  }

  static func install() {
    guard ProcessInfo.processInfo.isiOSAppOnMac,
      let textInputView = NSClassFromString("FlutterTextInputView")
    else { return }

    for (getter, value) in disabledTraits {
      let answer: @convention(block) (AnyObject) -> Int = { _ in value }
      class_replaceMethod(
        textInputView,
        NSSelectorFromString(getter),
        imp_implementationWithBlock(answer),
        "q@:"
      )
    }
  }
}
