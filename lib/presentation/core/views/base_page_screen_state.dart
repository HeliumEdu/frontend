import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:heliumapp/config/app_router.dart';
import 'package:heliumapp/config/app_theme.dart';
import 'package:heliumapp/core/api_url.dart';
import 'package:heliumapp/core/dio_client.dart';
import 'package:heliumapp/core/helium_exception.dart';
import 'package:heliumapp/core/time_zone_database_service.dart';
import 'package:heliumapp/data/models/auth/user_settings_model.dart';
import 'package:heliumapp/l10n/app_localizations.dart';
import 'package:heliumapp/presentation/features/shared/bloc/info/info_bloc.dart';
import 'package:heliumapp/presentation/features/shared/bloc/core/base_event.dart';
import 'package:heliumapp/presentation/features/shared/bloc/notification_count/notification_count_bloc.dart';
import 'package:heliumapp/presentation/features/shared/bloc/notification_count/notification_count_event.dart';
import 'package:heliumapp/presentation/core/views/reload_scope.dart';
import 'package:heliumapp/presentation/features/auth/bloc/auth_bloc.dart';
import 'package:heliumapp/presentation/features/auth/bloc/auth_state.dart';
import 'package:heliumapp/presentation/features/shared/bloc/info/info_event.dart';
import 'package:heliumapp/presentation/features/shared/bloc/info/info_state.dart';
import 'package:heliumapp/presentation/navigation/shell/navigation_shell.dart';
import 'package:heliumapp/presentation/navigation/shell/navigation_shell_title_stub.dart'
    if (dart.library.js_interop) 'package:heliumapp/presentation/navigation/shell/navigation_shell_title_web.dart'
    as title_helper;
import 'package:heliumapp/presentation/ui/feedback/error_card.dart';
import 'package:heliumapp/presentation/ui/feedback/loading_indicator.dart';
import 'package:heliumapp/presentation/ui/layout/page_header.dart';
import 'package:heliumapp/utils/app_globals.dart';
import 'package:heliumapp/utils/platform_behavior.dart';
import 'package:heliumapp/utils/print_helpers.dart';
import 'package:heliumapp/utils/responsive_helpers.dart';
import 'package:heliumapp/utils/snack_bar_helpers.dart';
import 'package:logging/logging.dart';

export 'package:heliumapp/utils/snack_bar_helpers.dart' show SnackType;

final _log = Logger('presentation.views');

/// Provider to indicate that a screen is being displayed as a dialog.
class DialogModeProvider extends InheritedWidget {
  final double? width;
  final double? height;
  final bool isFullScreen;
  final GlobalKey<ScaffoldMessengerState>? scaffoldMessengerKey;

  const DialogModeProvider({
    super.key,
    required super.child,
    this.width,
    this.height,
    this.isFullScreen = false,
    this.scaffoldMessengerKey,
  });

  static DialogModeProvider? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<DialogModeProvider>();
  }

  static bool isDialogMode(BuildContext context) {
    return maybeOf(context) != null;
  }

  static bool isFullScreenMode(BuildContext context) {
    return maybeOf(context)?.isFullScreen ?? false;
  }

  @override
  bool updateShouldNotify(DialogModeProvider oldWidget) {
    return width != oldWidget.width ||
        height != oldWidget.height ||
        isFullScreen != oldWidget.isFullScreen;
  }
}

abstract class BasePageScreenState<T extends StatefulWidget> extends State<T> {
  final DioClient dioClient = DioClient();

  UserSettingsModel? _userSettings;
  bool settingsLoaded = false;

  String? settingsError;
  bool _sessionEnded = false;

  @protected
  String? screenError;

  // Default true so authenticated screens never flash unloaded content
  // between mount and the first BLoC fetch completing. Subclasses flip this
  // to false from their own BLoC listeners when their data is ready, since
  // user-settings loading and screen-data loading are independent and the
  // latter is what gates UI readiness.
  bool isLoading = true;

  bool _reloadRequested = false;
  bool _screenDataRequested = false;
  Timer? _deferredRefresh;
  bool isSubmitting = false;

  bool get isAuthenticatedScreen => true;

  /// Content only builds once settings have loaded; code that can run before
  /// then checks [settingsLoaded] first.
  UserSettingsModel get userSettings => _userSettings!;

  @protected
  set userSettings(UserSettingsModel settings) => _userSettings = settings;

  bool get enablePrint => false;

  bool get enablePrintFlexColumn => false;

  bool get printFitsOnePage => false;

  String get screenTitle => '';

