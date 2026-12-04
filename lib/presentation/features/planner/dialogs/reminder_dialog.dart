import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:heliumapp/data/models/auth/user_settings_model.dart';
import 'package:heliumapp/data/models/base_model.dart';
import 'package:heliumapp/data/models/planner/reminder_model.dart';
import 'package:heliumapp/l10n/app_localizations.dart';
import 'package:heliumapp/presentation/features/shared/bloc/core/base_event.dart';
import 'package:heliumapp/presentation/features/planner/bloc/reminder_bloc.dart';
import 'package:heliumapp/presentation/features/planner/bloc/reminder_event.dart';
import 'package:heliumapp/presentation/features/planner/bloc/reminder_state.dart';
import 'package:heliumapp/presentation/features/shared/bloc/info/info_bloc.dart';
import 'package:heliumapp/presentation/features/shared/bloc/info/info_state.dart';
import 'package:heliumapp/presentation/ui/dialogs/base_dialog_state.dart';
import 'package:heliumapp/presentation/features/shared/controllers/basic_form_controller.dart';
import 'package:heliumapp/presentation/features/shared/controllers/reminder_form_controller.dart';
import 'package:heliumapp/presentation/features/planner/constants/reminder_constants.dart';
import 'package:heliumapp/presentation/ui/components/helium_dropdown.dart';
import 'package:heliumapp/presentation/ui/components/helium_text_form_field.dart';
import 'package:heliumapp/presentation/ui/components/spinner_field.dart';
import 'package:heliumapp/utils/conversion_helpers.dart';
import 'package:heliumapp/utils/platform_behavior.dart';
import 'package:heliumapp/utils/responsive_helpers.dart';

class _ReminderProvidedWidget extends StatefulWidget {
  final bool isEdit;
  final UserSettingsModel userSettings;
  final Function createReminderRequest;
  final ReminderModel? reminder;

  const _ReminderProvidedWidget({
    required this.isEdit,
    required this.userSettings,
    required this.createReminderRequest,
    this.reminder,
  });

  @override
  State<_ReminderProvidedWidget> createState() => _ReminderWidgetState();
}

class _ReminderWidgetState extends BaseDialogState<_ReminderProvidedWidget> {
  final ReminderFormController _formController = ReminderFormController();

  @override
  String get dialogTitle => AppLocalizations.of(context).reminderDialogTitle;

  @override
  BasicFormController get formController => _formController;

  @override
  void initState() {
    super.initState();

    if (widget.isEdit) {
      _formController.messageController.text = widget.reminder!.message;
      _formController.offsetController.text = widget.reminder!.offset
          .toString();
      _formController.reminderType = widget.reminder!.type;
      _formController.reminderOffsetType = widget.reminder!.offsetType;
    } else {
      _formController.markChanged(userInitiated: false);
      _formController.messageController.clear();
      _formController.offsetController.text = widget
          .userSettings
          .defaultReminderOffset
          .toString();
      _formController.reminderType = widget.userSettings.defaultReminderType;
      _formController.reminderOffsetType =
          widget.userSettings.defaultReminderOffsetType;
    }
  }

  @override
  void dispose() {
    _formController.dispose();

    super.dispose();
  }

  @override
  List<BlocListener<dynamic, dynamic>> buildListeners(BuildContext context) {
    return [
      BlocListener<ReminderBloc, ReminderState>(
        listener: (context, state) {
          if (state is RemindersError) {
            setState(() {
              errorMessage = state.message;
            });
          } else if (state is ReminderCreated || state is ReminderUpdated) {
            Navigator.pop(context);
          }

          if (state is! RemindersLoading) {
            setState(() {
              isSubmitting = false;
            });
          }
        },
      ),
    ];
  }

  @override
  Widget buildMainArea(BuildContext context) {
    // Rendered only once InfoLoaded, so this read is safe.
    final typeItems = ReminderConstants.typeItemsFor(
      (context.read<InfoBloc>().state as InfoLoaded).info.reminderTypes,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HeliumTextFormField(
          label: AppLocalizations.of(context).reminderMessageLabel,
          autofocus: PlatformBehavior.autofocusesOnOpen || !widget.isEdit,
          maxLines: Responsive.isCompactDialogHeight(context) ? 1 : 3,
          spellCheck: true,
          controller: _formController.messageController,
          validator: BasicFormController.validateRequiredField,
          onChanged: (_) => _formController.markChanged(),
          onFieldSubmitted: (value) => handleSubmit(),
        ),
        const SizedBox(height: 14),
        HeliumDropdown(
          initialValue: typeItems.firstWhere(
            (rt) => rt.id == _formController.reminderType,
            orElse: () => typeItems.first,
          ),
          items: typeItems,
          onChanged: (value) {
            _formController.markChanged();
            setState(() {
              _formController.reminderType = value!.id;
            });
          },
        ),
        const SizedBox(height: 12),
        SpinnerField(
          label: AppLocalizations.of(context).reminderRemindBeforeLabel,
          controller: _formController.offsetController,
          maxValue: 100,
          maxSpinnerWidth: 120,
          onChanged: (_) => _formController.markChanged(),
          trailing: HeliumDropdown(
            initialValue: ReminderConstants.offsetTypeItems.firstWhere(
              (ot) => ot.id == _formController.reminderOffsetType,
            ),
            items: ReminderConstants.offsetTypeItems,
            onChanged: (value) {
              _formController.markChanged();
              setState(() {
                _formController.reminderOffsetType = value!.id;
              });
            },
          ),
        ),
      ],
    );
  }

  @override
  void handleSubmit() {
    if (!_formController.isChanged) {
      cancelAction();
      return;
    }
    super.handleSubmit();

    if (_formController.formKey.currentState!.validate()) {
      final request = widget.createReminderRequest(
        _formController.messageController.text.trim(),
        toInt(_formController.offsetController.text.trim())!,
        _formController.reminderOffsetType,
        _formController.reminderType,
      );

      if (widget.isEdit) {
        context.read<ReminderBloc>().add(
          UpdateReminderEvent(
            origin: EventOrigin.dialog,
            id: widget.reminder!.id,
            request: request,
          ),
        );
      } else {
        context.read<ReminderBloc>().add(
          CreateReminderEvent(origin: EventOrigin.dialog, request: request),
        );
      }
    }
  }
}

Future<void> showReminderDialog<T extends BaseModel>({
  required BuildContext parentContext,
  required bool isEdit,
  required UserSettingsModel userSettings,
  required Function createReminderRequest,
  ReminderModel? reminder,
}) {
  return showDialog(
    context: parentContext,
    barrierDismissible: false,
    builder: (BuildContext dialogContext) => _ReminderProvidedWidget(
      isEdit: isEdit,
      userSettings: userSettings,
      createReminderRequest: createReminderRequest,
      reminder: reminder,
    ),
  );
}
