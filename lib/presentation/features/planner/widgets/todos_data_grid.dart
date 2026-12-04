import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:heliumapp/config/analytics_event.dart';
import 'package:heliumapp/config/app_theme.dart';
import 'package:heliumapp/core/analytics_service.dart';
import 'package:heliumapp/data/models/auth/user_settings_model.dart';
import 'package:heliumapp/data/models/planner/category_model.dart';
import 'package:heliumapp/data/models/planner/course_model.dart';
import 'package:heliumapp/data/models/planner/homework_model.dart';
import 'package:heliumapp/data/sources/planner_item_data_source.dart';
import 'package:heliumapp/l10n/app_localizations.dart';
import 'package:heliumapp/presentation/features/planner/widgets/planner_item_meta_row.dart';
import 'package:heliumapp/presentation/ui/components/category_title_label.dart';
import 'package:heliumapp/presentation/ui/components/course_title_label.dart';
import 'package:heliumapp/presentation/ui/components/grade_label.dart';
import 'package:heliumapp/presentation/ui/components/helium_icon_button.dart';
import 'package:heliumapp/presentation/ui/components/helium_pager.dart';
import 'package:heliumapp/presentation/ui/components/helium_text.dart';
import 'package:heliumapp/presentation/ui/components/hover_tap_target.dart';
import 'package:heliumapp/presentation/ui/feedback/empty_card.dart';
import 'package:heliumapp/presentation/ui/feedback/loading_indicator.dart';
import 'package:heliumapp/presentation/ui/components/base_data_grid.dart';
import 'package:heliumapp/presentation/ui/components/attachments_menu.dart';
import 'package:heliumapp/presentation/ui/components/resources_menu.dart';
import 'package:heliumapp/utils/error_helpers.dart';
import 'package:heliumapp/utils/app_globals.dart';
import 'package:heliumapp/utils/format_helpers.dart';
import 'package:heliumapp/utils/platform_behavior.dart';
import 'package:heliumapp/utils/print_helpers.dart';
import 'package:heliumapp/utils/snack_bar_helpers.dart';
import 'package:heliumapp/utils/storage_helpers.dart';
import 'package:heliumapp/utils/app_style.dart';
import 'package:heliumapp/utils/color_helpers.dart';
import 'package:heliumapp/utils/date_time_helpers.dart';
import 'package:heliumapp/config/app_route.dart';
import 'package:heliumapp/config/locale_notifier.dart';
import 'package:heliumapp/utils/deep_link_helpers.dart';
import 'package:heliumapp/utils/grade_helpers.dart';
import 'package:heliumapp/utils/planner_helper.dart';
import 'package:heliumapp/utils/responsive_helpers.dart';
import 'package:logging/logging.dart';
import 'package:syncfusion_flutter_core/theme.dart';
import 'package:syncfusion_flutter_datagrid/datagrid.dart';
import 'package:heliumapp/utils/url_helpers.dart';

final _log = Logger('presentation.widgets');

/// Column definitions with responsive visibility breakpoints
enum TodosColumn {
  completed(mobileWidth: 44, fixedWidth: 48, isCheckbox: true),
  title(mobileWidth: 70, desktopWidth: 95),
  due(mobileWidth: 154, slimMobileWidth: 124, desktopWidth: 166),
  className(minViewportWidth: 650, fixedWidth: 120),
  category(minViewportWidth: 950, fixedWidth: 129),
  priority(minViewportWidth: 1150, fixedWidth: 116),
  grade(mobileWidth: 98, fixedWidth: 106),
  meta(minViewportWidth: 1050, fixedWidth: 108);

  const TodosColumn({
    this.fixedWidth,
    this.mobileWidth,
    this.slimMobileWidth,
    this.desktopWidth,
    this.minViewportWidth,
    this.isCheckbox = false,
  });

  final double? fixedWidth;
  final double? mobileWidth;
  final double? slimMobileWidth;
  final double? desktopWidth;
  final double? minViewportWidth;
  final bool isCheckbox;

  double? widthForLayout({
    required bool isMobile,
    bool isSlimMobile = false,
  }) {
    if (isSlimMobile && slimMobileWidth != null) return slimMobileWidth;
    if (isMobile && mobileWidth != null) return mobileWidth;
    if (desktopWidth != null) return desktopWidth;
    return fixedWidth;
  }

  String get label => switch (this) {
    completed || meta => '',
    title => LocaleNotifier().localizations.todosTitleColumn,
    due => LocaleNotifier().localizations.todosDueColumnHeader,
    className => LocaleNotifier().localizations.todosClassColumn,
    category => LocaleNotifier().localizations.todosCategoryColumn,
    priority => LocaleNotifier().localizations.todosPriorityColumn,
    grade => LocaleNotifier().localizations.todosGradeColumnHeader,
  };
}

class TodosDataGrid extends StatefulWidget {
  final PlannerItemDataSource dataSource;
  final Function(HomeworkModel) onTap;
  final Function(HomeworkModel, bool) onToggleCompleted;
  final Future<bool> Function(BuildContext, HomeworkModel) onDelete;

  const TodosDataGrid({
    super.key,
    required this.dataSource,
    required this.onTap,
    required this.onToggleCompleted,
    required this.onDelete,
  });

  @override
  State<TodosDataGrid> createState() => TodosDataGridState();
}

class TodosDataGridState extends BaseDataGridState<TodosDataGrid> {
  static const _headerCheckboxIconSize = 16.0;

  /// The outline's box starts 3/24 into the icon.
  static const _headerCheckboxGlyphInset = _headerCheckboxIconSize * 3 / 24;

  static const List<int> _itemsPerPageOptions = [5, 10, 25, 50, 100, -1];

  late TodosDataSource _dataSource;
  bool _isInitialized = false;
  bool _hasInitializedNavigation = false;
  bool _isInitializing = false;
  bool _isExporting = false;