  IconData? get icon => null;

  ScreenType get screenType => ScreenType.page;

  Function get cancelAction => () {
    if (!mounted) return;
    Navigator.of(context).pop();
  };

  IconData get cancelIcon => Icons.close;

  Function? get saveAction => null;

  VoidCallback? get actionButtonCallback => null;

  bool get showActionButton => false;

  List<BlocProvider>? get inheritableProviders => null;

  /// Optional buttons to render in the page header next to the cancel/back
  /// button. Override to add entity-level actions like Delete or Clone.
  List<Widget> get additionalHeaderButtons => const [];

  /// Optional buttons to render on the right side of the page header, before
  /// the save/check button. Override to add status indicators or secondary
  /// actions.
  List<Widget> get additionalRightHeaderButtons => const [];

  /// Whether the page's content sits in bordered containers; unboxed content
  /// sits further from the edge. Tab pages are boxed and dialogs are not.
  bool get isContentBoxed => !DialogModeProvider.isDialogMode(context);

  EdgeInsets get scaffoldInsets {
    final edge = isContentBoxed
        ? AppConstants.pageEdgeInset
        : AppConstants.unboxedContentInset;
    return EdgeInsets.fromLTRB(edge, AppConstants.contentTopInset, edge, 0);
  }

  @override
  @protected
  @mustCallSuper
  void initState() {
    super.initState();

    if (isAuthenticatedScreen) {
      dioClient.cacheService.addInactivityResumeListener(_onInactivityResume);
      dioClient.cacheService.addInPlaceRefreshListener(_refreshInPlace);
      loadSettings();
      if (context.read<InfoBloc>().state is InfoLoadFailed) {
        context.read<InfoBloc>().add(LoadInfoEvent());
      }
    } else {
      isLoading = false;
    }
  }

  @override
  @protected
  @mustCallSuper
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (!_screenDataRequested) {
      _screenDataRequested = true;
      loadScreenData(forceRefresh: false);
    }

