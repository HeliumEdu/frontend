import 'package:flutter/material.dart';
import 'package:heliumapp/utils/platform_behavior.dart';

class HeliumSelectableText extends StatelessWidget {
  final String data;
  final TextStyle? style;
  final int? maxLines;

  const HeliumSelectableText(
    this.data, {
    super.key,
    this.style,
    this.maxLines,
  });

  @override
  Widget build(BuildContext context) {
    if (!PlatformBehavior.usesTouchInteractions) {
      return SelectableText(
        data,
        style: style,
        maxLines: maxLines,
      );
    }

    return Text(
      data,
      style: style,
      maxLines: maxLines,
    );
  }
}
