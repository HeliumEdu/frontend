import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:heliumapp/core/helium_exception.dart';
import 'package:heliumapp/config/app_theme.dart';
import 'package:heliumapp/data/models/drop_down_item.dart';
import 'package:heliumapp/data/models/planner/course_model.dart';
import 'package:heliumapp/data/models/planner/resource_group_model.dart';
import 'package:heliumapp/data/models/planner/resource_model.dart';
import 'package:heliumapp/data/models/planner/request/resource_request_model.dart';
import 'package:heliumapp/l10n/app_localizations.dart';
import 'package:heliumapp/presentation/features/shared/bloc/core/base_event.dart';
import 'package:heliumapp/presentation/features/shared/controllers/linked_note_form_fields.dart';
import 'package:heliumapp/presentation/features/shared/widgets/core/linked_note_form.dart';
import 'package:heliumapp/presentation/ui/components/label_delete_action.dart';
import 'package:heliumapp/presentation/ui/feedback/conflict_dialog.dart';
import 'package:heliumapp/presentation/features/planner/dialogs/confirm_delete_dialog.dart';
import 'package:heliumapp/presentation/features/resources/bloc/resource_bloc.dart';
import 'package:heliumapp/presentation/features/resources/bloc/resource_event.dart';
import 'package:heliumapp/presentation/features/resources/bloc/resource_state.dart';
import 'package:heliumapp/presentation/features/shared/controllers/basic_form_controller.dart';
import 'package:heliumapp/presentation/features/resources/controllers/resource_form_controller.dart';
import 'package:heliumapp/presentation/ui/components/select_field.dart';
import 'package:heliumapp/presentation/ui/layout/helium_full_screen_scroll_view.dart';
import 'package:heliumapp/utils/platform_behavior.dart';
import 'package:heliumapp/utils/resource_constants.dart';
import 'package:heliumapp/utils/snack_bar_helpers.dart';
import 'package:heliumapp/presentation/ui/components/course_title_label.dart';
import 'package:heliumapp/presentation/ui/components/helium_dropdown.dart';
import 'package:heliumapp/presentation/ui/components/helium_icon_button.dart';
import 'package:heliumapp/presentation/ui/components/helium_text_form_field.dart';
import 'package:heliumapp/presentation/ui/components/notes_editor.dart';
import 'package:heliumapp/presentation/ui/feedback/loading_indicator.dart';
import 'package:heliumapp/presentation/ui/feedback/error_card.dart';
import 'package:heliumapp/utils/app_style.dart';
import 'package:heliumapp/utils/quill_helpers.dart';
import 'package:heliumapp/utils/sort_helpers.dart';
import 'package:heliumapp/utils/url_helpers.dart';

class ResourceDetails extends StatefulWidget {
  final int? resourceGroupId;
  final int? resourceId;
  final bool isEdit;
  final VoidCallback? onSubmitRequested;
  final VoidCallback? onActionStarted;

  const ResourceDetails({
    super.key,
    this.resourceGroupId,
    this.resourceId,
    required this.isEdit,
    this.onSubmitRequested,
    this.onActionStarted,
  });

  @override
  State<ResourceDetails> createState() => ResourceDetailsState();
}

