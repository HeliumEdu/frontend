import 'package:flutter/material.dart';
import 'package:heliumapp/l10n/app_localizations.dart';
import 'package:heliumapp/presentation/ui/components/course_card_detail.dart';

class ShareDetails extends StatelessWidget {
  final bool isOnline;
  final String room;
  final double credits;
  final String? gradeScaleLabel;
  final WrapAlignment alignment;
  final bool reservesLine;

  const ShareDetails({
    super.key,
    this.isOnline = false,
    this.room = '',
    this.credits = 0,
    this.gradeScaleLabel,
    this.alignment = WrapAlignment.start,
    this.reservesLine = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final details = [
      if (isOnline)
        CourseCardDetail(icon: Icons.language, text: l10n.plannerOnlineLabel)
      else if (room.isNotEmpty)
        CourseCardDetail(icon: Icons.pin_drop_outlined, text: room),
      if (credits > 0)
        CourseCardDetail(icon: Icons.school_outlined, text: CourseCardDetail.formatCredits(context, credits)),
      if (gradeScaleLabel case final label?)
        CourseCardDetail(icon: Icons.table_rows_outlined, text: label, tooltip: l10n.coursesGradeScaleTooltip),
    ];

    if (details.isEmpty) {
      if (!reservesLine) return const SizedBox.shrink();
      return const Visibility.maintain(
        visible: false,
        child: Padding(
          padding: EdgeInsets.only(top: 6),
          child: CourseCardDetail(icon: Icons.table_rows_outlined, text: ''),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(alignment: alignment, spacing: 16, runSpacing: 6, children: details),
    );
  }
}
