import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:flutter/widgets.dart';
import 'package:heliumapp/core/day_change_service.dart';
import 'package:logging/logging.dart';

final _log = Logger('core');

/// Centralized cache service for HTTP requests.
///
/// Provides a TTL-based cache for GET requests using an in-memory store.
/// Automatically invalidates cache when returning from background after a
/// defined period.
class CacheService with WidgetsBindingObserver {
  late final CacheStore _store;
  late final CacheOptions _options;
  late final DioCacheInterceptor _cacheInterceptor;
  late final Interceptor _interceptor;
  late final Interceptor _loggingInterceptor;

  /// How long cached responses remain valid
  static const cacheTtl = Duration(minutes: 30);

  /// If app is backgrounded longer than this, cache is invalidated on resume
  static const inactivityThreshold = Duration(minutes: 10);

  static const inPlaceRefreshInterval = Duration(minutes: 1);

  final DateTime Function() _now;
  DateTime? _pausedAt;
  DateTime? _lastBackgroundedAt;
  bool _wasAway = false;
  late DateTime _lastRefreshAt;
  Future<void> Function()? onInactivityResume;
  final _inactivityResume = _ResumeListeners();
  final _inPlaceRefresh = _ResumeListeners();
  final _quickResume = _ResumeListeners();

  CacheService({@visibleForTesting DateTime Function()? now})
    : _now = now ?? DateTime.now {
    _lastRefreshAt = _now();
    _store = MemCacheStore();
    _options = CacheOptions(
      store: _store,
      policy: CachePolicy.forceCache,
      maxStale: cacheTtl,
      hitCacheOnNetworkFailure: true,
      keyBuilder: CacheOptions.defaultCacheKeyBuilder,
    );
    _cacheInterceptor = DioCacheInterceptor(options: _options);
    _interceptor = _createMethodFilteringInterceptor();
    _loggingInterceptor = _createLoggingInterceptor();
    _initLifecycleObserver();
  }

  void _initLifecycleObserver() {
    // Use addPostFrameCallback to ensure WidgetsBinding is ready
    WidgetsBinding.instance.addPostFrameCallback((_) {
      WidgetsBinding.instance.addObserver(this);
    });
  }