class ResourceDetailsState extends State<ResourceDetails>
    with
        ConflictResolvableForm<ResourceDetails>,
        LinkedNoteForm<ResourceDetails, ResourceModel> {
  final ResourceFormController formController = ResourceFormController();
  final FocusNode _titleFocusNode = FocusNode();
  final FocusNode _notesFocusNode = FocusNode();

  List<CourseModel> _courses = [];
  List<DropDownItem<ResourceGroupModel>> _groupItems = [];
  ResourceModel? _resource;
  bool isLoading = true;
  String? _error;
  bool _isSubmitting = false;
  bool _hasRequestedInitialFocus = false;

  @override
  void initState() {
    super.initState();

    if (!widget.isEdit) formController.markChanged(userInitiated: false);

    formController.urlFocusNode.addListener(_onUrlFocusChange);

    _fetchScreenData();
  }

  void _fetchScreenData() {
    setState(() {
      isLoading = true;
      _error = null;
    });

    context.read<ResourceBloc>().add(
      FetchResourceScreenDataEvent(
        origin: EventOrigin.subScreen,
        resourceGroupId: widget.resourceGroupId,
        resourceId: widget.resourceId,
        forceRefresh: true,
      ),
    );
  }

  @override
  void loadLatest() {
    formController.isChanged = false;
    formController.isUserDirty = false;
    _fetchScreenData();
  }

  @override
  LinkedNoteFormFields get linkedNoteFields => formController;

  @override
  void showSavedEntity(ResourceModel entity) =>
      setState(() => _resource = entity);

  @override
  String get conflictItem => 'resource';

  @override
  ({int? homeworkId, int? eventId, int? resourceId, int? courseId}) get linkedItem => (
    homeworkId: null,
    eventId: null,
    resourceId: widget.resourceId,
    courseId: null,
  );

  @override
  void dispose() {
    _titleFocusNode.dispose();
    _notesFocusNode.dispose();
    formController.urlFocusNode.removeListener(_onUrlFocusChange);
    formController.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<ResourceBloc, ResourceState>(
      listener: (context, state) {
        if (state is ResourceScreenDataFetched &&
            state.matches(
              resourceGroupId: widget.resourceGroupId,
              resourceId: widget.resourceId,
            )) {
          _populateScreenData(state);
        } else if (state is ResourceScreenDataFailed &&
            isLoading &&
            state.matches(
              resourceGroupId: widget.resourceGroupId,
              resourceId: widget.resourceId,
            )) {
          setState(() {
            _error = state.message ?? HeliumException.unexpectedErrorMessage;
            isLoading = false;
          });
        }
      },
      child: _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    if (isLoading) {
      return const Center(child: LoadingIndicator(expanded: false));
    }

    if (_error != null) {
      return ErrorCard(
        message: _error!,
        source: 'resource_details',
        expanded: false,
        onReload: _fetchScreenData,
      );
    }

    return Column(
      children: [
        Expanded(
          child: HeliumFullScreenScrollView(
            keyboardDismissBehavior: PlatformBehavior.keyboardDismissBehavior,
            child: Form(
              key: formController.formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HeliumTextFormField(
                    label: AppLocalizations.of(context).resourceTitleLabel,
                    autofocus: PlatformBehavior.autofocusesOnOpen,
                    focusNode: _titleFocusNode,
                    controller: formController.titleController,
                    validator: BasicFormController.validateRequiredField,
                    fieldKey: formController.getFieldKey('title'),
                    onChanged: (_) => formController.markChanged(),
                    onFieldSubmitted: (value) => (widget.onSubmitRequested ?? onSubmit).call(),
                  ),
                  const SizedBox(height: 14),
                  HeliumDropdown<ResourceGroupModel>(
                    label: AppLocalizations.of(context).resourceGroupLabel,
                    initialValue: _groupItems.firstWhereOrNull(
                      (item) => item.id == formController.selectedResourceGroupId,
                    ),
                    items: _groupItems,
                    onChanged: _groupItems.isEmpty
                        ? null
                        : (value) {
                            formController.markChanged();
                            setState(() {
                              formController.selectedResourceGroupId = value?.id;
                            });
                          },
                    validator: (value) =>
                        value == null ? AppLocalizations.of(context).formRequiredFieldError : null,
                  ),
                  const SizedBox(height: 14),
                  Text(AppLocalizations.of(context).resourceClassesLabel, style: AppStyles.formLabel(context)),
                  const SizedBox(height: 9),
                  SelectField<CourseModel>(
                    items: _courses,
                    selectedIds: formController.selectedCourses,
                    onChanged: (selected) {
                      formController.markChanged();
                      setState(() {
                        formController.selectedCourses = selected;
                      });
                    },
                    enabled: _courses.isNotEmpty,
                    buttonLabel: AppLocalizations.of(context).resourceSelectClassesButton,
                    labelBuilder: (course, onDelete) => CourseTitleLabel(
                      title: course.title,
                      color: course.color,
                      deleteAction: LabelDeleteAction(
                        onPressed: onDelete,
                        label: AppLocalizations.of(context).commonRemoveLabel,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  HeliumDropdown(
                    label: AppLocalizations.of(context).resourceStatusLabel,
                    initialValue: ResourceConstants.statusItems.firstWhere(
                      (mc) => mc.id == formController.selectedStatus,
                    ),
                    items: ResourceConstants.statusItems,
                    onChanged: (value) {
                      formController.markChanged();
                      setState(() {
                        formController.selectedStatus = value!.id;
                      });
                    },
                  ),
                  const SizedBox(height: 14),
                  HeliumDropdown(
                    label: AppLocalizations.of(context).resourceConditionLabel,
                    initialValue: ResourceConstants.conditionItems.firstWhere(
                      (mc) => mc.id == formController.selectedCondition,
                    ),
                    items: ResourceConstants.conditionItems,
                    onChanged: (value) {
                      formController.markChanged();
                      setState(() {
                        formController.selectedCondition = value!.id;
                      });
                    },
                  ),
                  const SizedBox(height: 14),
                  HeliumTextFormField(
                    label: AppLocalizations.of(context).resourceWebsiteLabel,
                    controller: formController.urlController,
                    validator: BasicFormController.validateUrl,
                    fieldKey: formController.getFieldKey('url'),
                    focusNode: formController.urlFocusNode,
                    onChanged: (_) => formController.markChanged(),
                    trailingIconButton: HeliumIconButton(
                      onPressed: () {
                        UrlHelpers.launchWebUrl(
                          formController.urlController.text,
                        );
                      },
                      icon: Icons.launch_outlined,
                      label: AppLocalizations.of(context).resourcesMenuLaunchWebsiteLabel,
                      color: context.semanticColors.success,
                    ),
                  ),
                  const SizedBox(height: 14),
                  HeliumTextFormField(
                    label: AppLocalizations.of(context).resourcePriceLabel,
                    controller: formController.priceController,
                    onChanged: (_) => formController.markChanged(),
                  ),
                  const SizedBox(height: 14),
                  NotesEditor(
                    key: ObjectKey(formController.notesController),
                    controller: formController.notesController,
                    focusNode: _notesFocusNode,
                    onOpenInNotebook: widget.isEdit ? () => onSubmit(redirectToNotebook: true) : null,
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  void resetSubmitting() {
    setState(() => _isSubmitting = false);
  }

  void onDelete() {
    if (_resource == null) return;

    showConfirmDeleteDialog(
      parentContext: context,
      item: _resource!,
      label: _resource!.title,
      additionalWarning: AppLocalizations.of(context).resourceDeleteWarning,
      onDelete: (resource) {
        widget.onActionStarted?.call();
        context.read<ResourceBloc>().add(
          DeleteResourceEvent(
            origin: EventOrigin.subScreen,
            resourceGroupId: resource.resourceGroup,
            resourceId: resource.id,
          ),
        );
      },
    );
  }

  @override
  Future<void> onSubmit({bool redirectToNotebook = false}) async {
    if (isLoading || _error != null || _isSubmitting) return;
    final redirect = rememberRedirectToNotebook(redirectToNotebook);
    if (formController.validateAndScrollToError()) {
      // Notify parent that action is starting (validation passed)
      setState(() => _isSubmitting = true);
      widget.onActionStarted?.call();

      final selectedGroupId = formController.selectedResourceGroupId!;

      final request = ResourceRequestModel(
        title: formController.titleController.text.trim(),
        status: formController.selectedStatus,
        condition: formController.selectedCondition,
        website: formController.urlController.text.trim().isEmpty
            ? ''
            : formController.urlController.text.trim(),
        price: formController.priceController.text.trim().isEmpty
            ? ''
            : formController.priceController.text.trim(),
        courses: formController.selectedCourses,
        resourceGroup: selectedGroupId,
      );

      if (!mounted) return;
      if (widget.isEdit && widget.resourceId != null) {
        context.read<ResourceBloc>().add(
          UpdateResourceEvent(
            origin: EventOrigin.subScreen,
            // URL stays the current group; resourceGroup in the body reassigns it.
            resourceGroupId: widget.resourceGroupId!,
            resourceId: widget.resourceId!,
            request: request,
            linkedNote: formController.linkedNoteEdit(overwrite: isOverwriting),
            redirectToNotebook: redirect,
            version: entityVersionToSend(_resource?.version),
          ),
        );
      } else {
        context.read<ResourceBloc>().add(
          CreateResourceEvent(
            origin: EventOrigin.subScreen,
            resourceGroupId: selectedGroupId,
            request: request,
            noteContent: buildNotesDelta(formController.notesController),
            redirectToNotebook: redirect,
          ),
        );
      }
    } else {
      SnackBarHelper.show(
        context,
        AppLocalizations.of(context).plannerItemFixFieldsMessage,
        type: SnackType.error,
      );
    }
  }

  void _populateScreenData(ResourceScreenDataFetched state) {
    _courses = state.courses;
    Sort.byTitle(_courses);

    final List<ResourceGroupModel> resourceGroups = state.resourceGroups;
    Sort.byTitle(resourceGroups);
    _groupItems = resourceGroups
        .map((g) => DropDownItem<ResourceGroupModel>(id: g.id, value: g, label: g.title))
        .toList();

    if (widget.isEdit) {
      _resource = state.resource;
      formController.titleController.text = state.resource!.title;
      formController.urlController.text = state.resource!.website?.toString() ?? '';
      formController.priceController.text = state.resource!.price ?? '';
      formController.selectedStatus = state.resource!.status;
      formController.selectedCondition = state.resource!.condition;
      formController.selectedCourses = List<int>.from(
        state.resource!.courses,
      );
      formController.selectedResourceGroupId = state.resource!.resourceGroup;

      loadLinkedNote(state.linkedNote);
    } else {
      // Default to the launching context's group (a specific group's view);
      // stays unset when opened without one (e.g. from "Show All"), forcing
      // an explicit choice.
      formController.selectedResourceGroupId ??= widget.resourceGroupId;
    }

    setState(() {
      _error = null;
      isLoading = false;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      formController.listenForNoteEdits();
    });

    // Request focus once on touch devices for create mode
    if (!_hasRequestedInitialFocus && !PlatformBehavior.autofocusesOnOpen && !widget.isEdit) {
      _hasRequestedInitialFocus = true;
      // Defer focus request so the text field is attached to the tree before
      // requestFocus is called; BLoC listeners fire during the build pipeline
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _titleFocusNode.requestFocus();
      });
    }
  }

  void _onUrlFocusChange() {
    if (!formController.urlFocusNode.hasFocus) {
      formController.urlController.text = BasicFormController.cleanUrl(
        formController.urlController.text.trim(),
      );
    }
  }

}
