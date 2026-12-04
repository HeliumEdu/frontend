import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:heliumapp/config/app_route.dart';
import 'package:heliumapp/config/app_router.dart';
import 'package:heliumapp/config/app_theme.dart';
import 'package:heliumapp/config/donation_config.dart';
import 'package:heliumapp/config/locale_notifier.dart';
import 'package:heliumapp/core/dio_client.dart';
import 'package:heliumapp/data/models/auth/request/update_settings_request_model.dart';
import 'package:heliumapp/l10n/app_localizations.dart';
import 'package:heliumapp/presentation/features/shared/bloc/core/base_event.dart';
import 'package:heliumapp/presentation/features/shared/bloc/info/info_bloc.dart';
import 'package:heliumapp/presentation/features/shared/bloc/info/info_event.dart';
import 'package:heliumapp/presentation/features/shared/bloc/info/info_state.dart';
import 'package:heliumapp/presentation/features/shared/bloc/notification_count/notification_count_bloc.dart';
import 'package:heliumapp/presentation/features/shared/bloc/notification_count/notification_count_event.dart';
import 'package:heliumapp/core/notification_reconciler.dart';
import 'package:heliumapp/core/whats_new_service.dart';
import 'package:heliumapp/presentation/core/dialogs/getting_started_dialog.dart';
import 'package:heliumapp/presentation/core/dialogs/whats_new_dialog.dart';
import 'package:heliumapp/presentation/features/auth/bloc/auth_bloc.dart';
import 'package:heliumapp/presentation/features/auth/bloc/auth_state.dart';
import 'package:heliumapp/presentation/features/courses/views/courses_screen.dart';
import 'package:heliumapp/presentation/features/grades/views/grades_screen.dart';
import 'package:heliumapp/presentation/features/notebook/views/notebook_screen.dart';
import 'package:heliumapp/presentation/features/planner/views/planner_screen.dart';
import 'package:heliumapp/presentation/features/resources/views/resources_screen.dart';
// Conditional import for web platform
import 'package:heliumapp/presentation/navigation/shell/navigation_shell_title_stub.dart'
    if (dart.library.js_interop) 'package:heliumapp/presentation/navigation/shell/navigation_shell_title_web.dart'
    as title_helper;
import 'package:heliumapp/presentation/ui/components/helium_text.dart';
import 'package:heliumapp/presentation/ui/components/settings_button.dart';
import 'package:heliumapp/presentation/ui/layout/page_header.dart';
import 'package:heliumapp/utils/app_assets.dart';
import 'package:heliumapp/utils/app_globals.dart';
import 'package:heliumapp/utils/app_style.dart';
import 'package:heliumapp/utils/deep_link_helpers.dart';
import 'package:heliumapp/utils/platform_behavior.dart';
import 'package:heliumapp/utils/print_service.dart';
import 'package:heliumapp/utils/responsive_helpers.dart';
import 'package:logging/logging.dart';
import 'package:heliumapp/utils/url_helpers.dart';

final _log = Logger('presentation.navigation');

const _navigationBarLabelMaxTextScale = 1.3;

/// Notifier for screens to share their inheritable providers with NavigationShell
class InheritableProvidersNotifier extends ChangeNotifier {
  List<BlocProvider>? _providers;

  List<BlocProvider>? get providers => _providers;

  void setProviders(List<BlocProvider>? providers) {
    _providers = providers;
    notifyListeners();
  }
}

/// InheritedWidget to share the InheritableProvidersNotifier with child screens
class InheritableProvidersScope extends InheritedWidget {
  final InheritableProvidersNotifier notifier;

  const InheritableProvidersScope({
    super.key,
    required this.notifier,
    required super.child,
  });

  static InheritableProvidersNotifier? of(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<InheritableProvidersScope>()
        ?.notifier;
  }

  @override
  bool updateShouldNotify(InheritableProvidersScope oldWidget) =>
      notifier != oldWidget.notifier;
}

