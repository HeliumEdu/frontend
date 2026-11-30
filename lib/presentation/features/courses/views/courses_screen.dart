import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:heliumapp/data/models/planner/attachment_model.dart';
import 'package:heliumapp/data/models/planner/note_model.dart';
import 'package:heliumapp/domain/linked_note_saver.dart';
import 'package:heliumapp/l10n/app_localizations.dart';
import 'package:heliumapp/presentation/features/notebook/bloc/note_bloc.dart';
import 'package:heliumapp/presentation/features/notebook/bloc/note_state.dart';
import 'package:heliumapp/presentation/ui/components/notes_viewer.dart';
import 'package:heliumapp/utils/quill_helpers.dart';
import 'package:heliumapp/config/app_theme.dart';
import 'package:heliumapp/config/pref_service.dart';
import 'package:heliumapp/core/analytics_service.dart';
import 'package:heliumapp/core/feedback_service.dart';
import 'package:heliumapp/utils/color_helpers.dart';
import 'package:heliumapp/data/models/auth/user_settings_model.dart';
import 'package:heliumapp/data/models/planner/course_group_model.dart';
import 'package:heliumapp/data/models/planner/course_model.dart';
import 'package:heliumapp/data/models/planner/course_schedule_model.dart';
import 'package:heliumapp/presentation/features/auth/bloc/auth_bloc.dart';
import 'package:heliumapp/presentation/features/auth/bloc/auth_state.dart';
import 'package:heliumapp/presentation/features/shared/bloc/core/base_event.dart';
import 'package:heliumapp/presentation/features/courses/bloc/category_bloc.dart';
import 'package:heliumapp/presentation/features/courses/bloc/category_state.dart';
import 'package:heliumapp/presentation/features/courses/bloc/course_bloc.dart';
import 'package:heliumapp/presentation/features/courses/bloc/course_event.dart';
import 'package:heliumapp/presentation/features/courses/bloc/course_state.dart';
import 'package:heliumapp/presentation/features/courses/widgets/schedule_summary.dart';
import 'package:heliumapp/presentation/features/planner/bloc/attachment_bloc.dart';
import 'package:heliumapp/presentation/features/planner/bloc/attachment_state.dart';
import 'package:heliumapp/presentation/features/planner/bloc/reminder_bloc.dart';
import 'package:heliumapp/presentation/features/planner/bloc/reminder_state.dart';
import 'package:heliumapp/presentation/features/courses/dialogs/course_group_dialog.dart';
import 'package:heliumapp/presentation/core/views/base_page_screen_state.dart';
import 'package:heliumapp/presentation/features/courses/views/course_add_screen.dart';
import 'package:heliumapp/presentation/ui/components/attachments_menu.dart';
import 'package:heliumapp/presentation/ui/components/course_title_label.dart';
import 'package:heliumapp/presentation/ui/feedback/empty_card.dart';
import 'package:heliumapp/presentation/ui/feedback/error_card.dart';
import 'package:heliumapp/presentation/ui/components/group_dropdown.dart';
import 'package:heliumapp/presentation/ui/components/helium_elevated_button.dart';
import 'package:heliumapp/presentation/ui/components/helium_icon_button.dart';
import 'package:heliumapp/presentation/ui/feedback/loading_indicator.dart';
import 'package:heliumapp/presentation/ui/layout/mobile_gesture_detector.dart';
import 'package:heliumapp/presentation/ui/layout/responsive_card_grid.dart';
import 'package:heliumapp/utils/app_globals.dart';
import 'package:heliumapp/utils/course_group_helpers.dart';
import 'package:heliumapp/utils/error_helpers.dart';
import 'package:heliumapp/utils/format_helpers.dart';
import 'package:heliumapp/utils/grade_helpers.dart';
import 'package:heliumapp/utils/app_style.dart';
import 'package:heliumapp/utils/attachment_helpers.dart';
import 'package:heliumapp/utils/date_time_helpers.dart';
import 'package:heliumapp/utils/platform_behavior.dart';
import 'package:heliumapp/utils/print_helpers.dart';
import 'package:heliumapp/utils/responsive_helpers.dart';
import 'package:heliumapp/utils/screen_dropdown_filter_helpers.dart';
import 'package:heliumapp/utils/sort_helpers.dart';
import 'package:heliumapp/utils/url_helpers.dart';

