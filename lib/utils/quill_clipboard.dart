import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:vsc_quill_delta_to_html/vsc_quill_delta_to_html.dart';

const _channel = MethodChannel('com.heliumedu.heliumapp/native');

/// Copies a note's selection with its formatting, and pastes it back with that
/// formatting anywhere in the app. Every copy path goes through here: the
/// selection menu, the keyboard shortcuts, and the Mac's Edit menu.
///
/// The clipboard gets both HTML, for apps that take formatting, and plain
/// text for those that don't. A paste of Helium's own last copy restores the
/// note's own formatting, which HTML can't carry exactly.
class QuillClipboard {
  QuillClipboard._();

  static String _copiedPlainText = '';
  static Delta _copiedDelta = Delta();

  /// Remembers the selection for [pasteCopied], removing it from the note when
  /// [cut], and returns what goes on the clipboard, or null when nothing is
  /// selected.
  static ({String html, String plain})? capture(
    QuillController controller, {
    required bool cut,
  }) {
    final selection = controller.selection;
    if (!selection.isValid || selection.isCollapsed) return null;
    final document = controller.document;
    _copiedPlainText = document.getPlainText(
      selection.start,
      selection.end - selection.start,
    );
    _copiedDelta = document.toDelta().slice(
      selection.start,
      _endWithLineFormatting(document, selection),
    );
    if (cut && !controller.readOnly) {
      controller.replaceText(
        selection.start,
        selection.end - selection.start,
        '',
        TextSelection.collapsed(offset: selection.start),
      );
    }
    return (html: _deltaToHtml(_copiedDelta), plain: _copiedPlainText);
  }

  static Future<void> copy(
    QuillController controller, {
    required bool cut,
  }) async {
    final copied = capture(controller, cut: cut);
    if (copied == null) return;
    await _channel.invokeMethod<void>('setClipboardRichText', {
      'html': copied.html,
      'plain': copied.plain,
    });
  }

  /// Pastes Helium's last copy, formatted, over [start] to [start] + [length]
  /// when [plainText] is still that copy. Returns whether it pasted.
  static bool pasteCopied(
    QuillController controller,
    String? plainText, {
    required int start,
    required int length,
  }) {
    if (plainText == null ||
        _copiedPlainText.isEmpty ||
        plainText.trimRight() != _copiedPlainText.trimRight()) {
      return false;
    }
    controller.replaceText(
      start,
      length,
      _copiedDelta,
      TextSelection.collapsed(offset: start + length),
    );
    return true;
  }

  /// [pasteCopied] for a paste from the system clipboard over the selection.
  static Future<bool> pasteCopiedFromClipboard(
    QuillController controller,
  ) async {
    final selection = controller.selection;
    final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
    return pasteCopied(
      controller,
      clipboard?.text,
      start: selection.start,
      length: selection.end - selection.start,
    );
  }

  static String _deltaToHtml(Delta delta) {
    final ops = delta.toJson().cast<Map<String, dynamic>>();
    return QuillDeltaToHtmlConverter(
      ops,
      ConverterOptions(
        sanitizerOptions: OpAttributeSanitizerOptions(
          allow8DigitHexColors: true,
        ),
      ),
    ).convert();
  }

  /// A line's own formatting (heading, list, quote) lives on its line break,
  /// so a selection of a whole line's text reaches one past it to carry that
  /// formatting along.
  static int _endWithLineFormatting(
    Document document,
    TextSelection selection,
  ) {
    final line = document.queryChild(selection.end).node;
    if (line is! Line || line.style.isEmpty) return selection.end;
    final lineBreak = line.documentOffset + line.length - 1;
    final coversLine =
        selection.end == lineBreak && selection.start <= line.documentOffset;
    return coversLine ? lineBreak + 1 : selection.end;
  }
}