/// InheritedWidget to tell child screens to hide their header
class NavigationShellProvider extends InheritedWidget {
  const NavigationShellProvider({
    super.key,
    required this.label,
    required super.child,
  });

  final String label;

  static bool of(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<NavigationShellProvider>() !=
        null;
  }

  static String? currentLabel(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<NavigationShellProvider>()
        ?.label;
  }

  @override
  bool updateShouldNotify(NavigationShellProvider oldWidget) =>
      label != oldWidget.label;
}

/// Exposes the live [StatefulNavigationShell] so descendants can compute the
/// current branch's root path (e.g. `/notebook`) on demand.
///
/// `router.routerDelegate.currentConfiguration.uri.path` is unreliable for
/// this — `StatefulShellRoute.indexedStack` does not always reflect the
/// active branch's location in the router's top-level URI, so the URI-based
/// read can lag behind the actually-selected branch. `currentIndex` on the
/// shell is a live getter and always reflects the active branch.
class BranchPathScope extends InheritedWidget {
  const BranchPathScope({
    super.key,
    required this.navigationShell,
    required super.child,
  });

  final StatefulNavigationShell navigationShell;

  static String of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<BranchPathScope>();
    assert(
      scope != null,
      'BranchPathScope.of() called outside of NavigationShell',
    );
    if (scope == null) return AppRoute.plannerScreen;
    final index = scope.navigationShell.currentIndex;
    return NavigationPage.values[index].route;
  }

  @override
  bool updateShouldNotify(BranchPathScope oldWidget) =>
      navigationShell != oldWidget.navigationShell;
}

enum NavigationPage {
  planner(Icons.calendar_month, AppRoute.plannerScreen),
  notes(Icons.library_books, AppRoute.notebookScreen),
  courses(Icons.school, AppRoute.coursesScreen),
  resources(Icons.book, AppRoute.resourcesScreen),
  grades(Icons.bar_chart, AppRoute.gradesScreen, helpUrl: AppConstants.supportGradesDashboardUrl);

  final IconData icon;
  final String route;
  final String? helpUrl;

  const NavigationPage(this.icon, this.route, {this.helpUrl});

  String get navKeyName => 'nav_tab_$name';

  Widget buildScreen() {
    switch (this) {
      case NavigationPage.planner:
        return const PlannerScreen();
      case NavigationPage.notes:
        return const NotebookScreen();
      case NavigationPage.courses:
        return const CoursesScreen();
      case NavigationPage.resources:
        return const ResourcesScreen();
      case NavigationPage.grades:
        return const GradesScreen();
    }
  }

  String get label => switch (this) {
    planner => LocaleNotifier().localizations.navPlannerLabel,
    notes => LocaleNotifier().localizations.navNotebookLabel,
    courses => LocaleNotifier().localizations.navClassesLabel,
    resources => LocaleNotifier().localizations.navResourcesLabel,
    grades => LocaleNotifier().localizations.navGradesLabel,
  };

  String get tabLabel => switch (this) {
    grades => LocaleNotifier().localizations.navGradesTabLabel,
    _ => label,
  };
}

/// Shell widget for main tab navigation using go_router's StatefulShellRoute.
class NavigationShell extends StatefulWidget {
  final StatefulNavigationShell navigationShell;

  const NavigationShell({super.key, required this.navigationShell});

  @override
  State<NavigationShell> createState() => _NavigationShellState();
}

class _NavigationShellState extends State<NavigationShell> {
  final InheritableProvidersNotifier _inheritableProvidersNotifier =
      InheritableProvidersNotifier();
  bool _isShowingGettingStarted = false;
  bool _isLoggingOut = false;