class CoursesScreen extends StatelessWidget {
  const CoursesScreen({super.key});

  @override
  Widget build(BuildContext context) => const _CoursesProvidedScreen();
}

class _CoursesProvidedScreen extends StatefulWidget {
  const _CoursesProvidedScreen();

  @override
  State<_CoursesProvidedScreen> createState() => _CoursesScreenState();
}

class _CoursesScreenState extends BasePageScreenState<_CoursesProvidedScreen> {
  @override
  bool get enablePrint => true;


  @override
  VoidCallback get actionButtonCallback => () {
    if (_selectedGroupId != null) {
      showCourseAdd(
        context,
        courseGroupId: _selectedGroupId!,
        isNew: true,
      );
    } else {
      showSnackBar(context, AppLocalizations.of(context).coursesCreateGroupFirstMessage, type: SnackType.info);
    }
  };

  @override
  bool get showActionButton => _courseGroups.isNotEmpty;

  List<CourseGroupModel> _courseGroups = [];
  final Map<int, List<CourseModel>> _coursesMap = {};
  final Map<int, int> _categoryCounts = {};
  final Map<int, int> _categoryToCourse = {};
  final Map<int, List<AttachmentModel>> _attachmentsByCourse = {};
  final Map<int, NoteModel> _notesMap = {}; // courseId -> Note
  final Map<int, int> _reminderCounts = {};
  final Map<int, int> _reminderToCourse = {};
  final Map<int, int> _scheduleToCourse = {};
  int? _selectedGroupId;

  @override
  Future<UserSettingsModel?> loadSettings() {
    return super.loadSettings().then((settings) {
      if (!mounted || settings == null) return settings;
      _restoreSelectedGroup(settings);
      return settings;
    });
  }

  @override
  void loadScreenData({
    required bool forceRefresh,
    bool keepPlace = false,
    bool background = false,
  }) {
    if (forceRefresh &&
        !keepPlace &&
        !(settingsLoaded && userSettings.rememberFilterState)) {
      setState(() {
        _selectedGroupId = CourseGroupHelpers.currentGroupId(_courseGroups);
      });
    }
    context.read<CourseBloc>().add(
      FetchCoursesScreenDataEvent(
        origin: EventOrigin.screen,
        forceRefresh: forceRefresh,
        passive: forceRefresh,
        background: background,
      ),
    );
  }

  void _replaceCourseGroup(CourseGroupModel courseGroup) {
    setState(() {
      final index = _courseGroups.indexWhere((g) => g.id == courseGroup.id);
      if (index == -1) return;
      _courseGroups[index] = courseGroup;
      Sort.byStartDate(_courseGroups);
    });
  }

  void _replaceCourse(CourseModel course) {
    setState(() {
      for (final courses in _coursesMap.values) {
        courses.removeWhere((c) => c.id == course.id);
      }
      _coursesMap.putIfAbsent(course.courseGroup, () => []).add(course);
      Sort.byTitle(_coursesMap[course.courseGroup]!);
    });
  }

