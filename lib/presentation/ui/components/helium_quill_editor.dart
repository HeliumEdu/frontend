import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:flutter_quill_delta_from_html/flutter_quill_delta_from_html.dart';
import 'package:heliumapp/utils/platform_behavior.dart';
import 'package:heliumapp/utils/quill_clipboard.dart';
import 'package:heliumapp/utils/quill_helpers.dart';
import 'package:heliumapp/utils/quill_html_sanitizers.dart';
import 'package:heliumapp/utils/quill_paste.dart';

/// Copy and paste keep a note's formatting, through [QuillClipboard]:
///
/// - **Outbound**: copy and cut, from the keyboard or the selection menu, put
///   both HTML and plain text on the clipboard. On web, the browser `copy`
///   and `cut` events (no clipboard-write permission) carry them.
/// - **Within the app**: a paste of Helium's own last copy, in this editor or
///   another, restores its formatting exactly.
/// - **Web inbound**: intercepts the browser `paste` event (no clipboard-read
///   permission) and converts clipboard HTML via [HtmlToDelta]. Elsewhere,
///   flutter_quill's own rich paste converts it.
class HeliumQuillEditor extends StatefulWidget {
  final QuillController controller;

  /// If provided, this focus node is used for both the editor and clipboard
  /// focus detection. If omitted, an internal focus node is created.
  final FocusNode? focusNode;
  final QuillEditorConfig config;

  /// Accessibility name for the editor, which flutter_quill leaves unnamed and
  /// unmarked as a text field.
  final String semanticsLabel;

  const HeliumQuillEditor({
    super.key,
    required this.controller,
    required this.semanticsLabel,
    this.focusNode,
    this.config = const QuillEditorConfig(),
  });

  @override
  State<HeliumQuillEditor> createState() => _HeliumQuillEditorState();
}

class _HeliumQuillEditorState extends State<HeliumQuillEditor> {
  late final FocusNode _ownFocusNode;
  late final ScrollController _scrollController;
  void Function()? _removeWebClipboardListeners;

  FocusNode get _effectiveFocusNode => widget.focusNode ?? _ownFocusNode;

  @override
  void initState() {
    super.initState();
    _ownFocusNode = FocusNode();
    _scrollController = ScrollController();
    _removeWebClipboardListeners = registerQuillClipboardListeners(
      isEditorFocused: () => _effectiveFocusNode.hasFocus,
      onCopy: ({required cut}) =>
          QuillClipboard.capture(widget.controller, cut: cut),
      onPaste: _handleWebPaste,
    );
  }