  @override
  void initState() {
    super.initState();

    DioClient().cacheService.addInactivityResumeListener(_checkGettingStartedDialog);
    DioClient().cacheService.addInactivityResumeListener(_refreshInfo);
    DioClient().cacheService.addQuickResumeListener(_refreshNotificationCount);
    DioClient().cacheService.addQuickResumeListener(_retryFailedInfo);
    _checkDialogs();
    _refreshNotificationCount();
  }

  @override
  void dispose() {
    DioClient().cacheService.removeInactivityResumeListener(
      _checkGettingStartedDialog,
    );
    DioClient().cacheService.removeInactivityResumeListener(_refreshInfo);
    DioClient().cacheService.removeQuickResumeListener(
      _refreshNotificationCount,
    );
    DioClient().cacheService.removeQuickResumeListener(_retryFailedInfo);
    _inheritableProvidersNotifier.dispose();
    super.dispose();
  }

  void _refreshNotificationCount() {
    context.read<NotificationCountBloc>().add(
      RefreshNotificationCountEvent(origin: EventOrigin.screen),
    );
    unawaited(NotificationReconciler().reconcile());
  }

  void _refreshInfo() {
    if (context.read<InfoBloc>().state is InfoLoadFailed) return;
    context.read<InfoBloc>().add(LoadInfoEvent());
  }

  void _retryFailedInfo() {
    if (context.read<InfoBloc>().state is! InfoLoadFailed) return;
    context.read<InfoBloc>().add(RetryInfoEvent(restartBackoff: true));
  }

  void _print() {
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(PrintService().printCurrent());
  }

