part of 'sms_tracking_bloc.dart';

abstract class SmsTrackingState extends Equatable {
  const SmsTrackingState();

  @override
  List<Object?> get props => [];
}

class SmsTrackingInitial extends SmsTrackingState {}

class SmsTrackingLoading extends SmsTrackingState {}

class SmsTrackingLoaded extends SmsTrackingState {
  final SmsTrackingOverview overview;

  const SmsTrackingLoaded(this.overview);

  @override
  List<Object?> get props => [overview];
}

class SmsTrackingScanning extends SmsTrackingState {
  final int processed;
  final int total;
  final int detected;

  const SmsTrackingScanning({
    required this.processed,
    required this.total,
    required this.detected,
  });

  double get progress => total > 0 ? (processed / total).clamp(0.0, 1.0) : 0.0;

  @override
  List<Object?> get props => [processed, total, detected];
}

class SmsTrackingScanCompleted extends SmsTrackingState {
  final SmsScanResult result;

  const SmsTrackingScanCompleted(this.result);

  @override
  List<Object?> get props => [result];
}

class SmsTrackingPermissionDenied extends SmsTrackingState {
  final bool isPermanent;

  const SmsTrackingPermissionDenied({this.isPermanent = false});

  @override
  List<Object?> get props => [isPermanent];
}

class SmsTrackingActionSuccess extends SmsTrackingState {
  final String message;

  const SmsTrackingActionSuccess(this.message);

  @override
  List<Object?> get props => [message];
}

class SmsTrackingError extends SmsTrackingState {
  final String errorMessage;

  const SmsTrackingError(this.errorMessage);

  @override
  List<Object?> get props => [errorMessage];
}
