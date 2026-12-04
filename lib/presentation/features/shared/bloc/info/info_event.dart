abstract class InfoEvent {}

class LoadInfoEvent extends InfoEvent {}

class RetryInfoEvent extends InfoEvent {
  final bool restartBackoff;

  RetryInfoEvent({required this.restartBackoff});
}