  @override
  Widget build(BuildContext context) {
    final currentPage = NavigationPage.values[widget.navigationShell.currentIndex];

    // Only update the browser title when the shell is the visible top route (no
    // overlay above it). Reads the shell's own ModalRoute rather than the router
    // URI, which goes stale after cross-branch navigation (flutter/flutter#146610).
    if (ModalRoute.isCurrentOf(context) ?? false) {
      _updateBrowserTitle(currentPage);
    }

    return BlocListener<AuthBloc, AuthState>(
      listener: (context, state) {
        if (state is AuthLoggedOut) {
          _isLoggingOut = true;
          // Pop any open dialogs before navigating to login
          Navigator.of(
            context,
            rootNavigator: true,
          ).popUntil((route) => route.isFirst);
          context.go(AppRoute.signinScreen);
        }
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final useNavigationRail = !Responsive.isMobile(context);

          return BranchPathScope(
            navigationShell: widget.navigationShell,
            child: Scaffold(
            body: Row(
              children: [
                if (useNavigationRail)
                  NavigationRail(
                    minWidth: 56,
                    selectedIndex: currentPage.index,
                    onDestinationSelected: (index) =>
                        _onDestinationSelected(context, index),
                    labelType: NavigationRailLabelType.all,
                    leading: _buildLeading(context),
                    destinations: NavigationPage.values
                        .map(
                          (page) => NavigationRailDestination(
                            icon: Icon(
                              page.icon,
                              color: context.colorScheme.primary,
                            ),
                            label: Text(
                              page.tabLabel,
                              key: Key(page.navKeyName),
                              style: AppStyles.smallSecondaryText(context),
                            ),
                          ),
                        )
                        .toList(),
                    trailing: _buildTrailing(context, constraints.maxHeight),
                    trailingAtBottom: true,
                  ),
                Expanded(
                  child: SafeArea(
                    bottom: false,
                    left: !useNavigationRail,
                    child: InheritableProvidersScope(
                      notifier: _inheritableProvidersNotifier,
                      child: Column(
                        children: [
                          ListenableBuilder(
                            listenable: _inheritableProvidersNotifier,
                            builder: (context, _) => PageHeader(
                              title: currentPage.label,
                              icon: currentPage.icon,
                              screenType: ScreenType.page,
                              inheritableProviders:
                                  _inheritableProvidersNotifier.providers,
                              helpUrl: currentPage.helpUrl,
                              onPrint: _print,
                            ),
                          ),
                          Expanded(
                            child: Semantics(
                              container: true,
                              child: NavigationShellProvider(
                                label: currentPage.label,
                                child: widget.navigationShell,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            bottomNavigationBar: useNavigationRail
                ? null
                : TooltipVisibility(
                    visible: false,
                    child: ListenableBuilder(
                      listenable: PaintingBinding.instance.systemFonts,
                      builder: (context, _) => NavigationBar(
                        height: 60,
                        selectedIndex: currentPage.index,
                        onDestinationSelected: (index) =>
                            _onDestinationSelected(context, index),
                        labelBehavior: Responsive.isNarrowMobile(context)
                            ? NavigationDestinationLabelBehavior.alwaysHide
                            : NavigationDestinationLabelBehavior.alwaysShow,
                        labelTextStyle: WidgetStateProperty.all(
                          _navigationBarLabelStyle(context, constraints.maxWidth),
                        ),
                        destinations: NavigationPage.values
                            .map(
                              (page) => NavigationDestination(
                                icon: Icon(
                                  page.icon,
                                  key: Key(page.navKeyName),
                                  color: context.colorScheme.primary,
                                ),
                                label: page.tabLabel,
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ),
            ),
          );
        },
      ),
    );
  }


  TextStyle _navigationBarLabelStyle(BuildContext context, double barWidth) {
    final style = AppStyles.smallSecondaryText(context);
    final textScaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: _navigationBarLabelMaxTextScale);
    final destinationWidth =
        (barWidth - MediaQuery.paddingOf(context).horizontal) / NavigationPage.values.length;
    final fontSize = NavigationPage.values
        .map(
          (page) => HeliumText.fit(
            text: page.tabLabel,
            style: style,
            textScaler: textScaler,
            maxWidth: destinationWidth,
          ).fontSize,
        )
        .reduce(math.min);
    return style.copyWith(fontSize: fontSize, overflow: TextOverflow.ellipsis);
  }

  bool get _destinationIsTopLevelPage {
    final destination = router.activeLocation.path;
    return NavigationPage.values.any((page) => page.route == destination);
  }

  Future<void> _checkGettingStartedDialog() async {
    if (_isShowingGettingStarted || !mounted || _isLoggingOut) return;

    try {
      final settings = await DioClient().getSettings();
      final gettingStartedDue = settings?.gettingStartedDue == true;

      if (!mounted || !gettingStartedDue || !_destinationIsTopLevelPage) return;
      await _showGettingStartedDialogSafely();
    } catch (e) {
      _log.warning('Failed to check getting started dialog state: ${e.runtimeType}');
    }
  }

  Future<void> _checkDialogs() async {
    var gettingStartedDue = false;
    var whatsNewDue = false;

    try {
      final settings = await DioClient().getSettings(forceRefresh: true);
      gettingStartedDue = settings?.gettingStartedDue == true;
      whatsNewDue = await WhatsNewService().shouldShowWhatsNew();
    } catch (e) {
      _log.warning('Failed to prepare startup dialogs: ${e.runtimeType}');
    }

    if (!mounted) return;

    // Defer dialog presentation to post-frame so the widget tree is stable
    // after the async settings fetch; showing a dialog mid-frame would crash
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Double-check we're still authenticated before showing dialogs
      if (!mounted || _isLoggingOut || !await DioClient().isAuthenticated()) {
        return;
      }

      if (!_destinationIsTopLevelPage) return;

      if (gettingStartedDue) {
        // Re-check from the server: the value captured above may be stale if
        // the app was backgrounded between the initial fetch and this callback.
        await _checkGettingStartedDialog();
        if (!mounted || _isLoggingOut) return;
      }

      if (whatsNewDue) {
        if (!await DioClient().isAuthenticated() ||
            !mounted ||
            !_destinationIsTopLevelPage) {
          return;
        }
        try {
          unawaited(WhatsNewService().markWhatsNewAsSeen());
          await showWhatsNewDialog(context);
        } catch (e) {
          _log.warning('Failed to show What\'s New dialog: ${e.runtimeType}');
        }
      }
    });
  }

  Future<void> _showGettingStartedDialogSafely() async {
    if (_isShowingGettingStarted || !mounted || _isLoggingOut) return;

    _isShowingGettingStarted = true;
    try {
      unawaited(_reportGettingStartedShown());
      await showGettingStartedDialog(context);
    } catch (e) {
      _log.warning('Failed to show getting started dialog: ${e.runtimeType}');
    } finally {
      _isShowingGettingStarted = false;
    }
  }

  Future<void> _reportGettingStartedShown() async {
    try {
      await DioClient().updateSettings(
        UpdateSettingsRequestModel(gettingStartedDue: false),
      );
    } catch (e) {
      _log.warning('Failed to report the getting started dialog as shown: ${e.runtimeType}');
    }
  }

  void _onDestinationSelected(BuildContext context, int index) {
    ScaffoldMessenger.of(context)
        .removeCurrentSnackBar(reason: SnackBarClosedReason.remove);
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  /// Updates the browser title directly via DOM when navigating within the
  /// shell. This avoids using a Title widget which would compete with pushed
  /// routes like Settings/Notifications for control of the browser title.
  void _updateBrowserTitle(NavigationPage page) {
    title_helper.setTitle('${page.label} | ${AppConstants.appName}');
  }

  Widget? _buildLeading(BuildContext context) {
    if (Responsive.isPhoneLandscape(context)) {
      return null;
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: Image.asset(AppAssets.iconImagePath, width: 32, height: 32),
      ),
    );
  }

  Widget? _buildTrailing(BuildContext context, double availableHeight) {
    final inheritableProviders = _inheritableProvidersNotifier.providers;
    final compactSettings = Responsive.isPhoneLandscape(context);
    final settingsButton =
        inheritableProviders != null && inheritableProviders.isNotEmpty
        ? MultiBlocProvider(
            providers: inheritableProviders,
            child: SettingsButton(compact: compactSettings),
          )
        : SettingsButton(compact: compactSettings);

    final bottomPadding = Responsive.isPhoneLandscape(context) ? 0.0 : 16.0;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomPadding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (PlatformBehavior.showsAppStoreLinks &&
              availableHeight > AppConstants.minHeightForTrailingNav) ...[
            _buildAppStoreButton(
              context: context,
              icon: Icons.apple,
              tooltip: AppLocalizations.of(context).navAppStoreTooltip,
              url: AppConstants.iosUrl,
            ),
            const SizedBox(height: 8),
            _buildAppStoreButton(
              context: context,
              icon: Icons.android,
              tooltip: AppLocalizations.of(context).navGooglePlayTooltip,
              url: AppConstants.androidUrl,
            ),
            const SizedBox(height: 4),
            const SizedBox(width: 32, child: Divider()),
            const SizedBox(height: 4),
          ],
          if (!PageHeader.showSettingsInHeader(context)) ...[
            if (!Responsive.isPhoneLandscape(context)) ...[
              if (showDonationLink) ...[
                _buildAppStoreButton(
                  context: context,
                  icon: Icons.volunteer_activism,
                  tooltip: AppLocalizations.of(context).navKeepHeliumFreeTooltip,
                  url: AppConstants.patreonUrl,
                ),
                const SizedBox(height: 4),
                const SizedBox(width: 40, child: Divider()),
                const SizedBox(height: 4),
              ],
            ],
            settingsButton,
          ],
        ],
      ),
    );
  }

  Widget _buildAppStoreButton({
    required BuildContext context,
    required IconData icon,
    required String tooltip,
    required String url,
  }) {
    return IconButton(
      onPressed: () => UrlHelpers.launchWebUrl(url),
      icon: Icon(icon, color: context.colorScheme.primary),
      tooltip: tooltip,
    );
  }
}

