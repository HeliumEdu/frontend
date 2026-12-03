import 'package:flutter/material.dart';
import 'package:heliumapp/config/app_theme.dart';
import 'package:heliumapp/l10n/app_localizations.dart';
import 'package:heliumapp/utils/app_globals.dart';
import 'package:heliumapp/utils/app_style.dart';
import 'package:heliumapp/utils/responsive_helpers.dart';

class ShareCounts extends StatelessWidget {
  final int? classCount;
  final int assignmentCount;
  final WrapAlignment alignment;

  const ShareCounts({
    super.key,
    this.classCount,
    required this.assignmentCount,
    this.alignment = WrapAlignment.start,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Wrap(
      alignment: alignment,
      spacing: 16,
      runSpacing: 8,
      children: [
        if (classCount case final classCount?)
          _buildCount(context, AppConstants.courseScheduleIcon, l10n.navClassesLabel, classCount),
        _buildCount(context, AppConstants.assignmentIcon, l10n.categoryAssignmentsTooltip, assignmentCount),
      ],
    );
  }

  Widget _buildCount(BuildContext context, IconData icon, String label, int count) {
    final iconColor = context.colorScheme.onSurface.withValues(alpha: AppStyles.mutedIconAlpha);
    final textColor = context.colorScheme.onSurface.withValues(alpha: AppStyles.mutedTextAlpha);

    return Tooltip(
      message: label,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: Responsive.getIconSize(context, mobile: 16, tablet: 18, desktop: 20), color: iconColor),
          const SizedBox(width: 4),
          Text('$count', style: AppStyles.standardBodyTextLight(context).copyWith(color: textColor)),
        ],
      ),
    );
  }
}
