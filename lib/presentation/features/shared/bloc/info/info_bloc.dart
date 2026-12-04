import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:heliumapp/core/helium_exception.dart';
import 'package:heliumapp/domain/repositories/info_repository.dart';
import 'package:heliumapp/presentation/features/shared/bloc/info/info_event.dart';
import 'package:heliumapp/presentation/features/shared/bloc/info/info_state.dart';
import 'package:logging/logging.dart';

final _log = Logger('presentation.bloc');

/// A refresh keeps the loaded info in place, even when it fails. A first load
/// that fails is retried in the background on a short, capped backoff, without
/// leaving [InfoLoadFailed] unless a retry succeeds.
class InfoBloc extends Bloc<InfoEvent, InfoState> {
  static const _retryDelays = [
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(seconds: 60),
  ];

  final InfoRepository infoRepository;
  Timer? _retryTimer;
  int _retryAttempt = 0;

  InfoBloc({required this.infoRepository}) : super(InfoInitial()) {
    on<LoadInfoEvent>(_onLoadInfo);
    on<RetryInfoEvent>(_onRetryInfo);
  }

  @override
  Future<void> close() {
    _retryTimer?.cancel();
    return super.close();
  }

  Future<void> _onLoadInfo(
    LoadInfoEvent event,
    Emitter<InfoState> emit,
  ) async {
    _retryTimer?.cancel();
    _retryAttempt = 0;

    final isRefresh = state is InfoLoaded;
    if (!isRefresh) {
      emit(InfoLoading());
    }

    try {
      final info = await infoRepository.getInfo();
      emit(InfoLoaded(info: info));
    } on HeliumException catch (e) {
      _log.warning('Failed to load /info/: ${e.runtimeType} code=${e.code}');
      if (!isRefresh && state is! InfoLoaded) {
        emit(InfoLoadFailed(message: e.displayMessage));
        _scheduleRetry();
      }
    } catch (e, s) {
      _log.severe('Unexpected error loading /info/', e, s);
      if (!isRefresh && state is! InfoLoaded) {
        emit(InfoLoadFailed(message: HeliumException.unexpectedErrorMessage));
        _scheduleRetry();
      }
    }
  }

  Future<void> _onRetryInfo(
    RetryInfoEvent event,
    Emitter<InfoState> emit,
  ) async {
    if (state is! InfoLoadFailed) return;
    if (event.restartBackoff) {
      _retryTimer?.cancel();
      _retryAttempt = 0;
    }

    try {
      final info = await infoRepository.getInfo();
      emit(InfoLoaded(info: info));
    } on HeliumException catch (e) {
      _log.info('Retry of /info/ failed: ${e.runtimeType} code=${e.code}');
      if (state is InfoLoadFailed) _scheduleRetry();
    } catch (e, s) {
      _log.severe('Unexpected error retrying /info/', e, s);
      if (state is InfoLoadFailed) _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    _retryTimer?.cancel();
    if (_retryAttempt >= _retryDelays.length) return;
    _retryTimer = Timer(_retryDelays[_retryAttempt++], () {
      if (!isClosed) add(RetryInfoEvent(restartBackoff: false));
    });
  }
}
