import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

final _log = Logger('core');

class SentryService {
  static final SentryService _instance = SentryService._internal();

  factory SentryService() => _instance;

  SentryService._internal();

  static const _nativeChannel = MethodChannel('com.heliumedu.heliumapp/native');

  static const _releaseVersion = String.fromEnvironment('RELEASE_VERSION');

  static const _dsn = String.fromEnvironment('SENTRY_DSN');

  static const _environmentOverride = String.fromEnvironment(
    'SENTRY_ENVIRONMENT',
  );

  static const _productionWebHost = 'app.heliumedu.com';

  /// Matches any HTTP 4xx (client error) status code in free text.
  static final _clientErrorStatusPattern = RegExp(r'\b4\d\d\b');

  /// Polled in the background; a failure here is invisible to the user.
  static const _backgroundEndpoints = [
    '/auth/token/refresh/',
    '/auth/user/pushtoken/',
  ];

  /// Matched as text because AOT and dart2js minify the DioException type name.
  static final _dioConnectivityFailurePattern = RegExp(
    r'dioexception \[(connection timeout|send timeout|receive timeout|connection error)\]',
  );

  int? _logicalScreenWidth;
  int? _logicalScreenHeight;

  @visibleForTesting
  static bool shouldFilterForTesting(SentryEvent event) {
    return _instance._shouldFilter(event);
  }

  bool get isEnabled =>
      !kDebugMode &&
      !kProfileMode &&
      _releaseVersion.isNotEmpty &&
      _dsn.isNotEmpty;

  /// The build's environment when it names one; otherwise the host serving the
  /// app decides it, so one web build serves every environment.
  static String _resolveEnvironment() {
    if (_environmentOverride.isNotEmpty) return _environmentOverride;
    if (kIsWeb && Uri.base.host != _productionWebHost) return 'ci';
    return 'prod';
  }

  /// Initializes Sentry, then runs [appRunner] under it.
  ///
  /// [appRunner] must be the app's only entry point — on web the SDK guards it
  /// with `runZonedGuarded`, which it can only install around a runner it owns —
  /// and is responsible for initializing the Flutter binding.
  Future<void> run(AppRunner appRunner) async {
    if (!isEnabled) {
      await appRunner();
      return;
    }

    // The test farm channel needs a binding. Web doesn't, and initializing
    // there would take the zone from the SDK.
    if (!kIsWeb) {
      WidgetsFlutterBinding.ensureInitialized();
    }

    // Skip Sentry entirely on Google Play pre-launch test farm devices.
    // Native crashes bypass Dart-level filters (sent via captureEnvelope),
    // so we must prevent initialization at the source.
    if (await _isTestFarmDevice()) {
      _log.info('Skipping Sentry initialization (test farm device)');
      await appRunner();
      return;
    }

    await SentryFlutter.init(_configure, appRunner: appRunner);

    _log.info('Sentry initialized successfully');
  }

  /// Runs [body] under a Dart-only Sentry in a background engine, such as a widget's, which shares the process with
  /// the app's native SDK and so must not start it again.
  Future<void> runInBackground(Future<void> Function() body) async {
    if (!isEnabled) {
      await body();
      return;
    }

    await SentryFlutter.init((options) {
      _configure(options);
      options.autoInitializeNativeSdk = false;
    });
    try {
      await body();
    } finally {
      await Sentry.close();
    }
  }

