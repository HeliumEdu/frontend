import 'package:flutter/material.dart';
import 'package:heliumapp/config/app_theme.dart';
import 'package:heliumapp/utils/app_style.dart';
import 'package:heliumapp/utils/color_helpers.dart';

/// A rounded bar filled to [fraction] with [label] centered over it. The label
/// is drawn in the contrasting color where it overlaps the fill and in the
/// surface text color over the track, so it reads at any fill level.
class PercentBar extends StatelessWidget {
  final double fraction;
  final Color fillColor;
  final String label;

  const PercentBar({
    super.key,
    required this.fraction,
    required this.fillColor,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 24,
      child: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              color: context.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12.0),
            ),
          ),
          FractionallySizedBox(
            widthFactor: fraction,
            child: Container(
              decoration: BoxDecoration(
                color: fillColor,
                borderRadius: BorderRadius.circular(12.0),
              ),
            ),
          ),
          _buildClippedLabel(
            context,
            AlignmentDirectional.centerEnd,
            1 - fraction,
            context.colorScheme.onSurface,
          ),
          ExcludeSemantics(
            child: _buildClippedLabel(
              context,
              AlignmentDirectional.centerStart,
              fraction,
              HeliumColors.contrastingTextColor(fillColor),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildClippedLabel(BuildContext context, AlignmentDirectional side, double widthFactor, Color color) {
    return Align(
      alignment: side,
      child: ClipRect(
        child: Align(
          alignment: side,
          widthFactor: widthFactor,
          child: Center(
            child: Text(label, style: AppStyles.smallSecondaryTextEmphasis(context).copyWith(color: color)),
          ),
        ),
      ),
    );
  }
}