  @override
  List<BlocListener<dynamic, dynamic>> buildListeners(BuildContext context) {
    return [
      BlocListener<AuthBloc, AuthState>(
        listener: (context, state) {
          if (state is AuthScheduleDataRefreshed) {
            context.read<CourseBloc>().add(
              FetchCoursesScreenDataEvent(origin: EventOrigin.screen),
            );
          } else if (state is AuthProfileUpdated) {
            setState(() {
              userSettings = state.user.settings;
            });
          }
        },
      ),
      BlocListener<CourseBloc, CourseState>(
        listener: (context, state) {
          if (state is CoursesError &&
              state.origin == EventOrigin.screen &&
              !state.background) {
            setState(() { isLoading = false; screenError = state.message; });
          } else if (state is CoursesScreenDataFetched) {
            _populateScreenData(state);
          } else if (state is CourseGroupCreated) {
            showSnackBar(context, AppLocalizations.of(context).courseGroupCreatedMessage);

            setState(() {
              _courseGroups.add(state.courseGroup);
              Sort.byStartDate(_courseGroups);
              _selectedGroupId = state.courseGroup.id;
              _coursesMap[_selectedGroupId!] = [];
            });
            _saveSelectedGroup();
            if (!state.courseGroup.exampleSchedule &&
                _courseGroups.where((g) => !g.exampleSchedule).length >= 2) {
              FeedbackService().scheduleReviewRequest();
            }
          } else if (state is CourseGroupUpdated) {
            // No snackbar on updates
            _replaceCourseGroup(state.courseGroup);
          } else if (state is CourseGroupConflict) {
            _replaceCourseGroup(state.latest);
          } else if (state is CourseGroupDeleted) {
            showSnackBar(context, AppLocalizations.of(context).courseGroupDeletedMessage);

            setState(() {
              _courseGroups.removeWhere((g) => g.id == state.id);
              _coursesMap.remove(state.id);
              if (_courseGroups.isEmpty) {
                _selectedGroupId = null;
              } else if (!_courseGroups.any((g) => g.id == _selectedGroupId)) {
                // Reset if selected group was deleted
                _selectedGroupId = CourseGroupHelpers.currentGroupId(
                  _courseGroups,
                );
              }
            });
            _saveSelectedGroup();
          } else if (state is CourseCreated) {
            setState(() {
              _coursesMap
                  .putIfAbsent(state.course.courseGroup, () => [])
                  .add(state.course);
              Sort.byTitle(_coursesMap[state.course.courseGroup]!);
            });
            _applyLinkedNoteSave(state.course.id, state.linkedNoteSave);
            unawaited(AnalyticsService().setUserProperty(
              name: 'course_load_bucket',
              value: _courseLoadBucket(_ownCourseCount()),
            ));
          } else if (state is CourseUpdated) {
            _replaceCourse(state.course);
            _applyLinkedNoteSave(state.course.id, state.linkedNoteSave);
          } else if (state is CourseExceptionsUpdated) {
            _replaceCourse(state.course);
          } else if (state is CourseConflict) {
            _replaceCourse(state.latest);
            _applyLinkedNoteSave(state.latest.id, state.linkedNoteSave);
          } else if (state is CourseScreenDataFetched && state.course != null) {
            context.read<CourseBloc>().add(
              FetchCoursesScreenDataEvent(
                origin: EventOrigin.subScreen,
                forceRefresh: true,
                passive: true,
              ),
            );
          } else if (state is CourseDeleted) {
            showSnackBar(context, AppLocalizations.of(context).courseDeletedMessage);

            setState(() {
              for (final courses in _coursesMap.values) {
                courses.removeWhere((c) => c.id == state.id);
              }
              _notesMap.remove(state.id);
            });
            unawaited(AnalyticsService().setUserProperty(
              name: 'course_load_bucket',
              value: _courseLoadBucket(_ownCourseCount()),
            ));
          } else if (state case CourseScheduleCreated(:final schedule) ||
              CourseScheduleUpdated(:final schedule) ||
              CourseScheduleExceptionsUpdated(:final schedule)) {
            // Find the schedule's course across loaded groups (its group may
            // differ from the active filter) and replace that schedule by id
            // rather than assuming a single schedule at index 0.
            setState(() {
              _scheduleToCourse[schedule.id] = schedule.course;

              for (final courses in _coursesMap.values) {
                final courseIndex = courses.indexWhere(
                  (c) => c.id == schedule.course,
                );
                if (courseIndex == -1) continue;

                final schedules = courses[courseIndex].schedules;
                final scheduleIndex = schedules.indexWhere(
                  (s) => s.id == schedule.id,
                );
                if (scheduleIndex >= 0) {
                  schedules[scheduleIndex] = schedule;
                } else {
                  schedules.add(schedule);
                }
                Sort.byTitle(courses);
                break;
              }
            });
          } else if (state is CourseScheduleDeleted) {
            final courseId = _scheduleToCourse.remove(state.id);
            if (courseId != null) {
              setState(() {
                for (final courses in _coursesMap.values) {
                  final courseIndex = courses.indexWhere((c) => c.id == courseId);
                  if (courseIndex == -1) continue;

                  courses[courseIndex].schedules.removeWhere(
                    (s) => s.id == state.id,
                  );
                  break;
                }
              });
            }
          }
        },
      ),
      BlocListener<NoteBloc, NoteState>(
        listener: (context, state) {
          if (state is NoteCreated) {
            setState(() => _placeNoteUnderItsCourse(state.note));
          } else if (state is NoteUpdated) {
            setState(() => _placeNoteUnderItsCourse(state.note));
          } else if (state is NoteDeleted) {
            setState(() {
              _notesMap.removeWhere((_, note) => note.id == state.noteId);
            });
          }
        },
      ),
      BlocListener<CategoryBloc, CategoryState>(
        listener: (context, state) {
          if (state is CategoryCreated) {
            setState(() {
              _categoryCounts[state.category.course] =
                  (_categoryCounts[state.category.course] ?? 0) + 1;
              _categoryToCourse[state.category.id] = state.category.course;
            });
          } else if (state is CategoryDeleted) {
            final courseId = _categoryToCourse.remove(state.id);
            if (courseId != null) {
              setState(() {
                final current = _categoryCounts[courseId] ?? 0;
                if (current > 1) {
                  _categoryCounts[courseId] = current - 1;
                } else {
                  _categoryCounts.remove(courseId);
                }
              });
            }
          } else if (state is CategoriesFetched && state.categories.isNotEmpty) {
            final courseId = state.categories.first.course;
            setState(() {
              _categoryToCourse.removeWhere((_, v) => v == courseId);
              _categoryCounts[courseId] = state.categories.length;
              for (final category in state.categories) {
                _categoryToCourse[category.id] = courseId;
              }
            });
          }
        },
      ),
      BlocListener<AttachmentBloc, AttachmentState>(
        listener: (context, state) {
          if (state is AttachmentsCreated) {
            setState(() {
              for (final attachment in state.attachments) {
                if (attachment.course case final courseId?) {
                  _attachmentsByCourse.putIfAbsent(courseId, () => []).add(attachment);
                }
              }
            });
          } else if (state is AttachmentDeleted && state.courseId != null) {
            setState(() {
              _attachmentsByCourse[state.courseId]
                  ?.removeWhere((attachment) => attachment.id == state.id);
            });
          }
        },
      ),
      BlocListener<ReminderBloc, ReminderState>(
        listener: (context, state) {
          if (state is ReminderCreated) {
            final courseId = state.reminder.course?.id;
            if (courseId != null) {
              setState(() {
                _reminderCounts[courseId] =
                    (_reminderCounts[courseId] ?? 0) + 1;
                _reminderToCourse[state.reminder.id] = courseId;
              });
            }
          } else if (state is ReminderDeleted) {
            final courseId = _reminderToCourse.remove(state.id);
            if (courseId != null) {
              setState(() {
                final current = _reminderCounts[courseId] ?? 0;
                if (current > 1) {
                  _reminderCounts[courseId] = current - 1;
                } else {
                  _reminderCounts.remove(courseId);
                }
              });
            }
          }
        },
      ),
    ];
  }

