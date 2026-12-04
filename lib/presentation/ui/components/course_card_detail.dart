import 'package:flutter/material.dart';
import 'package:heliumapp/config/app_theme.dart';
import 'package:heliumapp/l10n/app_localizations.dart';
import 'package:heliumapp/utils/app_style.dart';
import 'package:heliumapp/utils/format_helpers.dart';
import 'package:heliumapp/utils/responsive_helpers.dart';

class CourseCardDetail extends StatelessWidget {
  final IconData icon;
  final String text;
  final String? tooltip;

  const CourseCardDetail({super.key, required this.icon, required this.text, this.tooltip});

  static String formatCredits(BuildContext context, double credits) {
    final formatted = HeliumNumber.format(credits, fractionDigits: 1, trimZeros: true);
    return AppLocalizations.of(context).coursesCreditCount(credits, formatted);
  }

  @override
  Widget build(BuildContext context) {
    final detail = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: Responsive.getIconSize(
            context,
            mobile: 14,
            tablet: 16,
            desktop: 16,
          ),
          color: context.colorScheme.onSurface.withValues(alpha: AppStyles.mutedIconAlpha),
        ),
        const SizedBox(width: 4),
        Text(
          text,
          style: AppStyles.smallSecondaryText(context).copyWith(
            color: context.colorScheme.onSurface.withValues(alpha: AppStyles.mutedTextAlpha),
          ),
        ),
      ],
    );
    return tooltip == null ? detail : Tooltip(message: tooltip, child: detail);
  }
}