  void _configure(SentryFlutterOptions options) {
    const dist = String.fromEnvironment('SENTRY_DIST');

    options.dsn = _dsn;

    options.release = _releaseVersion;
    options.environment = _resolveEnvironment();
    if (dist.isNotEmpty) {
      options.dist = dist;
    }

    options.sendDefaultPii = false;
    options.enableLogs = true;
    options.maxBreadcrumbs = 200;
    options.tracesSampleRate = 0.1;
    options.enableAutoPerformanceTracing = true;
    options.enableUserInteractionTracing = true;

    // Our API traffic all runs through Dio, whose integration already
    // captures 5xx. Native capture only adds third-party SDK noise (Firebase,
    // FCM) we don't control and can't act on, so turn it off.
    options.captureNativeFailedRequests = false;

    // ignoreErrors and beforeSend are both Dart-side filters, applied to the
    // deserialized SentryEvent. Three things never reach them: onerror events
    // whose exception.value deserializes to null (prevented at the source, see
    // _authRedirect in app_router.dart), on web everything the JavaScript SDK
    // captures through its own global handlers, and native iOS/Android events,
    // which the SDK delivers on a separate path (getsentry/sentry-dart#3241).
    // An error or unhandled rejection thrown outside Dart is reported without
    // passing through here, so the browser entry below only matches when the
    // same text also surfaces as a Dart error. Noise that never reaches Dart is
    // consolidated with a server-side fingerprint rule and archived in Sentry.
    options.ignoreErrors = [
      '(?i)(status code of|http status error \\[)4\\d\\d',
      '(?i)dioexception.*bad response.*4\\d\\d',
      '(?i)bad response.*4\\d\\d',
      '(?i)goexception.*4\\d\\d',
      '(?i)dioexception \\[(connection|send|receive) timeout\\]',
      '(?i)dioexception \\[connection error\\]',
      '(?i)(handshake|tls)exception',
      '(?i)database deleted by request of the user',
      // Browser-level, see above.
      '(?i)failed to fetch dynamically imported module',
    ];

    options.ignoreTransactions = [
      '(?i)/auth/token/refresh/',
      '(?i)/auth/user/pushtoken/',
    ];

    options.beforeSend = _beforeSend;
  }

  void setUser(String? userId) {
    if (!isEnabled || userId == null) return;
    try {
      Sentry.configureScope((scope) => scope.setUser(SentryUser(id: userId)));
    } catch (e) {
      _log.warning('Failed to set Sentry user context', e);
    }
  }

  void clearUser() {
    if (!isEnabled) return;
    try {
      Sentry.configureScope((scope) => scope.setUser(null));
    } catch (e) {
      _log.warning('Failed to clear Sentry user context', e);
    }
  }

  void setLogicalScreenSize(Size logicalSize) {
    if (!isEnabled) return;
    final width = logicalSize.width.round();
    final height = logicalSize.height.round();
    if (width == _logicalScreenWidth && height == _logicalScreenHeight) return;
    _logicalScreenWidth = width;
    _logicalScreenHeight = height;
    Sentry.configureScope(
      (scope) => scope.setAttributes({
        'screen.logical_width': SentryAttribute.int(width),
        'screen.logical_height': SentryAttribute.int(height),
      }),
    );
  }

  /// Check if running on a Google Play pre-launch test farm device.
  /// Only applicable on Android; returns false on other platforms.
  Future<bool> _isTestFarmDevice() async {
    if (kIsWeb || !Platform.isAndroid) {
      return false;
    }
    try {
      final result =
          await _nativeChannel.invokeMethod<bool>('isTestFarmDevice');
      return result ?? false;
    } on MissingPluginException {
      return false;
    } catch (e) {
      _log.warning('Failed to check test farm device status: $e');
      return false;
    }
  }

  /// [hint] is required by `BeforeSendCallback` but carries nothing we act on:
  /// the SDK only populates the well-known `TypeCheckHint` keys.
  SentryEvent? _beforeSend(SentryEvent event, Hint hint) =>
      _shouldFilter(event) ? null : event;

  bool _shouldFilter(SentryEvent event) {
    // Note: Emulator/test farm detection is handled natively on Android
    // (see HeliumApplication.kt). Sentry won't initialize on those devices.

    // Filter Apple internal/development devices (e.g., App Review infrastructure).
    // These have DEVELOPMENT kernels that regular users cannot access.
    final osContext = event.contexts.operatingSystem;
    if (osContext != null) {
      final kernelVersion = (osContext.kernelVersion ?? '').toLowerCase();
      if (kernelVersion.contains('development')) {
        _log.fine('Filtered event from Sentry (Apple development device)');
        return true;
      }
    }

    if (event.exceptions != null) {
      final backgroundEndpoint = _isBackgroundEndpoint(event.request?.url);
      for (final exception in event.exceptions!) {
        if (_shouldFilterSentryException(exception,
            backgroundEndpoint: backgroundEndpoint)) {
          _log.fine('Filtered event from Sentry (via SentryException)');
          return true;
        }
      }
    }

    if (_shouldFilterByText(event)) {
      _log.fine('Filtered event from Sentry (via text matching)');
      return true;
    }

    return false;
  }