  int _currentPage = 1;
  int _itemsPerPage = 10;

  @override
  void initState() {
    super.initState();
    _itemsPerPage = widget.dataSource.todosItemsPerPage;
    widget.dataSource.changeNotifier.addListener(_onDataSourceChanged);
    _dataSource = _buildDataSource();
    _initializeData();
  }

  @override
  void didUpdateWidget(TodosDataGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isInitialized) {
      _initializeData();
    }
  }

  @override
  void dispose() {
    widget.dataSource.changeNotifier.removeListener(_onDataSourceChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final homeworks = widget.dataSource.filteredHomeworks;

    final totalItems = homeworks.length;
    final isShowingAll = _itemsPerPage == -1;
    final effectiveItemsPerPage =
        isShowingAll ? totalItems : _itemsPerPage;
    final totalPages = isShowingAll
        ? 1
        : totalItems > 0
            ? (totalItems / effectiveItemsPerPage).ceil()
            : 1;

    var effectiveCurrentPage = _currentPage;
    if (_isInitialized && effectiveCurrentPage > totalPages && totalPages > 0) {
      effectiveCurrentPage = 1;
      // Defer page reset because this runs during build; setState must wait
      // until the current frame completes to avoid a nested rebuild error
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _currentPage != 1) {
          _currentPage = 1;
          _dataSource.updatePagination(
            currentPage: 1,
            itemsPerPage: _itemsPerPage,
          );
          setState(() {});
        }
      });
    }

    final startIndex =
        isShowingAll ? 0 : (effectiveCurrentPage - 1) * effectiveItemsPerPage;
    final endIndex = isShowingAll
        ? totalItems
        : (startIndex + effectiveItemsPerPage).clamp(0, totalItems);

    final isMobile = Responsive.isMobile(context);
    final isTouchDevice = PlatformBehavior.usesTouchInteractions;
    final isCompact = Responsive.isCompact(context);
    final isCapturing = PrintableArea.capturing.value;
    final showActions = !(isTouchDevice || isCapturing || isCompact);

    final headerColor =
        context.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5);

    final columns = _buildColumns(isMobile, showActions);
    _dataSource.visibleColumnNames = {
      for (final column in columns) column.columnName,
    };

    return Stack(
      children: [
        Container(
          decoration: BoxDecoration(color: context.colorScheme.surface),
          child: Column(
            mainAxisSize: isCapturing ? MainAxisSize.min : MainAxisSize.max,
            children: [
              _buildGridSection(context, headerColor, columns, isCompact, isTouchDevice, isCapturing, totalItems),
              HeliumPager(
                startIndex: startIndex,
                endIndex: endIndex,
                totalItems: totalItems,
                isShowingAll: isShowingAll,
                totalPages: totalPages,
                currentPage: effectiveCurrentPage,
                onPageChanged: (page) {
                  _currentPage = page;
                  _dataSource.updatePagination(
                    currentPage: page,
                    itemsPerPage: _itemsPerPage,
                  );
                  setState(() {});
                },
                itemsPerPage: _itemsPerPage,
                itemsPerPageOptions: _itemsPerPageOptions,
                onItemsPerPageChanged: (value) {
                  _itemsPerPage = value;
                  _currentPage = 1;
                  widget.dataSource.todosItemsPerPage = value;
                  _dataSource.updatePagination(
                    currentPage: 1,
                    itemsPerPage: value,
                  );
                  setState(() {});
                },
                trailingAction: Responsive.isNarrowMobile(context)
                    ? null
                    : Builder(builder: (context) {
                  final isDisabled = _isExporting || totalItems == 0;
                  return TextButton.icon(
                  onPressed: isDisabled
                      ? null
                      : () async {
                          setState(() => _isExporting = true);
                          try {
                            final export = buildExportCsv();
                            final result = await HeliumStorage.downloadBytes(
                              export.bytes,
                              export.filename,
                            );
                            if (result.saved) {
                              unawaited(AnalyticsService().logEvent(name: AnalyticsEvent.todosExportCsv, parameters: {'category': 'feature_interaction'}));
                            }
                            if (context.mounted && !result.cancelled) {
                              SnackBarHelper.show(
                                context,
                                result.saved
                                    ? AppLocalizations.of(context).todosExportedMessage(export.filename)
                                    : result.errorMessage ?? AppLocalizations.of(context).todosNothingExportedMessage,
                                type: result.saved
                                    ? SnackType.success
                                    : SnackType.error,
                              );
                            }
                          } finally {
                            if (mounted) setState(() => _isExporting = false);
                          }
                        },
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: Visibility(
                    visible: !_isExporting,
                    maintainSize: true,
                    maintainAnimation: true,
                    maintainState: true,
                    child: const Icon(Icons.download, size: 16),
                  ),
                  label: Stack(
                    alignment: Alignment.center,
                    children: [
                      Visibility(
                        visible: !_isExporting,
                        maintainSize: true,
                        maintainAnimation: true,
                        maintainState: true,
                        child: Text(
                          AppLocalizations.of(context).todosExportCsvButton,
                          style: AppStyles.smallSecondaryText(context).copyWith(
                            color: isDisabled
                                ? context.colorScheme.onSurface.withValues(alpha: 0.38)
                                : context.colorScheme.primary,
                          ),
                        ),
                      ),
                      if (_isExporting)
                        LoadingIndicator(
                          size: 16,
                          strokeWidth: 2,
                          expanded: false,
                          color: context.colorScheme.onSurface.withValues(alpha: 0.38),
                        ),
                    ],
                  ),
                );
                }),
              ),
            ],
          ),
        ),
        if (!_isInitialized)
          Positioned.fill(
            child: Container(
              color: context.colorScheme.surface.withValues(alpha: 0.7),
              child: const Center(child: LoadingIndicator(expanded: false)),
            ),
          ),
      ],
    );
  }

  void resetForViewChange() {
    setState(() {
      _isInitialized = false;
    });
    _initializeData();
  }

  ({Uint8List bytes, String filename}) buildExportCsv() {
    final homeworks = _dataSource.homeworksInSortOrder;
    final courses = widget.dataSource.courses ?? [];
    final categoriesMap = widget.dataSource.categoriesMap ?? {};
    final userSettings = widget.dataSource.userSettings;
    final coursesById = <int, CourseModel>{for (final c in courses) c.id: c};

    final resourcesMap = widget.dataSource.resourcesMap ?? {};
    final hasResources = homeworks.any(
      (h) => h.resources.any((r) => resourcesMap.containsKey(r.id)),
    );

    final buffer = StringBuffer();
    buffer.writeln(_csvRow([
      AppLocalizations.of(context).todosCompletedColumn, AppLocalizations.of(context).todosTitleColumn, AppLocalizations.of(context).todosDueColumn, AppLocalizations.of(context).todosClassColumn, AppLocalizations.of(context).todosCategoryColumn, AppLocalizations.of(context).todosPriorityColumn, AppLocalizations.of(context).todosGradeColumn,
      if (hasResources) AppLocalizations.of(context).todosResourcesColumn,
    ]));

    for (final homework in homeworks) {
      final isCompleted = widget.dataSource.isHomeworkCompleted(homework);
      final course = coursesById[homework.course.id];
      final category = categoriesMap[homework.category.id];
      final localDate = HeliumDateTime.toLocal(
        homework.start,
        userSettings.timeZone,
      );
      final dateText = homework.allDay
          ? HeliumDateTime.formatDateForTodos(localDate)
          : HeliumDateTime.formatDateAndTimeForTodos(localDate);
      final gradeValue = GradeHelper.parseGrade(homework.currentGrade);

      buffer.writeln(_csvRow([
        isCompleted ? AppLocalizations.of(context).todosCsvYes : AppLocalizations.of(context).todosCsvNo,
        homework.title,
        dateText,
        course?.title ?? '',
        category?.displayTitle ?? '',
        homework.priority > 0 ? (homework.priority / 10).round().toString() : '',
        isCompleted && gradeValue != null
            ? HeliumNumber.format(gradeValue, fractionDigits: 2)
            : '',
        if (hasResources)
          homework.resources
              .map((r) => resourcesMap[r.id]?.title ?? '')
              .where((t) => t.isNotEmpty)
              .join('; '),
      ]));
    }

    final date = HeliumDateTime.formatDateForApi(DateTime.now());

    return (
      bytes: Uint8List.fromList(utf8.encode(buffer.toString())),
      filename: LocaleNotifier().localizations.todosCsvFilename(date),
    );
  }

  static String _csvRow(List<String> fields) =>
      fields.map(_csvField).join(',');

  static String _csvField(String value) {
    if (value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }

  void goToToday({bool isInitialLoad = false}) {
    final homeworks = widget.dataSource.filteredHomeworks;
    _log.info(
      "Jump to today's Todos page, calculating with ${homeworks.length} items and $_itemsPerPage items per page",
    );
    _hasInitializedNavigation = true;

    _dataSource.sortedColumns.clear();
    _dataSource.sortedColumns.add(
      const SortColumnDetails(
        name: 'due',
        sortDirection: DataGridSortDirection.ascending,
      ),
    );

    final sorted = List<HomeworkModel>.from(homeworks);
    sorted.sort((a, b) => a.start.compareTo(b.start));

    if (sorted.isEmpty) {
      _currentPage = 1;
      _log.fine('No items, setting page to 1');
      _syncPagerAndRefresh(markInitialized: isInitialLoad);
      return;
    }

    final targetIndex = PlannerHelper.firstIndexDueOnOrAfter(
      sorted,
      DateTime.now(),
      widget.dataSource.userSettings.timeZone,
    );

    final effectiveItemsPerPage =
        _itemsPerPage == -1 ? sorted.length : _itemsPerPage;

    if (targetIndex == -1) {
      _currentPage = (sorted.length / effectiveItemsPerPage).ceil();
      _log.fine('No future items, showing last page: $_currentPage');
    } else {
      _currentPage = (targetIndex / effectiveItemsPerPage).floor() + 1;
      _log.fine(
        'Found item at index $targetIndex, navigating to page $_currentPage',
      );
    }

    _syncPagerAndRefresh(markInitialized: isInitialLoad);
  }

  List<GridColumn> _buildColumns(bool isMobile, bool showActions) {
    final isSlimMobile = Responsive.isSlimMobile(context);
    final columns = <GridColumn>[];

    if (!Responsive.isNarrowMobile(context)) {
      columns.add(GridColumn(
        columnName: 'completed',
        label: _buildHeaderCell(TodosColumn.completed),
        width: TodosColumn.completed.widthForLayout(isMobile: isMobile)!,
      ));
    }

    columns.add(GridColumn(
      columnName: 'title',
      label: _buildHeaderCell(TodosColumn.title),
      minimumWidth: TodosColumn.title.widthForLayout(isMobile: isMobile)!,
    ));

    columns.add(GridColumn(
      columnName: 'due',
      label: _buildHeaderCell(TodosColumn.due),
      width: LocaleNotifier().uses24HourClock
          ? (isSlimMobile ? 104 : isMobile ? 136 : 146)
          : TodosColumn.due.widthForLayout(
              isMobile: isMobile,
              isSlimMobile: isSlimMobile,
            )!,
    ));

    if (_shouldShowColumn(TodosColumn.className)) {
      columns.add(GridColumn(
        columnName: 'className',
        label: _buildHeaderCell(TodosColumn.className),
        minimumWidth: TodosColumn.className.widthForLayout(isMobile: isMobile)!,
      ));
    }

    if (_shouldShowColumn(TodosColumn.category)) {
      columns.add(GridColumn(
        columnName: 'category',
        label: _buildHeaderCell(TodosColumn.category),
        minimumWidth: TodosColumn.category.widthForLayout(isMobile: isMobile)!,
      ));
    }

    if (_shouldShowColumn(TodosColumn.priority)) {
      columns.add(GridColumn(
        columnName: 'priority',
        label: _buildHeaderCell(TodosColumn.priority),
        width: TodosColumn.priority.widthForLayout(isMobile: isMobile)!,
      ));
    }

    columns.add(GridColumn(
      columnName: 'grade',
      label: _buildHeaderCell(TodosColumn.grade),
      width: TodosColumn.grade.widthForLayout(isMobile: isMobile)!,
    ));

    if (_shouldShowColumn(TodosColumn.meta)) {
      columns.add(GridColumn(
        columnName: 'meta',
        label: const SizedBox.shrink(),
        width: TodosColumn.meta.widthForLayout(isMobile: isMobile)!,
        allowSorting: false,
      ));
    }

    if (showActions) {
      columns.add(GridColumn(
        columnName: 'actions',
        label: const SizedBox.shrink(),
        width: 140,
        allowSorting: false,
      ));
    }

    return columns;
  }

  static String _columnName(GridColumn column) => column.columnName;

  Widget _buildHeaderCell(TodosColumn column) {
    if (column.isCheckbox) {
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          padding: EdgeInsets.only(
            left: (Responsive.isMobile(context) && PlatformBehavior.usesTouchTargets
                    ? AppConstants.tableCellInset
                    : 12) -
                _headerCheckboxGlyphInset,
          ),
          alignment: Alignment.centerLeft,
          child: Icon(
            Icons.check_box_outline_blank,
            size: _headerCheckboxIconSize,
            semanticLabel: AppLocalizations.of(context).todosCompletedColumn,
            color: context.colorScheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
      );
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppConstants.tableCellInset),
        alignment: Alignment.centerLeft,
        child: HeliumText(
          column.label,
          style: AppStyles.standardBodyText(context).copyWith(
            color: context.colorScheme.onSurface,
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final hasAssignments = widget.dataSource.allHomeworks.isNotEmpty;

    if (!hasAssignments) {
      return EmptyCard(
        expanded: false,
        icon: Icons.assignment_outlined,
        title: AppLocalizations.of(context).todosEmptyTitle,
        message: AppLocalizations.of(context).commonAddToGetStartedMessage,
      );
    }

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            AppConstants.assignmentIcon,
            size: 48,
            color: context.colorScheme.onSurface.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 16),
          Text(
            AppLocalizations.of(context).todosNoMatchesMessage,
            style: AppStyles.standardBodyTextLight(context).copyWith(
              color: context.colorScheme.onSurface.withValues(alpha: AppStyles.mutedTextAlpha),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGridSection(
    BuildContext context,
    Color headerColor,
    List<GridColumn> columns,
    bool isCompact,
    bool isTouchDevice,
    bool isCapturing,
    int totalItems,
  ) {
    final grid = Container(
      key: gridKey,
      child: SfDataGridTheme(
        data: SfDataGridThemeData(
          sortIconColor: context.colorScheme.primary,
          headerColor: headerColor,
        ),
        child: SfDataGrid(
          key: ValueKey(
            'todos_grid_${columns.map(_columnName).join(',')}_${isCompact}_$isCapturing',
          ),
          columnSizer: columnSizer,
        source: _dataSource,
        controller: gridController,
        columnWidthMode: ColumnWidthMode.fill,
        headerRowHeight: 40,
        rowHeight: 50,
        shrinkWrapRows: isCapturing,
        gridLinesVisibility: GridLinesVisibility.none,
        headerGridLinesVisibility: GridLinesVisibility.none,
        selectionMode: (isTouchDevice || isCompact)
            ? SelectionMode.single
            : SelectionMode.none,
        horizontalScrollPhysics: const NeverScrollableScrollPhysics(),
        navigationMode: GridNavigationMode.row,
        allowSorting: true,
        allowMultiColumnSorting: !isTouchDevice,
        showSortNumbers: !isTouchDevice,
        sortingGestureType: SortingGestureType.tap,
        allowSwiping: isTouchDevice,
        swipeMaxOffset: 80,
        onSwipeStart: (details) =>
            details.swipeDirection == DataGridRowSwipeDirection.endToStart,
        endSwipeActionsBuilder: (context, row, rowIndex) {
          final homework = _dataSource.getHomeworkFromRow(row);
          return Semantics(
            label: MaterialLocalizations.of(context).deleteButtonTooltip,
            button: true,
            child: GestureDetector(
              onTap: () => unawaited(
                onSwipeDeleteTapped(
                  context,
                  _dataSource,
                  () async =>
                      homework != null &&
                      PlannerHelper.shouldShowDeleteButton(homework) &&
                      await widget.onDelete(context, homework),
                ),
              ),
              child: Container(
                color: context.colorScheme.error,
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 24),
                child: Icon(Icons.delete_outline, color: context.colorScheme.onError),
              ),
            ),
          );
        },
        onSelectionChanged: (addedRows, removedRows) {
          if (addedRows.isNotEmpty) {
            final homework = _dataSource.getHomeworkFromRow(addedRows.first);
            if (homework != null) {
              widget.onTap(homework);
              gridController.selectedRow = null;
            }
          }
        },
        columns: columns,
      ),
      ),
    );

    if (isCapturing) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          grid,
          if (_isInitialized && totalItems == 0)
            SizedBox(height: 200, child: _buildEmptyState()),
        ],
      );
    }

    return Expanded(
      child: Stack(
        children: [
          grid,
          if (_isInitialized && totalItems == 0)
            Positioned(
              top: 40,
              left: 0,
              right: 0,
              bottom: 0,
              child: _buildEmptyState(),
            ),
        ],
      ),
    );
  }

  void _onDataSourceChanged() {
    if (!mounted) return;

    _dataSource.update(
      homeworks: widget.dataSource.filteredHomeworks,
      context: context,
      dataSource: widget.dataSource,
      onTap: widget.onTap,
      onToggleCompleted: widget.onToggleCompleted,
    );

    _dataSource.updatePagination(
      currentPage: _currentPage,
      itemsPerPage: _itemsPerPage,
    );

    // Defer setState because _onDataSourceChanged is a listener callback that
    // may fire while the data source is still notifying; calling setState
    // synchronously would schedule a rebuild inside an ongoing rebuild
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  TodosDataSource _buildDataSource() {
    return TodosDataSource(
      homeworks: [],
      context: context,
      dataSource: widget.dataSource,
      onTap: widget.onTap,
      onToggleCompleted: widget.onToggleCompleted,
    );
  }

  Future<void> _initializeData() async {
    if (_isInitializing || widget.dataSource.courses == null) return;
    _isInitializing = true;
    try {
      await _expandDataWindowForAllCourses();
      if (!mounted) return;
      if (!_hasInitializedNavigation) {
        goToToday(isInitialLoad: true);
      } else {
        setState(() {
          _isInitialized = true;
        });
      }
    } finally {
      _isInitializing = false;
    }
  }

  Future<void> _expandDataWindowForAllCourses() async {
    final dataSource = widget.dataSource;
    final courseGroups =
        dataSource.courseGroupsById?.values.toList() ?? [];

    if (courseGroups.isEmpty) {
      _log.fine('No course groups, skipping data window expansion');
      return;
    }

    final window = PlannerHelper.courseGroupDateWindow(courseGroups);
    if (window != null) {
      _log.info(
        'Date window from ${courseGroups.length} course groups: ${window.from} to ${window.to}',
      );
      await dataSource.handleLoadMore(window.from, window.to);
    }
  }

  void _syncPagerAndRefresh({bool markInitialized = false}) {
    _dataSource.update(
      homeworks: widget.dataSource.filteredHomeworks,
      context: context,
      dataSource: widget.dataSource,
      onTap: widget.onTap,
      onToggleCompleted: widget.onToggleCompleted,
    );
    _dataSource.updatePagination(
      currentPage: _currentPage,
      itemsPerPage: _itemsPerPage,
    );

    setState(() {
      if (markInitialized) {
        _isInitialized = true;
      }
    });
  }

  bool _shouldShowColumn(TodosColumn column) {
    if (column.minViewportWidth == null) return true;
    return MediaQuery.of(context).size.width >= column.minViewportWidth!;
  }

}

/// DataGridSource that wraps PlannerItemDataSource for SfDataGrid.
class TodosDataSource extends BaseDataGridSource {
  Set<String> visibleColumnNames = const {};

  List<HomeworkModel> _homeworks;
  BuildContext _context;
  PlannerItemDataSource _dataSource;
  Function(HomeworkModel) _onTap;
  Function(HomeworkModel, bool) _onToggleCompleted;

  TodosDataSource({
    required List<HomeworkModel> homeworks,
    required BuildContext context,
    required PlannerItemDataSource dataSource,
    required Function(HomeworkModel) onTap,
    required Function(HomeworkModel, bool) onToggleCompleted,
  })  : _homeworks = homeworks,
        _context = context,
        _dataSource = dataSource,
        _onTap = onTap,
        _onToggleCompleted = onToggleCompleted {
    sortedColumns.add(
      const SortColumnDetails(
        name: 'due',
        sortDirection: DataGridSortDirection.ascending,
      ),
    );
    _rebuildRows();
  }

  @override
  void sortDataGridRows(List<DataGridRow> rows) {
    super.sortDataGridRows(rows);
    if (sortedColumns.firstOrNull?.name != 'category') return;
    final uncategorized = rows.where(_isUncategorized).toList();
    rows.removeWhere(_isUncategorized);
    rows.addAll(uncategorized);
  }

  @override
  DataGridRowAdapter? buildRow(DataGridRow row) {
    try {
      final homework = getHomeworkFromRow(row);
      if (homework == null) return null;

      final courseColor = row
          .getCells()
          .firstWhere((c) => c.columnName == '_courseColor')
          .value as Color;
      final categoryColor = row
          .getCells()
          .firstWhere((c) => c.columnName == '_categoryColor',
              orElse: () => const DataGridCell<Color?>(
                  columnName: '_categoryColor', value: null))
          .value as Color?;

      final userSettings = _dataSource.userSettings;
      final isCompleted = _dataSource.isHomeworkCompleted(homework);

      final rowColor = userSettings.colorByCategory && categoryColor != null
          ? categoryColor
          : courseColor;

      final isTouchDevice = PlatformBehavior.usesTouchInteractions;
      final isCompact = Responsive.isCompact(_context);
      final rowCursor =
          (isTouchDevice || isCompact) ? SystemMouseCursors.click : MouseCursor.defer;

      final displayCells = _getDisplayCells(row);

      return DataGridRowAdapter(
        color: BadgeColors.background(_context, rowColor),
        cells: displayCells.map((cell) {
          return MouseRegion(
            cursor: rowCursor,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: _context.colorScheme.outline.withValues(alpha: 0.1),
                  ),
                ),
              ),
              child: _buildCell(cell, homework, isCompleted),
            ),
          );
        }).toList(),
      );
    } catch (e, st) {
      ErrorHelpers.logAndReport('Failed to render todo row', e, st);
      return null;
    }
  }

  void update({
    required List<HomeworkModel> homeworks,
    required BuildContext context,
    required PlannerItemDataSource dataSource,
    required Function(HomeworkModel) onTap,
    required Function(HomeworkModel, bool) onToggleCompleted,
  }) {
    _homeworks = homeworks;
    _context = context;
    _dataSource = dataSource;
    _onTap = onTap;
    _onToggleCompleted = onToggleCompleted;
    _rebuildRows();
    notifyListeners();
  }

  List<HomeworkModel> get homeworksInSortOrder => [
    for (final row in dataGridRows) ?getHomeworkFromRow(row),
  ];

  HomeworkModel? getHomeworkFromRow(DataGridRow row) {
    final index = row
        .getCells()
        .firstWhere((c) => c.columnName == '_homeworkIndex')
        .value as int;
    return _homeworks.elementAtOrNull(index);
  }

  static bool _isUncategorized(DataGridRow row) =>
      row.getCells().firstWhere((c) => c.columnName == '_categoryUncategorized').value == true;

  void _rebuildRows() {
    final courses = _dataSource.courses ?? [];
    final categoriesMap = _dataSource.categoriesMap ?? {};

    final rows = <DataGridRow>[];
    for (final (index, homework) in _homeworks.indexed) {
      try {
        final course = courses.firstWhere(
          (c) => c.id == homework.course.id,
          orElse: () => courses.isNotEmpty ? courses.first : _fallbackCourse(),
        );
        final category = categoriesMap[homework.category.id];

        final isCompleted = _dataSource.isHomeworkCompleted(homework);

        final parsedGrade = GradeHelper.parseGrade(homework.currentGrade);
        final double gradeSortValue;
        if (!isCompleted) {
          gradeSortValue = -2.0;
        } else if (parsedGrade == null) {
          gradeSortValue = -1.0;
        } else {
          gradeSortValue = parsedGrade / 100.0;
        }

        final courseTitle = course.title.toLowerCase();
        final categoryTitle = category?.displayTitle.toLowerCase() ?? '';

        rows.add(DataGridRow(cells: [
          DataGridCell<int>(columnName: 'completed', value: isCompleted ? 1 : 0),
          DataGridCell<String>(columnName: 'title', value: homework.title.toLowerCase()),
          DataGridCell<DateTime>(columnName: 'due', value: homework.start),
          DataGridCell<String>(columnName: 'className', value: courseTitle),
          DataGridCell<String>(columnName: 'category', value: categoryTitle),
          DataGridCell<int>(columnName: 'priority', value: homework.priority),
          DataGridCell<double>(columnName: 'grade', value: gradeSortValue),
          DataGridCell<int>(
            columnName: 'meta',
            value: _dataSource.visibleResourcesFor(homework).length +
                homework.attachments.length +
                (homework.notes.isNotEmpty ? 1 : 0),
          ),
          DataGridCell<int>(columnName: 'actions', value: homework.id),
          DataGridCell<int>(columnName: '_homeworkIndex', value: index),
          DataGridCell<int>(columnName: '_courseId', value: course.id),
          DataGridCell<Color>(columnName: '_courseColor', value: course.color),
          DataGridCell<int?>(columnName: '_categoryId', value: category?.id),
          DataGridCell<Color?>(columnName: '_categoryColor', value: category?.color),
          DataGridCell<bool>(columnName: '_categoryUncategorized', value: category?.isUncategorized ?? false),
        ]));
      } catch (e, st) {
        ErrorHelpers.logAndReport(
          'Failed to build row for homework ${homework.id}',
          e,
          st,
        );
      }
    }
    dataGridRows = rows;

    sortDataGridRows(dataGridRows);
  }

  CourseModel _fallbackCourse() {
    return CourseModel(
      shareToken: '',
      shareEnabled: false,
      id: 0,
      title: LocaleNotifier().localizations.todosUnknownClassLabel,
      color: FallbackConstants.fallbackColor,
      room: '',
      website: null,
      isOnline: false,
      startDate: DateTime.now(),
      endDate: DateTime.now(),
      teacherName: '',
      teacherEmail: '',
      credits: 0,
      courseGroup: 0,
      currentGrade: null,
      schedules: const [],
      exceptions: const [],
    );
  }

  List<DataGridCell> _getDisplayCells(DataGridRow row) {
    return row.getCells().where(_isVisibleCell).toList();
  }

  bool _isVisibleCell(DataGridCell cell) =>
      visibleColumnNames.contains(cell.columnName);

  Widget _buildCell(
    DataGridCell cell,
    HomeworkModel homework,
    bool isCompleted,
  ) {
    final userSettings = _dataSource.userSettings;
    final courses = _dataSource.courses ?? [];
    final categoriesMap = _dataSource.categoriesMap ?? {};
    final isTouchDevice = PlatformBehavior.usesTouchInteractions;
    final isCompact = Responsive.isCompact(_context);
    final isSelectable = !isTouchDevice && !isCompact;

    switch (cell.columnName) {
      case 'completed':
        return _buildCheckboxCell(homework, isCompleted);

      case 'title':
        return _buildTitleCell(homework.title, isCompleted, isSelectable);

      case 'due':
        return _buildDueCell(homework, userSettings, isSelectable);

      case 'className':
        final course = courses.firstWhere(
          (c) => c.id == homework.course.id,
          orElse: () => courses.isNotEmpty ? courses.first : _fallbackCourse(),
        );
        return _buildClassCell(course);

      case 'category':
        final category = categoriesMap[homework.category.id];
        return _buildCategoryCell(category);

      case 'priority':
        return _buildPriorityCell(homework.priority);

      case 'grade':
        return _buildGradeCell(homework, userSettings, isCompleted);

      case 'meta':
        return _buildMetaCell(homework, userSettings);

      case 'actions':
        final course = courses.firstWhere(
          (c) => c.id == homework.course.id,
          orElse: () => courses.isNotEmpty ? courses.first : _fallbackCourse(),
        );
        return _buildActionsCell(homework, course);

      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildCheckboxCell(HomeworkModel homework, bool isCompleted) {
    final userSettings = _dataSource.userSettings;
    final categoriesMap = _dataSource.categoriesMap ?? {};
    final courses = _dataSource.courses ?? [];

    final category = categoriesMap[homework.category.id];
    final course = courses.firstWhere(
      (c) => c.id == homework.course.id,
      orElse: () => courses.isNotEmpty ? courses.first : _fallbackCourse(),
    );

    final checkColor = userSettings.colorByCategory && category != null
        ? category.color
        : course.color;

    final isTouch = PlatformBehavior.usesTouchTargets;
    final usesTableInset = Responsive.isMobile(_context) && isTouch;
    final targetSize = isTouch ? kMinInteractiveDimension : kMinInteractiveDimension - 16;
    final squareInset = usesTableInset ? AppConstants.tableCellInset : 12;
    final shift = squareInset - (targetSize - Checkbox.width) / 2;
    final checkbox = OverflowBox(
      alignment: Alignment.centerLeft,
      minWidth: 0,
      maxWidth: targetSize,
      minHeight: 0,
      maxHeight: targetSize,
      child: Transform.translate(
        offset: Offset(shift, 0),
        child: Checkbox(
          value: isCompleted,
          onChanged: (_) => _toggleCompleted(homework),
          semanticLabel: LocaleNotifier().localizations.plannerCompleteItemLabel(homework.title),
          materialTapTargetSize: isTouch ? MaterialTapTargetSize.padded : MaterialTapTargetSize.shrinkWrap,
          visualDensity: isTouch ? VisualDensity.standard : VisualDensity.compact,
          activeColor: checkColor,
          side: BorderSide(color: checkColor, width: 2),
          splashRadius: usesTableInset ? null : 18,
        ),
      ),
    );
    if (!PlatformBehavior.usesTouchInteractions) return checkbox;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: () => _toggleCompleted(homework),
      child: checkbox,
    );
  }

  void _toggleCompleted(HomeworkModel homework) {
    final currentValue = _dataSource.isHomeworkCompleted(homework);
    _onToggleCompleted(homework, !currentValue);
  }

  Widget _buildTitleCell(String title, bool isCompleted, bool isSelectable) {
    final titleStyle = AppStyles.smallSecondaryText(_context).copyWith(
      decoration: isCompleted ? TextDecoration.lineThrough : TextDecoration.none,
      decorationColor: _context.colorScheme.onSurface,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppConstants.tableCellInset),
      alignment: Alignment.centerLeft,
      child: isSelectable
          ? SelectableText(title, style: titleStyle, maxLines: 1)
          : Text(
              title,
              style: titleStyle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
    );
  }

  Widget _buildDueCell(
    HomeworkModel homework,
    UserSettingsModel userSettings,
    bool isSelectable,
  ) {
    final showWeekday = !Responsive.isSlimMobile(_context);
    final dateText = homework.allDay
        ? HeliumDateTime.formatDateForTodos(
            HeliumDateTime.toLocal(homework.start, userSettings.timeZone),
            showWeekday: showWeekday,
          )
        : HeliumDateTime.formatDateAndTimeForTodos(
            HeliumDateTime.toLocal(homework.start, userSettings.timeZone),
            showWeekday: showWeekday,
          );
    final dateStyle = AppStyles.smallSecondaryText(_context);

    final Widget dateWidget = isSelectable
        ? SelectableText(dateText, style: dateStyle, maxLines: 1)
        : Text(
            dateText,
            style: dateStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );

    final hasReminders = homework.reminders.isNotEmpty;
    final cell = Container(
      padding: const EdgeInsets.symmetric(horizontal: AppConstants.tableCellInset),
      alignment: Alignment.centerLeft,
      child: hasReminders
          ? _ReminderBellStamp(
              text: dateText,
              style: dateStyle,
              ellipsize: !isSelectable,
              color: _context.colorScheme.primary.withValues(alpha: 0.9),
              child: dateWidget,
            )
          : dateWidget,
    );
    return hasReminders ? Tooltip(message: LocaleNotifier().localizations.todosHasRemindersTooltip, child: cell) : cell;
  }

  Widget _buildClassCell(CourseModel course) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.tableCellInset,
        vertical: 6,
      ),
      alignment: Alignment.centerLeft,
      child: CourseTitleLabel(
        title: course.title,
        color: course.color,
        compact: true,
      ),
    );
  }

  Widget _buildCategoryCell(CategoryModel? category) {
    if (category == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.tableCellInset,
        vertical: 6,
      ),
      alignment: Alignment.centerLeft,
      child: CategoryTitleLabel(
        title: category.displayTitle,
        color: category.color,
        compact: true,
      ),
    );
  }

  Widget _buildPriorityCell(int priority) {
    final clampedPriority = priority.clamp(1, 100);
    final priorityPercent = clampedPriority / 100;
    final priorityColor = HeliumColors.getColorForPriority(
      clampedPriority.toDouble(),
    );
    final priorityEdgeColor = HeliumColors.ensureContrast(
      priorityColor,
      background: _context.colorScheme.surface,
      target: _context.colorScheme.onSurface,
      minimumRatio: 3,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppConstants.tableCellInset),
      alignment: Alignment.centerLeft,
      child: Container(
        width: 100,
        height: 8,
        decoration: BoxDecoration(
          color: _context.colorScheme.outline.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(4),
        ),
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: priorityPercent,
          child: Container(
            decoration: BoxDecoration(
              color: priorityColor,
              border: Border.all(color: priorityEdgeColor),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGradeCell(HomeworkModel homework, UserSettingsModel userSettings, bool isCompleted) {
    if (!isCompleted) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppConstants.tableCellInset),
      alignment: Alignment.centerLeft,
      child: GradeLabel(
        grade: GradeHelper.gradeForDisplay(homework.currentGrade),
        userSettings: userSettings,
        compact: true,
      ),
    );
  }

  Widget _buildMetaCell(
    HomeworkModel homework,
    UserSettingsModel userSettings,
  ) {
    final pulledThroughCount =
        _dataSource.pulledThroughAttachmentCount(homework);
    final resources = _dataSource.visibleResourcesFor(homework);
    if (!PlannerItemMetaRow.hasAny(
      homework,
      pulledThroughAttachmentCount: pulledThroughCount,
      resourceCount: resources.length,
      includeReminders: false,
    )) {
      return const SizedBox.shrink();
    }
    final linkedNoteId = homework.notes.isNotEmpty
        ? homework.notes.first.id
        : null;
    const metaIconSize = 14.0;
    final hoverOverhang = (HoverTapTarget.extentOf(_context) - metaIconSize) / 2;
    return Container(
      padding: EdgeInsets.only(
        left: math.max(AppConstants.tableCellInset, hoverOverhang),
        right: AppConstants.tableCellInset,
      ),
      alignment: Alignment.centerLeft,
      child: PlannerItemMetaRow(
        plannerItem: homework,
        userSettings: userSettings,
        iconSize: metaIconSize,
        showReminders: false,
        pulledThroughAttachmentCount: pulledThroughCount,
        onOpenAttachments: (anchorContext) =>
            _openAttachments(homework, anchorContext),
        resources: resources,
        onOpenResources: (anchorContext) => showResourcesMenu(
          _context,
          anchorContext: anchorContext,
          resources: resources,
          userSettings: userSettings,
        ),
        countTextStyle: AppStyles.smallSecondaryTextLight(_context),
        onOpenInNotebook: linkedNoteId == null
            ? null
            : () => navigateAndClearStack(
                _context,
                '${AppRoute.notebookScreen}/$linkedNoteId',
              ),
      ),
    );
  }

  void _openAttachments(HomeworkModel homework, BuildContext anchorContext) {
    showAttachmentsMenu(
      _context,
      anchorContext: anchorContext,
      groups: _dataSource.attachmentGroupsFor(homework),
    );
  }

  Widget _buildActionsCell(HomeworkModel homework, CourseModel course) {
    final buttons = <Widget>[];

    if (course.teacherEmail.isNotEmpty) {
      buttons.add(
        HeliumIconButton(
          onPressed: () {
            UrlHelpers.launchMailUrl(course.teacherEmail);
          },
          label: LocaleNotifier().localizations.plannerEmailTeacherLabel,
          icon: Icons.email_outlined,
          color: _context.colorScheme.onSurface,
        ),
      );
    }

    if (course.website != null) {
      buttons.add(
        HeliumIconButton(
          onPressed: () {
            UrlHelpers.launchWebUrl(course.website.toString());
          },
          label: LocaleNotifier().localizations.plannerLaunchClassWebsiteLabel,
          icon: Icons.launch_outlined,
          color: _context.colorScheme.onSurface,
        ),
      );
    }

    if (PlannerHelper.shouldShowEditButtonForPlannerItem(_context, homework)) {
      buttons.add(
        HeliumIconButton(
          onPressed: () => _onTap(homework),
          icon: Icons.edit_outlined,
          showTooltip: false,
          label: LocaleNotifier().localizations.commonEditLabel,
          color: _context.colorScheme.onSurface,
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppConstants.tableCellInset),
      alignment: Alignment.centerRight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          for (int i = 0; i < buttons.length; i++) ...[
            buttons[i],
            if (i < buttons.length - 1) const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

/// Stamps a bell at 45 degrees off the top-right corner of a single line of
/// [text], measured from the laid-out glyphs so the bell sits the same way on
/// every row regardless of where that row's text ends. Takes no layout space.
class _ReminderBellStamp extends StatelessWidget {
  final String text;
  final TextStyle style;
  final bool ellipsize;
  final Color color;
  final Widget child;

  static const _bellSize = 10.0;
  static const _diagonalGap = 1.0;
  static const _poppinsCapHeightEm = 0.698;
  static const _bellInkInsetLeft = _bellSize * 4 / 24;
  static const _bellInkInsetBottom = _bellSize * 2 / 24;

  const _ReminderBellStamp({
    required this.text,
    required this.style,
    required this.ellipsize,
    required this.color,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _buildStamped);

  Widget _buildStamped(BuildContext context, BoxConstraints constraints) {
    final textScaler = MediaQuery.textScalerOf(context);
    final effectiveStyle = DefaultTextStyle.of(context).style.merge(style);
    final painter = TextPainter(
      text: TextSpan(text: text, style: effectiveStyle),
      textDirection: Directionality.of(context),
      textScaler: textScaler,
      maxLines: 1,
      ellipsis: ellipsize ? '\u2026' : null,
    );
    if (ellipsize) {
      painter.layout(maxWidth: constraints.maxWidth);
    } else {
      painter.layout();
    }
    final baseline = painter.computeLineMetrics().first.baseline;
    final renderedEnd = painter
        .getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: text.length))
        .fold(0.0, (end, box) => math.max(end, box.right));
    painter.dispose();

    final textEnd = math.min(renderedEnd, constraints.maxWidth);
    final capTop =
        baseline - textScaler.scale(effectiveStyle.fontSize!) * _poppinsCapHeightEm;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          left: textEnd + _diagonalGap - _bellInkInsetLeft,
          top: capTop - _diagonalGap - _bellSize + _bellInkInsetBottom,
          child: Icon(Icons.notifications_outlined, size: _bellSize, color: color),
        ),
      ],
    );
  }
}