  /// Creates an interceptor that only caches GET requests.
  /// POST, PUT, DELETE, and PATCH bypass caching but invalidate the cache
  /// on successful responses.
  Interceptor _createMethodFilteringInterceptor() {
    return InterceptorsWrapper(
      onRequest: (options, handler) {
        if (options.method.toUpperCase() != 'GET') {
          // Skip caching for non-GET requests
          options.extra['@cache_options@'] =
              _options.copyWith(policy: CachePolicy.noCache);
        }
        _cacheInterceptor.onRequest(options, handler);
      },
      onResponse: (response, handler) {
        final method = response.requestOptions.method.toUpperCase();
        if (method == 'POST' || method == 'PUT' || method == 'DELETE' || method == 'PATCH') {
          // Invalidate cache after successful mutation
          invalidateAll();
        }
        _cacheInterceptor.onResponse(response, handler);
      },
      onError: (error, handler) {
        final method = error.requestOptions.method.toUpperCase();
        final statusCode = error.response?.statusCode ?? 0;
        if (method != 'GET' && statusCode >= 200 && statusCode < 300) {
          // The server applied the mutation even though its response failed
          invalidateAll();
        }
        _cacheInterceptor.onError(error, handler);
      },
    );
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _wasAway = true;
      _lastBackgroundedAt = _now();
      if (_pausedAt == null) {
        _pausedAt = _now();
        _log.fine('App hidden, recording timestamp for cache invalidation check');
      }
    } else if (state == AppLifecycleState.inactive) {
      _wasAway = true;
    } else if (state == AppLifecycleState.resumed && _wasAway) {
      DayChangeService().scheduleRefresh();
      final now = _now();
      final hiddenFor = _pausedAt == null ? null : now.difference(_pausedAt!);
      switch (_resumeRefreshFor(
        hiddenFor: hiddenFor,
        sinceLastRefresh: now.difference(_lastRefreshAt),
      )) {
        case ResumeRefresh.full:
          _log.info(
            'App resumed after ${hiddenFor!.inMinutes} minutes, invalidating cache',
          );
          _lastRefreshAt = now;
          final resume = onInactivityResume;
          if (resume != null) {
            resume().whenComplete(_notifyInactivityResume);
          } else {
            invalidateAll();
            _notifyInactivityResume();
          }
        case ResumeRefresh.inPlace:
          refreshInPlace(reason: hiddenFor == null ? 'refocus' : 'return');
        case ResumeRefresh.quick:
          // A push may have arrived while backgrounded; refresh cheap state
          // without the heavy invalidate/refetch path.
          _notifyQuickResume();
        case ResumeRefresh.none:
          break;
      }
      _pausedAt = null;
      _wasAway = false;
    }
  }

  static ResumeRefresh _resumeRefreshFor({
    required Duration? hiddenFor,
    required Duration sinceLastRefresh,
  }) {
    if (hiddenFor != null && hiddenFor > inactivityThreshold) {
      return ResumeRefresh.full;
    }
    if (sinceLastRefresh >= inPlaceRefreshInterval) return ResumeRefresh.inPlace;
    return hiddenFor != null ? ResumeRefresh.quick : ResumeRefresh.none;
  }

  /// Refreshes open screens' data without moving them, for changes made on
  /// another device or a new day. [reason] names the trigger in the log.
  void refreshInPlace({required String reason}) {
    _log.info('Refreshing open screens in place: $reason');
    _lastRefreshAt = _now();
    _inPlaceRefresh.notify();
    _notifyQuickResume();
  }

  /// Fires only after the [inactivityThreshold] resume (heavy path: runs after
  /// cache invalidation + settings refetch).
  void addInactivityResumeListener(VoidCallback callback) =>
      _inactivityResume.add(callback);

  void removeInactivityResumeListener(VoidCallback callback) =>
      _inactivityResume.remove(callback);

  /// Fires on [refreshInPlace]: a return after [inPlaceRefreshInterval] and a
  /// new day. Listeners refresh their data without moving the user's place.
  void addInPlaceRefreshListener(VoidCallback callback) =>
      _inPlaceRefresh.add(callback);

  void removeInPlaceRefreshListener(VoidCallback callback) =>
      _inPlaceRefresh.remove(callback);

  /// Fires on every resume from background (including the inactivity resume).
  /// For cheap refreshes like the notification count.
  void addQuickResumeListener(VoidCallback callback) =>
      _quickResume.add(callback);

  void removeQuickResumeListener(VoidCallback callback) =>
      _quickResume.remove(callback);

  /// Invalidates the cache and reloads screens as after a long inactivity, for changes made outside this isolate.
  Future<void> reloadAfterExternalChange() async {
    await invalidateAll();
    _lastRefreshAt = _now();
    _notifyInactivityResume();
  }

  void _notifyInactivityResume() {
    _inactivityResume.notify();
    _notifyQuickResume();
  }

  void _notifyQuickResume() => _quickResume.notify();

  /// The cache interceptor to add to Dio.
  /// Only caches GET requests; POST, PUT, DELETE, and PATCH bypass caching
  /// but trigger cache invalidation on success.
  Interceptor get interceptor => _interceptor;

  /// Logging interceptor to add after the cache interceptor.
  /// Logs whether responses came from cache or network.
  Interceptor get loggingInterceptor => _loggingInterceptor;

  DateTime? get lastBackgroundedAt => _lastBackgroundedAt;

  Interceptor _createLoggingInterceptor() {
    return InterceptorsWrapper(
      onResponse: (response, handler) {
        final fromNetwork = response.extra['@fromNetwork@'];
        final cacheKey = response.extra['@cache_key@'];
        final path = response.requestOptions.path;
        if (cacheKey != null && fromNetwork == false) {
          _log.info('CACHED RESPONSE: $path');
        }
        handler.next(response);
      },
    );
  }

  /// Returns options that force a refresh from the network and store the
  /// response, replacing the cached copy that later cached reads return.
  /// Use this for pull-to-refresh functionality.
  Options forceRefreshOptions() {
    return _options.copyWith(policy: CachePolicy.refreshForceCache).toOptions();
  }

  /// Returns options that skip the cache entirely — the request always hits the
  /// network and its response is never stored. Use for endpoints that manage
  /// their own freshness and shouldn't participate in the shared cache.
  Options noCacheOptions() {
    return _options.copyWith(policy: CachePolicy.noCache).toOptions();
  }

  /// Clears all cached responses.
  /// Call this after any mutation (create/update/delete) to ensure
  /// subsequent GET requests fetch fresh data.
  Future<void> invalidateAll() async {
    _log.info('Invalidating all cached responses');
    await _store.clean();
  }

  /// Clears all cached responses synchronously accessible method.
  /// Alias for invalidateAll() for API consistency with DioClient.clearStorage().
  Future<void> clearAll() => invalidateAll();
}

enum ResumeRefresh { none, quick, inPlace, full }

/// A registerable set of resume callbacks, iterated over a copy so a listener
/// can add/remove during notification.
class _ResumeListeners {
  final List<VoidCallback> _callbacks = [];

  void add(VoidCallback callback) => _callbacks.add(callback);

  void remove(VoidCallback callback) => _callbacks.remove(callback);

  void notify() {
    for (final callback in List<VoidCallback>.of(_callbacks)) {
      callback();
    }
  }
}