  /// Check SentryException type and value
  bool _shouldFilterSentryException(SentryException exception,
      {bool backgroundEndpoint = false}) {
    final type = exception.type?.toLowerCase() ?? '';
    final value = exception.value?.toLowerCase() ?? '';
    final combined = '$type $value';

    // Browser storage writes that fail on a full disk or exhausted quota.
    if (_isDeviceStorageExhausted(combined)) {
      return true;
    }

    // GoException-wrapped redirects can carry a 4xx without HTTP keywords.
    if (type.contains('goexception') &&
        _containsClientErrorStatusCode(combined)) {
      return true;
    }

    if (_containsClientErrorStatusCode(combined) && _looksLikeHttpError(combined)) {
      return true;
    }

    if (combined.contains('failed host lookup')) {
      return true;
    }

    if (_isDioConnectivityFailure(combined)) {
      return true;
    }

    // Captive portals and intercepting proxies; real faults surface in infra monitoring.
    if (_isTlsFailure(combined)) {
      return true;
    }

    // Expected when device goes offline in background
    if (_looksLikeNetworkError(combined) &&
        (backgroundEndpoint || _isBackgroundEndpoint(combined))) {
      return true;
    }

    return false;
  }

  bool _shouldFilterByText(SentryEvent event) {
    final textParts = <String>[
      event.message?.formatted ?? '',
      if (event.exceptions != null)
        ...event.exceptions!.map((e) => '${e.type ?? ''} ${e.value ?? ''}'),
    ];
    final eventText = textParts.join(' ').toLowerCase();

    if (_containsClientErrorStatusCode(eventText) &&
        _looksLikeHttpError(eventText)) {
      return true;
    }

    return false;
  }

  bool _containsClientErrorStatusCode(String text) {
    return _clientErrorStatusPattern.hasMatch(text);
  }

  /// Check if text looks like an HTTP error
  bool _looksLikeHttpError(String text) {
    return text.contains('status') ||
        text.contains('response') ||
        text.contains('request') ||
        text.contains('http') ||
        text.contains('api') ||
        text.contains('dio') ||
        text.contains('unauthorized') ||
        text.contains('forbidden');
  }

  bool _isBackgroundEndpoint(String? text) {
    final value = text?.toLowerCase() ?? '';
    return _backgroundEndpoints.any(value.contains);
  }

  /// Matched on message text, which dart:io writes literally and neither compiler minifies.
  bool _isDeviceStorageExhausted(String text) {
    return text.contains('file_error_no_space') ||
        text.contains('quotaexceedederror') ||
        text.contains('no space left on device');
  }

  bool _isTlsFailure(String text) {
    return text.contains('handshakeexception') ||
        text.contains('tlsexception') ||
        text.contains('certificate_verify_failed');
  }

  bool _isDioConnectivityFailure(String text) {
    return _dioConnectivityFailurePattern.hasMatch(text);
  }

  /// Check if text looks like a network/connection error
  bool _looksLikeNetworkError(String text) {
    return text.contains('connection abort') ||
        text.contains('connection timeout') ||
        text.contains('connection error') ||
        text.contains('send timeout') ||
        text.contains('receive timeout') ||
        text.contains('connection refused') ||
        text.contains('connection reset') ||
        text.contains('connection closed') ||
        text.contains('read failed') ||
        text.contains('connection timed out') ||
        text.contains('socket') ||
        text.contains('network is unreachable') ||
        text.contains('no route to host') ||
        text.contains('host unreachable');
  }
}
