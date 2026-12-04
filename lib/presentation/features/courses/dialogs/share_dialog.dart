import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:heliumapp/core/helium_exception.dart';
import 'package:heliumapp/l10n/app_localizations.dart';
import 'package:heliumapp/presentation/core/views/base_page_screen_state.dart';
import 'package:heliumapp/presentation/features/courses/bloc/course_bloc.dart';
import 'package:heliumapp/presentation/features/settings/share_scope.dart';
import 'package:heliumapp/presentation/features/courses/widgets/share_links_section.dart';
import 'package:heliumapp/presentation/features/shared/controllers/basic_form_controller.dart';
import 'package:heliumapp/presentation/ui/dialogs/base_dialog_state.dart';
import 'package:heliumapp/presentation/ui/layout/page_header.dart';
import 'package:heliumapp/utils/platform_behavior.dart';

class _ShareDialog extends StatefulWidget {
  final int courseGroupId;
  final VoidCallback? onSharingChanged;

  const _ShareDialog({required this.courseGroupId, this.onSharingChanged});

  @override
  State<_ShareDialog> createState() => _ShareDialogState();
}

class _ShareDialogState extends BaseDialogState<_ShareDialog> {
  final BasicFormController _formController = BasicFormController();

  ShareableSchedule? _schedule;

  @override
  String get dialogTitle => MaterialLocalizations.of(context).shareButtonLabel;

  @override
  double get desktopWidth => 400;

  @override
  BasicFormController get formController => _formController;

  @override
  void initState() {
    super.initState();
    isLoading = true;
    unawaited(_loadShareData());
  }

  @override
  Widget buildDialogHeader() {
    return PageHeader(
      title: dialogTitle,
      screenType: ScreenType.subPage,
      isDialog: true,
      cancelAction: handleClose,
    );
  }

  @override
  Widget buildMainArea(BuildContext context) {
    return ShareLinksSection(
      schedule: _schedule,
      initialScope: ShareScope.courseGroup(widget.courseGroupId),
      onSharingChanged: widget.onSharingChanged,
    );
  }

  @override
  // ignore: unnecessary_overrides
  void handleSubmit() => super.handleSubmit();

  Future<void> _loadShareData() async {
    try {
      final schedule = await ShareableSchedule.load(context, courseGroupId: widget.courseGroupId);
      if (!mounted) return;
      setState(() {
        _schedule = schedule;
        isLoading = false;
      });
    } on HeliumException {
      _showLoadFailed();
    }
  }

  void _showLoadFailed() {
    if (!mounted) return;
    setState(() {
      errorMessage = AppLocalizations.of(context).importExportLoadClassesFailedMessage;
      isLoading = false;
    });
  }
}

Future<void> showShareDialog({
  required BuildContext parentContext,
  required int courseGroupId,
  VoidCallback? onSharingChanged,
}) {
  final dialog = BlocProvider<CourseBloc>.value(
    value: parentContext.read<CourseBloc>(),
    child: _ShareDialog(courseGroupId: courseGroupId, onSharingChanged: onSharingChanged),
  );

  if (PlatformBehavior.showsDialogsFullScreen(parentContext)) {
    return showScreenAsDialog(parentContext, width: double.infinity, insetPadding: EdgeInsets.zero, child: dialog);
  }

  return showDialog(context: parentContext, builder: (BuildContext dialogContext) => dialog);
}