    final notifier = InheritableProvidersScope.of(context);
    if (notifier != null) {
      // Defer provider registration because didChangeDependencies runs during
      // the build pipeline; mutating inherited state synchronously here would
      // cause descendant widgets to rebuild mid-frame
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;

        notifier.setProviders(inheritableProviders);
      });
    }

    // Register dependency so build() fires when isCurrent changes (push/pop)
    if (!NavigationShellProvider.of(context)) {
      ModalRoute.of(context);
    }
  }

  @override
  @protected
  @mustCallSuper
  void dispose() {
    dioClient.cacheService.removeInactivityResumeListener(_onInactivityResume);
    dioClient.cacheService.removeInPlaceRefreshListener(_refreshInPlace);
    _deferredRefresh?.cancel();
    super.dispose();
  }

  /// Returns the screen to how it looks when first opened, so one tap clears
  /// every failure rather than revealing the next.
  @protected
  void reloadPage() {
    // App-scoped, so a rebuild leaves its failure in place.
    context.read<InfoBloc>().add(LoadInfoEvent());
    context.read<NotificationCountBloc>().add(
      RefreshNotificationCountEvent(origin: EventOrigin.screen),
    );

    final scope = ReloadScope.maybeOf(context);
    if (scope != null) {
      scope.reload();
      return;
    }

    // Screens opened as dialogs sit outside a scope, so retry in place.
    setState(() => screenError = null);
    _reloadSettings();
    loadScreenData(forceRefresh: true);
  }

  /// Whether this screen's failure is already handled. Screens check it before
  /// an error snackbar so the same failure is not reported twice, and so an
  /// ending session reports nothing at all.
  bool get isShowingErrorCard {
    if (_sessionEnded || settingsError != null) return true;
    if (!mounted || !isAuthenticatedScreen) return false;
    return context.read<InfoBloc>().state is InfoLoadFailed;
  }

  /// Warms the time zone database here so a failure lands in [settingsError],
  /// whose error card unmounts screen content, remounting consumers on retry.
  @mustCallSuper
  Future<UserSettingsModel?> loadSettings() {
    final timeZoneDatabaseLoaded = TimeZoneDatabaseService().ensureLoaded();

    return dioClient
        .getSettings(rethrowErrors: true)
        .then((settings) async {
          final timeZoneDatabaseReady = await timeZoneDatabaseLoaded;
          if (!mounted) return settings;
          setState(() {
            _userSettings = settings;
            if (settings == null || !timeZoneDatabaseReady) {
              settingsLoaded = false;
              settingsError = HeliumException.unexpectedErrorMessage;
            } else {
              settingsLoaded = true;
              settingsError = null;
            }
            if (_reloadRequested) {
              _reloadRequested = false;
              isLoading = false;
            }
          });
          return settings;
        })
        .catchError((Object error) async {
          // A forced logout clears the tokens before the 401 surfaces.
          final loggedOut =
              error is UnauthorizedException &&
              !await dioClient.isAuthenticated();
          if (mounted) {
            setState(() {
              settingsLoaded = false;
              _sessionEnded = _sessionEnded || loggedOut;
              if (!_sessionEnded) {
                settingsError = error is HeliumException
                    ? error.displayMessage
                    : HeliumException.unexpectedErrorMessage;
              }
              if (_reloadRequested) {
                _reloadRequested = false;
                isLoading = false;
              }
            });
          }
          return null;
        });
  }

  /// Runs on mount, and with [forceRefresh] after a long absence, while the
  /// screen stays mounted. [background] refreshes without a loading state or an
  /// error screen, keeping what is shown until the new data arrives.
  @protected
  void loadScreenData({
    required bool forceRefresh,
    bool keepPlace = false,
    bool background = false,
  }) {}

  /// Whether an in-place refresh should wait, for an interaction it would
  /// disrupt.
  @protected
  bool get defersInPlaceRefresh => PrintableArea.capturing.value;

  @override
  Widget build(BuildContext context) {
    // postFrameCallback ensures the foreground route's title wins
    if (!NavigationShellProvider.of(context) && screenTitle.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (ModalRoute.of(context)?.isCurrent ?? false) {
          title_helper.setTitle('$screenTitle | ${AppConstants.appName}');
        }
      });
    }

    final listeners = [
      if (isAuthenticatedScreen)
        BlocListener<AuthBloc, AuthState>(
          listenWhen: (_, current) => current is AuthLoggedOut,
          listener: (_, _) => _sessionEnded = true,
        ),
      ...buildListeners(context),
    ];
    if (listeners.isNotEmpty) {
      return MultiBlocListener(
        listeners: listeners,
        child: buildScaffold(context),
      );
    } else {
      return buildScaffold(context);
    }
  }

  List<BlocListener<dynamic, dynamic>> buildListeners(BuildContext context) {
    return [];
  }

  Widget _buildUnauthenticatedColumn(BuildContext context) {
    return Column(
      children: [
        if (settingsError != null)
          ErrorCard(
            message: settingsError!,
            source: ApiUrl.authUserUrl,
            onReload: _reloadSettings,
          )
        else if (isLoading)
          const LoadingIndicator()
        else
          ..._buildContent(context),
      ],
    );
  }

  Widget buildScaffold(BuildContext context) {
    final bool hasNavigationShell = NavigationShellProvider.of(context);
    final bool isDialogMode = DialogModeProvider.isDialogMode(context);

    final Widget content = Padding(
      padding: scaffoldInsets,
      child: isAuthenticatedScreen
          ? BlocBuilder<InfoBloc, InfoState>(
              builder: (context, infoState) {
                final infoReady = infoState is InfoLoaded;
                final infoFailure =
                    infoState is InfoLoadFailed ? infoState : null;
                return Column(
                  children: [
                    if (settingsError != null || infoFailure != null)
                      ErrorCard(
                        message:
                            settingsError ??
                            infoFailure?.message ??
                            HeliumException.unexpectedErrorMessage,
                        source: _blockingErrorSource(
                          settingsFailed: settingsError != null,
                          infoFailed: infoFailure != null,
                        ),
                        onReload: reloadPage,
                      )
                    else if (isLoading || !settingsLoaded || !infoReady)
                      const LoadingIndicator()
                    else
                      ..._buildContent(context),
                  ],
                );
              },
            )
          : _buildUnauthenticatedColumn(context),
    );

    if (isDialogMode) {
      final isFullScreen = DialogModeProvider.isFullScreenMode(context);
      return Material(
        color: context.colorScheme.surface,
        borderRadius: BorderRadius.circular(isFullScreen ? 0 : 16),
        child: SafeArea(
          top: isFullScreen,
          bottom: false,
          left: isFullScreen,
          right: isFullScreen,
          child: Column(
            children: [
              buildPageHeader(),
              Expanded(child: content),
            ],
          ),
        ),
      );
    }

    if (hasNavigationShell) {
      return Stack(
        children: [
          content,
          if (showActionButton && actionButtonCallback != null)
            Positioned(
              right: 16,
              bottom: 12,
              child: BlocBuilder<InfoBloc, InfoState>(
                builder: (context, infoState) =>
                    settingsLoaded &&
                        screenError == null &&
                        infoState is! InfoLoadFailed
                    ? buildFloatingActionButton()
                    : const SizedBox.shrink(),
              ),
            ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.max,
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            buildPageHeader(),
            Expanded(child: content),
          ],
        ),
      ),
    );
  }

  Widget buildPageHeader() {
    return PageHeader(
      title: screenTitle,
      icon: icon,
      screenType: screenType,
      isDialog: DialogModeProvider.isDialogMode(context),
      isLoading: isSubmitting,
      cancelAction: cancelAction,
      saveAction: saveAction,
      cancelIcon: cancelIcon,
      inheritableProviders: inheritableProviders,
      additionalLeftButtons: additionalHeaderButtons,
      additionalRightButtons: additionalRightHeaderButtons,
    );
  }

  Widget buildHeaderArea(BuildContext context) {
    return const SizedBox.shrink();
  }

  Widget buildMainArea(BuildContext context);

  Widget buildFloatingActionButton() {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: context.colorScheme.primary.withValues(alpha: 0.4),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: FloatingActionButton.small(
        heroTag: null,
        shape: const CircleBorder(),
        onPressed: actionButtonCallback!,
        backgroundColor: context.colorScheme.primary,
        elevation: 0,
        child: Icon(
          Icons.add,
          color: context.colorScheme.onPrimary,
          size: Responsive.getIconSize(
            context,
            mobile: 20,
            tablet: 22,
            desktop: 24,
          ),
          semanticLabel: AppLocalizations.of(context).pageAddLabel,
        ),
      ),
    );
  }

  void showSnackBar(
    BuildContext context,
    String message, {
    int? seconds,
    SnackType type = SnackType.success,
    bool clearSnackBar = true,
    SnackBarAction? action,
    bool useRootMessenger = false,
  }) {
    if (!mounted) return;
    SnackBarHelper.show(
      context,
      message,
      seconds: seconds,
      type: type,
      clearSnackBar: clearSnackBar,
      action: action,
      useRootMessenger: useRootMessenger,
    );
  }

  String _blockingErrorSource({
    required bool settingsFailed,
    required bool infoFailed,
  }) {
    if (settingsFailed && infoFailed) return '${ApiUrl.authUserUrl}+${ApiUrl.infoUrl}';
    return settingsFailed ? ApiUrl.authUserUrl : ApiUrl.infoUrl;
  }

  void _reloadSettings() {
    setState(() {
      settingsError = null;
      isLoading = true;
      _reloadRequested = true;
    });
    loadSettings();
  }

  void _refreshInPlace() {
    _deferredRefresh?.cancel();
    if (!mounted) return;
    if (defersInPlaceRefresh) {
      _deferredRefresh = Timer(const Duration(seconds: 1), _refreshInPlace);
      return;
    }
    loadScreenData(forceRefresh: true, keepPlace: true, background: true);
  }

  Future<void> _onInactivityResume() async {
    loadScreenData(forceRefresh: true, background: true);
    final settings = await dioClient.getSettings();
    if (!mounted || settings == null) return;
    setState(() => userSettings = settings);
  }

  List<Widget> _buildContent(BuildContext context) {
    if (!enablePrint) {
      return [
        if (screenError == null) buildHeaderArea(context),
        buildMainArea(context),
      ];
    }
    final printTitle = screenTitle.isNotEmpty
        ? screenTitle
        : (NavigationShellProvider.currentLabel(context) ?? '');
    return [
      Expanded(
        child: PrintableArea(
          title: printTitle,
          source:
              '/${router.routerDelegate.currentConfiguration.uri.pathSegments.first}',
          flexColumn: enablePrintFlexColumn,
          fitsOnePage: printFitsOnePage,
          header: screenError != null
              ? (_) => const SizedBox.shrink()
              : buildHeaderArea,
          body: buildMainArea,
        ),
      ),
    ];
  }
}