  @override
  void dispose() {
    _removeWebClipboardListeners?.call();
    _ownFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _handleWebPaste(String? html, String? plainText) {
    if (widget.controller.readOnly) return;
    final sel = widget.controller.selection;

    // The document listener fires whenever the editor has focus, which can precede the controller
    // having a selection. An empty document leaves only one place to put the text; anywhere else
    // would be a guess at where the caret belongs.
    if (!sel.isValid && !widget.controller.document.isEmpty()) return;

    final start = sel.isValid ? sel.start : 0;
    final len = sel.isValid ? sel.end - sel.start : 0;
    final end = start + len;

    if (QuillClipboard.pasteCopied(
      widget.controller,
      plainText,
      start: start,
      length: len,
    )) {
      return;
    }

    // Cross-tab or external HTML paste. Skip the result if it contains only
    // whitespace/newlines (e.g., complex layout HTML with no text content)
    // and fall through to plain text.
    if (html != null) {
      try {
        final raw = HtmlToDelta().convert(sanitizeClipboardHtml(html));
        // Strip non-text embed ops — Quill has no renderer for embed types from
        // external sources (e.g. Google Docs checkboxes), which causes a fatal
        // render assertion. Text ops and their inline/block attributes are kept.
        final safeOps =
            raw.toList().where((op) => op.isInsert && op.data is String).toList();
        final delta = safeOps.fold(Delta(), (d, op) => d..push(op));
        final hasText = delta.toList().any((op) =>
            op.isInsert &&
            op.data is String &&
            (op.data as String).trim().isNotEmpty);
        if (hasText) {
          widget.controller.replaceText(
            start,
            len,
            delta,
            TextSelection.collapsed(offset: end),
          );
          return;
        }
      } catch (_) {
        // Conversion or insertion failed; fall through to plain text.
      }
    }

    // Plain text fallback.
    if (plainText != null) {
      widget.controller.replaceText(
        start,
        len,
        plainText,
        TextSelection.collapsed(offset: start + plainText.length),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Actions(
      actions: {
        if (!kIsWeb)
          CopySelectionTextIntent: CallbackAction<CopySelectionTextIntent>(
            onInvoke: (intent) => QuillClipboard.copy(
              widget.controller,
              cut: intent.collapseSelection,
            ),
          ),
      },
      child: Semantics(
        label: widget.semanticsLabel,
        textField: !widget.controller.readOnly,
        multiline: true,
        onTap: _effectiveFocusNode.requestFocus,
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: _dismissKeyboardOnDrag,
          child: QuillEditor.basic(
            controller: widget.controller,
            focusNode: _effectiveFocusNode,
            scrollController: _scrollController,
            config: _effectiveConfig,
          ),
        ),
      ),
    );
  }

  QuillEditorConfig get _effectiveConfig {
    var config = widget.config;
    if (PlatformBehavior.usesCommandForNoteShortcuts) {
      config = config.copyWith(
        customShortcuts: {
          ...heliumCommandNoteShortcuts,
          ...?config.customShortcuts,
        },
      );
    }
    if (!PlatformBehavior.unfocusesOnBackgroundTap) {
      config = config.copyWith(onTapOutside: (_, _) {});
    }
    if (PlatformBehavior.opensNoteLinksOnClick) {
      config = config.copyWith(customRecognizerBuilder: clickToOpenNoteLink);
    }
    if (!kIsWeb) {
      config = config.copyWith(contextMenuBuilder: _buildContextMenu);
    }
    return config;
  }

  /// Quill's own selection menu, with Copy and Cut keeping the formatting.
  Widget _buildContextMenu(BuildContext context, QuillRawEditorState state) {
    final buttonItems = [
      for (final item in state.contextMenuButtonItems)
        switch (item.type) {
          ContextMenuButtonType.copy => item.copyWith(
            onPressed: () => _copyFromMenu(state, cut: false),
          ),
          ContextMenuButtonType.cut => item.copyWith(
            onPressed: () => _copyFromMenu(state, cut: true),
          ),
          _ => item,
        },
    ];
    return TextFieldTapRegion(
      child: AdaptiveTextSelectionToolbar.buttonItems(
        buttonItems: buttonItems,
        anchors: state.contextMenuAnchors,
      ),
    );
  }

  void _copyFromMenu(QuillRawEditorState state, {required bool cut}) {
    final selectionEnd = widget.controller.selection.end;
    QuillClipboard.copy(widget.controller, cut: cut);
    state.bringIntoView(state.textEditingValue.selection.extent);
    state.hideToolbar();
    if (!cut) {
      widget.controller.updateSelection(
        TextSelection.collapsed(offset: selectionEnd),
        ChangeSource.local,
      );
    }
  }

  /// Hides the keyboard when the user drags the note's content, as
  /// [ScrollViewKeyboardDismissBehavior.onDrag] does on the app's scrolling
  /// forms; the editor scrolls itself, so no scroll view around it can.
  bool _dismissKeyboardOnDrag(ScrollUpdateNotification notification) {
    if (notification.dragDetails == null ||
        PlatformBehavior.keyboardDismissBehavior !=
            ScrollViewKeyboardDismissBehavior.onDrag) {
      return false;
    }
    final scope = FocusScope.of(context);
    if (!scope.hasPrimaryFocus && scope.hasFocus) {
      FocusManager.instance.primaryFocus?.unfocus();
    }
    return false;
  }
}
