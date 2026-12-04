import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:heliumapp/config/analytics_event.dart';
import 'package:heliumapp/config/app_route.dart';
import 'package:heliumapp/config/app_theme.dart';
import 'package:heliumapp/core/analytics_service.dart';
import 'package:heliumapp/core/api_url.dart';
import 'package:heliumapp/core/dio_error_mapper.dart';
import 'package:heliumapp/core/helium_exception.dart';
import 'package:heliumapp/data/models/auth/user_model.dart';
import 'package:heliumapp/data/models/base_model.dart';
import 'package:heliumapp/data/models/drop_down_item.dart';
import 'package:heliumapp/data/models/importexport/shared_schedule_model.dart';
import 'package:heliumapp/data/models/planner/course_group_model.dart';
import 'package:heliumapp/data/models/planner/request/course_group_request_model.dart';
import 'package:heliumapp/data/models/planner/resource_group_model.dart';
import 'package:heliumapp/l10n/app_localizations.dart';
import 'package:heliumapp/presentation/core/views/base_page_screen_state.dart';
import 'package:heliumapp/presentation/features/auth/bloc/auth_bloc.dart';
import 'package:heliumapp/presentation/features/auth/bloc/auth_event.dart';
import 'package:heliumapp/presentation/features/auth/bloc/auth_state.dart';
import 'package:heliumapp/presentation/features/courses/bloc/course_bloc.dart';
import 'package:heliumapp/presentation/features/resources/bloc/resource_bloc.dart';
import 'package:heliumapp/presentation/features/settings/import_summary.dart';
import 'package:heliumapp/presentation/features/settings/widgets/share_counts.dart';
import 'package:heliumapp/presentation/features/settings/widgets/share_details.dart';
import 'package:heliumapp/presentation/ui/components/account_email_field.dart';
import 'package:heliumapp/presentation/ui/components/course_title_label.dart';
import 'package:heliumapp/presentation/ui/components/helium_dropdown.dart';
import 'package:heliumapp/presentation/ui/components/helium_elevated_button.dart';
import 'package:heliumapp/presentation/ui/feedback/error_card.dart';
import 'package:heliumapp/presentation/ui/feedback/loading_indicator.dart';
import 'package:heliumapp/presentation/ui/layout/unauthenticated_scaffold.dart';
import 'package:heliumapp/utils/app_assets.dart';
import 'package:heliumapp/utils/app_globals.dart';
import 'package:heliumapp/utils/app_style.dart';
import 'package:heliumapp/utils/grade_scale_constants.dart';
import 'package:heliumapp/utils/grade_helpers.dart';
import 'package:heliumapp/utils/snack_bar_helpers.dart';
import 'package:logging/logging.dart';

final _log = Logger('presentation.settings');

/// Where a signed-in user previews a share link and copies what it shares into
/// their account.
class ShareScreen extends StatefulWidget {
  static const double stateAreaMinHeight = 430;

  final String shareToken;

  const ShareScreen({super.key, required this.shareToken});

  @override
  State<ShareScreen> createState() => _ShareScreenState();
}

class _ShareScreenState extends BasePageScreenState<ShareScreen> {
  @override
  String get screenTitle => AppLocalizations.of(context).shareTitle;

  @override
  bool get isAuthenticatedScreen => false;

  UserModel? _user;
  SharedScheduleModel? _schedule;
  List<CourseGroupModel> _courseGroups = [];
  CourseGroupModel? _selectedCourseGroup;
  List<ResourceGroupModel> _resourceGroups = [];
  ResourceGroupModel? _selectedResourceGroup;
  bool _skipResources = false;
  bool _isUnavailable = false;