/// Shows any widget using [BasePageScreenState] as a dialog.
Future<void> showScreenAsDialog(
    BuildContext context, {
      required Widget child,
      double width = 500,
      double? height,
      AlignmentGeometry alignment = Alignment.center,
      EdgeInsets insetPadding = const EdgeInsets.all(16),
      bool? barrierDismissible,
    }) {
  final dialogMessengerKey = GlobalKey<ScaffoldMessengerState>();
  final initialLocation = router.routerDelegate.currentConfiguration.uri
      .toString();

  final isFullScreen = insetPadding == EdgeInsets.zero;

  return showDialog(
    context: context,
    useSafeArea: !isFullScreen,
    barrierDismissible:
    barrierDismissible ?? PlatformBehavior.dismissesDialogOnBarrierTap,
    barrierColor: isFullScreen ? Colors.transparent : Colors.black54,
    builder: (dialogContext) {
      final mediaQuery = MediaQuery.of(dialogContext);
      final screenWidth = mediaQuery.size.width;
      final screenHeight = mediaQuery.size.height;
      final keyboardHeight = mediaQuery.viewInsets.bottom;
      // For full-screen dialogs, subtract keyboard height so content remains visible
      final effectiveHeight = height ??
          (isFullScreen ? screenHeight - keyboardHeight : screenHeight - 32);
      // Use screen width when infinity is passed (full-screen mobile dialogs)
      final effectiveWidth = width.isFinite ? width : screenWidth;

      final Widget dialogContent = DialogModeProvider(
        width: effectiveWidth,
        height: effectiveHeight,
        isFullScreen: isFullScreen,
        scaffoldMessengerKey: dialogMessengerKey,
        child: child,
      );

      return _DialogRouteListener(
        initialLocation: initialLocation,
        child: Dialog(
          alignment: alignment,
          insetPadding: insetPadding,
          backgroundColor: isFullScreen
              ? Theme.of(dialogContext).colorScheme.surface
              : null,
          elevation: isFullScreen ? 0 : null,
          shape: isFullScreen
              ? const RoundedRectangleBorder(borderRadius: BorderRadius.zero)
              : null,
          child: SizedBox(
            width: effectiveWidth,
            height: effectiveHeight,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(isFullScreen ? 0 : 16),
              // ScaffoldMessenger to ensure SnackBar is shown properly in dialogs
              child: ScaffoldMessenger(
                key: dialogMessengerKey,
                child: Scaffold(
                  backgroundColor: Colors.transparent,
                  body: dialogContent,
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Listens to router changes and closes the dialog when browser navigation
/// (back/forward) causes a route change. Can be eliminated if we transition
/// to go_router's dialog navigation in the future.
class _DialogRouteListener extends StatefulWidget {
  final String initialLocation;
  final Widget child;

  const _DialogRouteListener({
    required this.initialLocation,
    required this.child,
  });

  @override
  State<_DialogRouteListener> createState() => _DialogRouteListenerState();
}

class _DialogRouteListenerState extends State<_DialogRouteListener> {
  VoidCallback? _routeListener;
  late Uri _initialUri;

  @override
  void initState() {
    super.initState();
    _initialUri = Uri.parse(widget.initialLocation);
    _routeListener = _onRouteChanged;
    router.routerDelegate.addListener(_routeListener!);
  }

  @override
  void dispose() {
    if (_routeListener != null) {
      router.routerDelegate.removeListener(_routeListener!);
    }
    super.dispose();
  }

  void _onRouteChanged() {
    final currentUri = router.routerDelegate.currentConfiguration.uri;

    // If params were added after dialog opened, update our reference.
    // This handles the case where the dialog is shown before the URL is
    // updated with entity params (e.g., showScreenAsDialog called, then
    // router.replace adds ?id=123).
    if (currentUri.path == _initialUri.path &&
        _initialUri.queryParameters.isEmpty &&
        currentUri.queryParameters.isNotEmpty) {
      _initialUri = currentUri;
      return;
    }

    // Close on path change (e.g., navigated to different tab)
    if (currentUri.path != _initialUri.path && mounted) {
      _log.info(
        'Browser navigation detected, closing dialog: '
        '${widget.initialLocation} --> ${currentUri.toString()}',
      );
      _deferredPop();
      return;
    }

    // Close when query params are cleared (e.g., browser back from ?id=123 to /)
    // but not on param updates within the dialog (e.g., id=new  -->  id=123)
    if (_initialUri.queryParameters.isNotEmpty &&
        currentUri.queryParameters.isEmpty &&
        mounted) {
      _log.info(
        'Browser back detected (params cleared), closing dialog: '
        '${widget.initialLocation} --> ${currentUri.toString()}',
      );
      _deferredPop();
    }
  }

  void _deferredPop() {
    // Defer pop() to avoid calling it while Navigator is locked during
    // GoRouter's route change notification.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final nav = Navigator.of(context, rootNavigator: true);
      if (nav.canPop()) {
        nav.pop();
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
