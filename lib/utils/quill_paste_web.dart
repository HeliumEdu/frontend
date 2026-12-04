import 'dart:js_interop';

import 'package:web/web.dart';

/// Registers document-level `copy`, `cut`, `paste`, and `keydown` event
/// listeners for the Quill editor on web.
///
/// **Copy and cut**: [onCopy] is called synchronously when the user copies or
/// cuts with the editor focused, removing a cut selection from the note. It
/// must return `({String html, String plain})` with the content to place on
/// the clipboard, or `null` for a collapsed/empty selection. The listener calls [ClipboardEvent.preventDefault] and writes
/// both representations via [ClipboardEvent.clipboardData.setData] — no
/// clipboard-write permission required.
///
/// **Paste**: [onPaste] is called with the raw clipboard HTML and plain text
/// read from [ClipboardEvent.clipboardData] (no clipboard-read permission
/// required). When the user triggers paste-without-formatting
/// (`Cmd+Shift+V` / `Ctrl+Shift+V`), html is passed as `null` so the caller
/// falls through to plain-text insertion.
///
/// All listeners run in capture phase so they fire before Flutter's textarea
/// handlers. Returns a single callback that removes all listeners; call it in
/// dispose.
void Function()? registerQuillClipboardListeners({
  required bool Function() isEditorFocused,
  required ({String html, String plain})? Function({required bool cut}) onCopy,
  required void Function(String? html, String? plainText) onPaste,
}) {
  bool pasteAsPlainText = false;

  final keydownListener = (JSAny? event) {
    if (!isEditorFocused()) return;
    final keyEvent = event as KeyboardEvent;
    if (keyEvent.key.toLowerCase() == 'v' &&
        keyEvent.shiftKey &&
        (keyEvent.metaKey || keyEvent.ctrlKey)) {
      pasteAsPlainText = true;
    }
  }.toJS;

  JSFunction copyListener({required bool cut}) => (JSAny? event) {
    if (!isEditorFocused()) return;
    final content = onCopy(cut: cut);
    if (content == null) return;
    final clipEvent = event as ClipboardEvent;
    clipEvent.preventDefault();
    clipEvent.clipboardData?.setData('text/html', content.html);
    clipEvent.clipboardData?.setData('text/plain', content.plain);
  }.toJS;
  final onCopyEvent = copyListener(cut: false);
  final onCutEvent = copyListener(cut: true);

  final pasteListener = (JSAny? event) {
    if (!isEditorFocused()) return;
    final clipEvent = event as ClipboardEvent;
    clipEvent.stopPropagation();
    clipEvent.preventDefault();
    final htmlRaw = clipEvent.clipboardData?.getData('text/html') ?? '';
    final plainRaw = clipEvent.clipboardData?.getData('text/plain') ?? '';
    final usePlainOnly = pasteAsPlainText;
    pasteAsPlainText = false;
    onPaste(
      usePlainOnly || htmlRaw.isEmpty ? null : htmlRaw,
      plainRaw.isEmpty ? null : plainRaw,
    );
  }.toJS;

  document.addEventListener('keydown', keydownListener, true.toJS);
  document.addEventListener('copy', onCopyEvent, true.toJS);
  document.addEventListener('cut', onCutEvent, true.toJS);
  document.addEventListener('paste', pasteListener, true.toJS);
  return () {
    document.removeEventListener('keydown', keydownListener, true.toJS);
    document.removeEventListener('copy', onCopyEvent, true.toJS);
    document.removeEventListener('cut', onCutEvent, true.toJS);
    document.removeEventListener('paste', pasteListener, true.toJS);
  };
}