  @override
  void initState() {
    super.initState();

    // The BLoC context is not ready until after initState
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      _fetchScreenData();
    });
  }

  @override
  List<BlocListener<dynamic, dynamic>> buildListeners(BuildContext context) {
    return [
      BlocListener<AuthBloc, AuthState>(
        listenWhen: (_, current) => current is AuthLoggedOut,
        listener: (context, _) =>
            context.go(NextRoute.carry(AppRoute.signinScreen, '${AppRoute.shareScreen}/${widget.shareToken}')),
      ),
    ];
  }

  @override
  Widget buildScaffold(BuildContext context) {
    return UnauthenticatedScaffold(child: buildMainArea(context));
  }

  @override
  Widget buildMainArea(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 12),

        Center(child: Image.asset(AppAssets.logoImagePath, height: 90.0)),

        const SizedBox(height: 25),

        const Divider(height: 1),

        const SizedBox(height: 25),

        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: ShareScreen.stateAreaMinHeight),
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: _buildState(context)),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildState(BuildContext context) {
    final user = _user;
    final schedule = _schedule;

    if (_isUnavailable) {
      return [
        ErrorCard(
          message: AppLocalizations.of(context).shareUnavailableMessage,
          source: 'share_unavailable',
          onReload: _fetchScreenData,
          expanded: false,
          supportUrl: AppConstants.supportSharingUrl,
        ),
      ];
    } else if (screenError != null) {
      return [
        ErrorCard(
          message: screenError!,
          source: 'share_screen',
          onReload: _fetchScreenData,
          expanded: false,
          supportUrl: AppConstants.supportSharingUrl,
        ),
      ];
    } else if (user == null || schedule == null) {
      return [
        const LoadingIndicator(expanded: false),
        const SizedBox(height: 25 - AppConstants.containerContentInset),
      ];
    }
    return _buildPreview(context, user, schedule);
  }

  List<Widget> _buildPreview(BuildContext context, UserModel user, SharedScheduleModel schedule) {
    final l10n = AppLocalizations.of(context);

    return [
      Text(
        l10n.shareRequestMessage(schedule.sharesCourseGroup ? 'group' : 'class'),
        style: AppStyles.headingText(context),
        textAlign: TextAlign.center,
      ),

      const SizedBox(height: 16),

      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 30),
        child: Column(
          children: [
            AccountEmailField(email: user.email, oauthProviders: user.oauthProviders),

            const SizedBox(height: 4),

            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: isSubmitting ? null : _switchAccount,
                  child: Text(
                    l10n.connectSwitchAccountButton,
                    style: AppStyles.standardBodyText(context).copyWith(color: context.colorScheme.primary),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),

      const SizedBox(height: 16),

      _buildDetails(context, schedule),

      if (!schedule.sharesCourseGroup) ...[
        const SizedBox(height: 16),
        _buildDestinationPicker(context, schedule.courses.first),
      ],

      if (schedule.resourceCount > 0) ...[
        SizedBox(height: schedule.sharesCourseGroup ? 16 : 12),
        _buildResourceGroupPicker(context),
      ],

      const SizedBox(height: 25),

      HeliumElevatedButton(
        buttonText: l10n.importExportImportButton,
        icon: Icons.upload_outlined,
        isLoading: isSubmitting,
        enabled: !isSubmitting,
        onPressed: _import,
      ),

      const SizedBox(height: 8),

      TextButton(
        style: HeliumElevatedButton.textStyle(context.colorScheme),
        onPressed: isSubmitting ? null : () => context.go(AppRoute.plannerScreen),
        child: Text(
          MaterialLocalizations.of(context).cancelButtonLabel,
          style: AppStyles.buttonText(context).copyWith(
            color: isSubmitting ? context.colorScheme.onSurface.withValues(alpha: 0.38) : context.colorScheme.primary,
          ),
        ),
      ),
    ];
  }

  Widget _buildDetails(BuildContext context, SharedScheduleModel schedule) {
    final course = schedule.courses.firstOrNull;

    return Column(
      children: [
        if (schedule.sharesCourseGroup)
          CourseTitleLabel(title: schedule.courseGroupTitle!, color: context.colorScheme.primary, showIcon: false)
        else if (course != null) ...[
          CourseTitleLabel(title: course.title, color: course.color),
          if (course.teacherName.isNotEmpty || course.teacherEmail.isNotEmpty) const SizedBox(height: 6),
          if (course.teacherName.isNotEmpty) Text(course.teacherName, style: AppStyles.standardBodyTextLight(context)),
          if (course.teacherEmail.isNotEmpty)
            Text(course.teacherEmail, style: AppStyles.standardBodyTextLight(context)),
        ],
        if (schedule.sharesCourseGroup)
          ShareDetails(
            gradeScaleLabel: schedule.courseGroupGradeScaleTemplate == null
                ? null
                : GradeScaleTemplate.labelFor(schedule.courseGroupGradeScaleTemplate!),
            alignment: WrapAlignment.center,
          )
        else if (course != null)
          ShareDetails(
            isOnline: course.isOnline,
            room: course.room,
            credits: course.credits,
            gradeScaleLabel: course.gradeScaleTemplate == null
                ? null
                : GradeScaleTemplate.labelFor(course.gradeScaleTemplate!),
            alignment: WrapAlignment.center,
          ),
        const SizedBox(height: 8),
        ShareCounts(
          classCount: schedule.sharesCourseGroup ? schedule.courses.length : null,
          assignmentCount: schedule.homeworkCount,
          alignment: WrapAlignment.center,
        ),
      ],
    );
  }

  Widget _buildDestinationPicker(BuildContext context, SharedCourseModel course) {
    final l10n = AppLocalizations.of(context);
    final selected = _selectedCourseGroup;
    final template = course.gradeScaleTemplate;
    final usesGroupGradeScale =
        selected != null && template != null && !GradeHelper.compatiblePresets(selected.gradeScale).contains(template);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildGroupPicker<CourseGroupModel>(
          label: l10n.shareCourseGroupLabel,
          createLabel: l10n.shareNewGroupOption,
          groups: _courseGroups,
          selected: selected,
          onChanged: (group) => setState(() => _selectedCourseGroup = group),
        ),
        if (usesGroupGradeScale) ...[
          const SizedBox(height: 8),
          Text(l10n.shareGroupGradeScaleMessage, style: AppStyles.smallSecondaryText(context)),
        ],
      ],
    );
  }

  Widget _buildResourceGroupPicker(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return _buildGroupPicker<ResourceGroupModel>(
      label: l10n.shareResourceGroupLabel,
      createLabel: l10n.importExportCreateGroupsOption,
      skipLabel: l10n.shareSkipResourcesOption,
      isSkipped: _skipResources,
      groups: _resourceGroups,
      selected: _selectedResourceGroup,
      onChanged: (group) => setState(() {
        _skipResources = false;
        _selectedResourceGroup = group;
      }),
      onSkip: () => setState(() {
        _skipResources = true;
        _selectedResourceGroup = null;
      }),
    );
  }

  Widget _buildGroupPicker<T extends BaseTitledModel>({
    required String label,
    required String createLabel,
    String? skipLabel,
    bool isSkipped = false,
    required List<T> groups,
    required T? selected,
    required ValueChanged<T?> onChanged,
    VoidCallback? onSkip,
  }) {
    final createItem = DropDownItem<T>(id: -1, label: createLabel, iconData: Icons.add);
    final skipItem = skipLabel == null ? null : DropDownItem<T>(id: -2, label: skipLabel, iconData: Icons.block_outlined);
    final items = [
      createItem,
      ?skipItem,
      for (final group in groups) DropDownItem<T>(id: group.id, value: group, label: group.title),
    ];
    return HeliumDropdown<T>(
      label: label,
      initialValue: isSkipped
          ? skipItem
          : selected == null
          ? createItem
          : items.firstWhere((item) => item.value == selected),
      items: items,
      onChanged: isSubmitting
          ? null
          : (item) {
              if (skipItem != null && item?.id == skipItem.id) {
                onSkip!();
              } else {
                onChanged(item?.value);
              }
            },
    );
  }

  Future<void> _fetchScreenData() async {
    setState(() {
      screenError = null;
      _isUnavailable = false;
      _schedule = null;
    });

    try {
      final results = await Future.wait([
        context.read<AuthBloc>().authRepository.getUser(),
        context.read<CourseBloc>().courseRepository.getCourseGroups(shownOnCalendar: true),
        context.read<ResourceBloc>().resourceRepository.getResourceGroups(),
        dioClient.dio.get(
          ApiUrl.importExportSharePreviewUrl(widget.shareToken),
          options: dioClient.cacheService.noCacheOptions(),
        ),
      ]);
      if (!mounted) return;

      setState(() {
        _user = results[0] as UserModel;
        _courseGroups = results[1] as List<CourseGroupModel>;
        _resourceGroups = results[2] as List<ResourceGroupModel>;
        _schedule = SharedScheduleModel.fromJson((results[3] as Response).data);
      });
    } on DioException catch (e, s) {
      final error = DioErrorMapper.map(e, s);
      if (!mounted) return;
      setState(() {
        if (error is NotFoundException) {
          _isUnavailable = true;
        } else {
          screenError = error.displayMessage;
        }
      });
    } on HeliumException catch (e) {
      _log.warning('Failed to load a share: ${e.runtimeType} code=${e.code}');
      if (!mounted) return;
      setState(() => screenError = e.displayMessage);
    }
  }

  Future<void> _import() async {
    final schedule = _schedule!;
    setState(() => isSubmitting = true);

    int? createdCourseGroupId;
    try {
      int? courseGroupId;
      if (!schedule.sharesCourseGroup) {
        courseGroupId = _selectedCourseGroup?.id;
        if (courseGroupId == null) {
          createdCourseGroupId = await _createCourseGroupFor(schedule.courses.first);
          courseGroupId = createdCourseGroupId;
        }
      }

      final response = await dioClient.dio.post(
        ApiUrl.importExportShareImportUrl(widget.shareToken),
        queryParameters: {
          'course_group': ?courseGroupId,
          'resource_group': ?_selectedResourceGroup?.id,
          if (_skipResources) 'include_resources': 'false',
        },
      );
      if (!mounted) return;

      await dioClient.cacheService.invalidateAll();
      if (!mounted) return;

      context.read<AuthBloc>().add(RefreshScheduleDataEvent());
      unawaited(
        AnalyticsService().logEvent(
          name: AnalyticsEvent.shareImport,
          parameters: {'category': AnalyticsCategory.featureInteraction.value, 'scope': schedule.scope},
        ),
      );
      SnackBarHelper.show(
        context,
        ImportSummary.fromCounts(response.data as Map<String, dynamic>).message,
        seconds: 7,
        useRootMessenger: true,
      );
      context.go(AppRoute.coursesScreen);
    } on DioException catch (e, s) {
      final error = DioErrorMapper.map(e, s);
      await _discardCourseGroup(createdCourseGroupId);
      _failImport(DioErrorMapper.clientErrorMessage(e), unavailable: error is NotFoundException);
    } on HeliumException catch (e) {
      _log.warning('Failed to import a share: ${e.runtimeType} code=${e.code}');
      await _discardCourseGroup(createdCourseGroupId);
      _failImport(e.displayMessage);
    }
  }

  Future<int> _createCourseGroupFor(SharedCourseModel course) async {
    final group = await context.read<CourseBloc>().courseRepository.createCourseGroup(
      CourseGroupRequestModel(
        title: course.title,
        startDate: course.startDate,
        endDate: course.endDate,
        shownOnCalendar: true,
        gradeScaleTemplate: course.gradeScaleTemplate,
      ),
    );
    return group.id;
  }

  Future<void> _discardCourseGroup(int? courseGroupId) async {
    if (courseGroupId == null || !mounted) return;
    try {
      await context.read<CourseBloc>().courseRepository.deleteCourseGroup(courseGroupId);
    } on HeliumException catch (e) {
      _log.warning('Failed to remove the group made for a share: ${e.runtimeType} code=${e.code}');
    }
  }

  void _failImport(String? message, {bool unavailable = false}) {
    if (!mounted) return;
    setState(() {
      isSubmitting = false;
      _isUnavailable = unavailable;
    });
    if (!unavailable) {
      SnackBarHelper.show(
        context,
        message ?? AppLocalizations.of(context).importExportFailedMessage,
        type: SnackType.error,
      );
    }
  }

  void _switchAccount() {
    setState(() {
      isSubmitting = true;
    });

    context.read<AuthBloc>().add(LogoutEvent());
  }
}
