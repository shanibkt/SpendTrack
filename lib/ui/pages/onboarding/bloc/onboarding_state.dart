part of 'onboarding_bloc.dart';

abstract class OnboardingState extends Equatable {
  const OnboardingState();

  @override
  List<Object?> get props => [];
}

class OnboardingInitial extends OnboardingState {}

class OnboardingPermissionChecking extends OnboardingState {}

class OnboardingPermissionDenied extends OnboardingState {
  final bool isPermanent;

  const OnboardingPermissionDenied({this.isPermanent = false});

  @override
  List<Object?> get props => [isPermanent];
}

class OnboardingScanning extends OnboardingState {
  final int processed;
  final int total;
  final int detected;

  const OnboardingScanning({
    required this.processed,
    required this.total,
    required this.detected,
  });

  double get progress => total > 0 ? (processed / total).clamp(0.0, 1.0) : 0.0;

  @override
  List<Object?> get props => [processed, total, detected];
}

class OnboardingScanCompleted extends OnboardingState {
  final SmsScanResult result;

  const OnboardingScanCompleted(this.result);

  @override
  List<Object?> get props => [result];
}

class OnboardingCompleted extends OnboardingState {}

class OnboardingError extends OnboardingState {
  final String errorMessage;

  const OnboardingError(this.errorMessage);

  @override
  List<Object?> get props => [errorMessage];
}