  @override
  Widget buildHeaderArea(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: PrintableArea.capturing,
      builder: (context, isCapturing, _) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: GroupDropdown(
          groups: _courseGroups,
          initialSelection: _courseGroups.firstWhereOrNull(
            (g) => g.id == _selectedGroupId,
          ),
          isReadOnly: isCapturing,
          onChanged: (value) {
            // The "+" button has a null value
            if (value == null) return;
            if (value.id == _selectedGroupId) return;

            setState(() {
              _selectedGroupId = value.id;
            });
            _saveSelectedGroup();
          },
          onCreate: () {
            showCourseGroupDialog(
              parentContext: context,
              isEdit: false,
              latestGroup: CourseGroupHelpers.latestGroup(_courseGroups),
            );
          },
          onEdit: (group) {
            showCourseGroupDialog(
              parentContext: context,
              isEdit: true,
              group: group,
            );
          },
        ),
      ),
    );
  }


  @override
  Widget buildMainArea(BuildContext context) {
    return BlocBuilder<CourseBloc, CourseState>(
      builder: (context, state) {
        if (state is CoursesLoading && state.origin == EventOrigin.screen) {
          return const Center(child: LoadingIndicator(expanded: false));
        }

        if (screenError != null) {
          return ErrorCard(
            message: screenError!,
            source: 'courses_screen',
            onReload: reloadPage,
          );
        }

        if (_courseGroups.isEmpty) {
          return EmptyCard(
            icon: Icons.school,
            title: AppLocalizations.of(context).coursesNoGroupsTitle,
            message: AppLocalizations.of(context).coursesNoGroupsMessage,
            expanded: false,
            action: HeliumElevatedButton(
              buttonText: AppLocalizations.of(context).coursesWhereToStartButton,
              icon: Icons.menu_book_outlined,
              backgroundColor: context.colorScheme.onSurfaceVariant,
              fullWidth: false,
              onPressed: () => UrlHelpers.launchWebUrl(AppConstants.supportWhereToStartUrl),
            ),
          );
        }

        if (_selectedGroupId == null ||
            (_coursesMap[_selectedGroupId]?.isEmpty ?? true)) {
          final hasClassesElsewhere = _coursesMap.values.any(
            (courses) => courses.isNotEmpty,
          );
          return EmptyCard(
            icon: Icons.school,
            title: hasClassesElsewhere
                ? AppLocalizations.of(context).coursesNoClassesInGroupTitle
                : AppLocalizations.of(context).coursesNoClassesTitle,
            message: AppLocalizations.of(context).commonAddToGetStartedMessage,
            expanded: false,
            action: HeliumElevatedButton(
              buttonText: AppLocalizations.of(context).coursesWhereToStartButton,
              icon: Icons.menu_book_outlined,
              backgroundColor: context.colorScheme.onSurfaceVariant,
              fullWidth: false,
              onPressed: () => UrlHelpers.launchWebUrl(AppConstants.supportWhereToStartUrl),
            ),
          );
        }

        return _buildCoursesList();
      },
    );
  }

  Widget _buildCoursesList() {
    if (_selectedGroupId == null) {
      return const SizedBox.shrink();
    }

    return ValueListenableBuilder<bool>(
      valueListenable: PrintableArea.capturing,
      builder: (context, isCapturing, _) => ResponsiveCardGrid<CourseModel>(
        maxCardWidth: Responsive.isDesktop(context) ? 430 : 390,
        shrinkWrap: isCapturing,
        printPageBreakAfterRow: true,
        items: _coursesMap[_selectedGroupId]!,
        itemBuilder: (context, course) {
          try {
            return _buildCourseCard(context, course);
          } catch (e, st) {
            ErrorHelpers.logAndReport(
              'Failed to render course card ${course.id}',
              e,
              st,
            );
            return const SizedBox.shrink();
          }
        },
      ),
    );
  }

  void _populateScreenData(CoursesScreenDataFetched state) {
    setState(() {
      _courseGroups = state.courseGroups;
      Sort.byStartDate(_courseGroups);

      _coursesMap.clear();
      for (var group in _courseGroups) {
        _coursesMap[group.id] = state.courses
            .where((c) => c.courseGroup == group.id)
            .toList();
        Sort.byTitle(_coursesMap[group.id]!);
      }

      _scheduleToCourse.clear();
      for (final course in state.courses) {
        for (final schedule in course.schedules) {
          _scheduleToCourse[schedule.id] = course.id;
        }
      }

      _categoryCounts.clear();
      _categoryToCourse.clear();
      for (final category in state.categories) {
        _categoryCounts[category.course] =
            (_categoryCounts[category.course] ?? 0) + 1;
        _categoryToCourse[category.id] = category.course;
      }

      _notesMap.clear();
      for (final note in state.notes) {
        if (note.courses.isNotEmpty) {
          _upsertNoteForCourse(note.courses.first, note);
        }
      }

      _attachmentsByCourse.clear();
      for (final attachment in state.attachments) {
        if (attachment.course case final courseId?) {
          _attachmentsByCourse.putIfAbsent(courseId, () => []).add(attachment);
        }
      }

      _reminderCounts.clear();
      _reminderToCourse.clear();
      for (final reminder in state.reminders) {
        final courseId = reminder.course?.id;
        if (courseId != null) {
          _reminderCounts[courseId] = (_reminderCounts[courseId] ?? 0) + 1;
          _reminderToCourse[reminder.id] = courseId;
        }
      }

      _selectedGroupId = _selectableGroupId(_selectedGroupId);

      isLoading = false;
      screenError = null;
    });

  }

  int? _selectableGroupId(int? candidate) =>
      _courseGroups.any((g) => g.id == candidate)
          ? candidate
          : CourseGroupHelpers.currentGroupId(_courseGroups);

  Widget _buildCourseCard(BuildContext context, CourseModel course) {
    final categoryCount = _categoryCounts[course.id] ?? 0;
    final attachments = _attachmentsByCourse[course.id] ?? const <AttachmentModel>[];
    final attachmentCount = attachments.length;
    final reminderCount = _reminderCounts[course.id] ?? 0;
    final gradeScaleLabel = GradeHelper.gradeScaleLabelFor(
      course,
      _courseGroups.firstWhereOrNull((group) => group.id == course.courseGroup),
    );

    return MobileGestureDetector(
      onTap: () => _onEdit(course),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppConstants.containerContentInset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: CourseTitleLabel(
                      title: course.title,
                      color: course.color,
                    ),
                  ),
                  if (course.teacherEmail.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    PrintHidden(
                      child: HeliumIconButton(
                        onPressed: () {
                          UrlHelpers.launchMailUrl(course.teacherEmail);
                        },
                        icon: Icons.email_outlined,
                        label: AppLocalizations.of(context).plannerEmailTeacherLabel,
                        color: context.semanticColors.info,
                      ),
                    ),
                  ],
                  if (course.website != null) ...[
                    const SizedBox(width: 8),
                    PrintHidden(
                      child: HeliumIconButton(
                        onPressed: () {
                          UrlHelpers.launchWebUrl(course.website.toString());
                        },
                        icon: Icons.launch_outlined,
                        label: AppLocalizations.of(context).plannerLaunchClassWebsiteLabel,
                        color: context.semanticColors.success,
                      ),
                    ),
                  ],
                  if (PlatformBehavior.showItemActions(context)) ...[
                    const SizedBox(width: 8),
                    PrintHidden(
                      child: HeliumIconButton(
                        onPressed: () => _onEdit(course),
                        icon: Icons.edit_outlined,
                        showTooltip: false,
                        label: AppLocalizations.of(context).commonEditLabel,
                      ),
                    ),
                  ],
                ],
              ),

              const SizedBox(height: 16),

              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (course.teacherName.isNotEmpty) ...[
                          SelectableText(
                            course.teacherName,
                            style: AppStyles.headingText(context),
                          ),
                          const SizedBox(height: 6),
                        ],
                        if (course.isOnline)
                          Row(
                            children: [
                              Icon(
                                Icons.language,
                                size: Responsive.getIconSize(
                                  context,
                                  mobile: 16,
                                  tablet: 18,
                                  desktop: 20,
                                ),
                                color: context.colorScheme.onSurface.withValues(
                                  alpha: 0.4,
                                ),
                              ),
                              const SizedBox(width: 4),
                              SelectableText(
                                AppLocalizations.of(context).plannerOnlineLabel,
                                style: AppStyles.standardBodyText(
                                  context,
                                ).copyWith(
                                  color: context.colorScheme.onSurface
                                      .withValues(alpha: 0.5),
                                  fontSize: Responsive.getFontSize(
                                    context,
                                    mobile: 13,
                                    tablet: 14,
                                    desktop: 15,
                                  ),
                                ),
                              ),
                            ],
                          )
                        else if (course.room.isNotEmpty)
                          Row(
                            children: [
                              Icon(
                                Icons.pin_drop_outlined,
                                size: Responsive.getIconSize(
                                  context,
                                  mobile: 16,
                                  tablet: 18,
                                  desktop: 20,
                                ),
                                color: context.colorScheme.onSurface
                                    .withValues(alpha: 0.4),
                              ),
                              const SizedBox(width: 4),
                              SelectableText(
                                course.room,
                                style: AppStyles.standardBodyText(
                                  context,
                                ).copyWith(
                                  color: context.colorScheme.onSurface
                                      .withValues(alpha: 0.5),
                                  fontSize: Responsive.getFontSize(
                                    context,
                                    mobile: 13,
                                    tablet: 14,
                                    desktop: 15,
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (categoryCount > 0) ...[
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.category_outlined,
                              size: Responsive.getIconSize(
                                context,
                                mobile: 14,
                                tablet: 16,
                                desktop: 16,
                              ),
                              color: context.colorScheme.onSurface.withValues(
                                alpha: 0.5,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              AppLocalizations.of(context).coursesCategoryCount(categoryCount),
                              style: AppStyles.smallSecondaryText(
                                context,
                              ).copyWith(
                                color: context.colorScheme.onSurface.withValues(
                                  alpha: 0.6,
                                ),
                              ),
                            ),
                            if (course.hasWeightedGrading == true) ...[
                              const SizedBox(width: 6),
                              Tooltip(
                                message: AppLocalizations.of(context).coursesWeightedGradingTooltip,
                                child: Icon(
                                  Icons.balance,
                                  size: Responsive.getIconSize(
                                    context,
                                    mobile: 14,
                                    tablet: 16,
                                    desktop: 16,
                                  ),
                                  color: context.colorScheme.onSurface,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                      if (course.credits > 0) ...[
                        const SizedBox(height: 6),
                        _buildCardDetail(
                          context,
                          icon: Icons.school_outlined,
                          text: _formatCredits(course.credits),
                        ),
                      ],
                      if (gradeScaleLabel != null) ...[
                        const SizedBox(height: 6),
                        _buildCardDetail(
                          context,
                          icon: Icons.table_rows_outlined,
                          text: gradeScaleLabel,
                          tooltip: AppLocalizations.of(context).coursesGradeScaleTooltip,
                        ),
                      ],
                      if (attachmentCount > 0) ...[
                        AttachmentCountButton(
                          count: attachmentCount,
                          onPressed: (anchorContext) => showAttachmentsMenu(
                            context,
                            anchorContext: anchorContext,
                            groups: AttachmentGroups.forCourse(course.id, attachments),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 12),

              const Divider(),

              const SizedBox(height: 12),

              Row(
                children: [
                  Icon(
                    Icons.date_range_outlined,
                    size: Responsive.getIconSize(
                      context,
                      mobile: 16,
                      tablet: 18,
                      desktop: 20,
                    ),
                    color: context.colorScheme.onSurface.withValues(alpha: AppStyles.mutedIconAlpha),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: SelectableText(
                      HeliumDateTime.formatDateRange(course.startDate, course.endDate),
                      style: AppStyles.standardBodyText(context).copyWith(
                        color: context.colorScheme.onSurface.withValues(
                          alpha: 0.5,
                        ),
                        fontSize: Responsive.getFontSize(
                          context,
                          mobile: 13,
                          tablet: 14,
                          desktop: 15,
                        ),
                      ),
                    ),
                  ),
                  if (reminderCount > 0) ...[
                    Icon(
                      Icons.notifications_outlined,
                      size: Responsive.getIconSize(
                        context,
                        mobile: 14,
                        tablet: 16,
                        desktop: 16,
                      ),
                      color: context.colorScheme.primary.withValues(
                        alpha: 0.9,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '$reminderCount',
                      style: AppStyles.smallSecondaryText(
                        context,
                      ).copyWith(
                        color: context.colorScheme.primary.withValues(
                          alpha: 0.9,
                        ),
                      ),
                    ),
                  ],
                ],
              ),

              if (course.schedules.any(
                (schedule) =>
                    schedule.daysOfWeek != '0000000' || schedule.isRotating,
              )) ...[
                const SizedBox(height: 12),

                Column(children: _buildCourseScheduleContainers(course)),
              ],

              if (_notesMap[course.id] case final note?
                  when !isNotesEmpty(note.content)) ...[
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 12),
                NotesViewer(notes: note.content),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _upsertNoteForCourse(int courseId, NoteModel note) {
    _notesMap[courseId] = note;
  }

  void _placeNoteUnderItsCourse(NoteModel note) {
    _notesMap.removeWhere((_, existing) => existing.id == note.id);
    final courseId = note.courses.firstOrNull;
    if (courseId != null) {
      _upsertNoteForCourse(courseId, note);
    }
  }

  void _applyLinkedNoteSave(int courseId, LinkedNoteSave? linkedNoteSave) {
    final note = linkedNoteSave?.note;
    if (linkedNoteSave?.isDeleted ?? false) {
      setState(() => _notesMap.remove(courseId));
    } else if (note != null) {
      setState(() => _upsertNoteForCourse(courseId, note));
    }
  }

  Widget _buildCardDetail(
    BuildContext context, {
    required IconData icon,
    required String text,
    String? tooltip,
  }) {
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

  String _formatCredits(double credits) {
    final formatted = HeliumNumber.format(credits, fractionDigits: 1, trimZeros: true);
    return AppLocalizations.of(context).coursesCreditCount(credits, formatted);
  }

  List<Container> _buildCourseScheduleContainers(CourseModel course) {
    final List<Container> containers = [];

    final renderable = course.schedules
        .where((s) => s.daysOfWeek != '0000000' || s.isRotating)
        .toList();
    final ordered = Sort.courseSchedulesForDisplay(renderable);

    for (final schedule in ordered) {
      if (schedule.groupsByTime().isEmpty) {
        continue;
      }

      containers.add(_buildScheduleContainer(schedule, course.color));
    }

    return containers;
  }

  Container _buildScheduleContainer(CourseScheduleModel schedule, Color color) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: BadgeColors.background(context, color),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: BadgeColors.border(context, color)),
      ),
      child: ScheduleSummary(
        schedule: schedule,
        color: color,
        selectable: true,
      ),
    );
  }

  void _onEdit(CourseModel course) {
    showCourseAdd(
      context,
      courseGroupId: course.courseGroup,
      courseId: course.id,
      isNew: false,
    );
  }

  int _ownCourseCount() => _courseGroups
      .where((group) => !group.exampleSchedule)
      .fold(0, (sum, group) => sum + (_coursesMap[group.id]?.length ?? 0));

  String _courseLoadBucket(int count) {
    if (count <= 1) return '1';
    if (count <= 3) return '2_3';
    if (count <= 5) return '4_5';
    return '6_plus';
  }

  void _saveSelectedGroup() {
    if (_selectedGroupId == null || !settingsLoaded) return;

    ScreenDropdownFilterHelpers.save(
      ScreensDropdownFilterPrefKey.courseGroupId,
      _selectedGroupId!,
      userSettings,
    );
  }

  void _restoreSelectedGroup(UserSettingsModel settings) {
    final savedGroupId = ScreenDropdownFilterHelpers.restore(
      ScreensDropdownFilterPrefKey.courseGroupId,
      settings,
    );
    if (savedGroupId == null) return;

    setState(() {
      _selectedGroupId = _courseGroups.isEmpty
          ? savedGroupId
          : _selectableGroupId(savedGroupId);
    });
  }
}
