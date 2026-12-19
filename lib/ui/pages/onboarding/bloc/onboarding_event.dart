part of 'onboarding_bloc.dart';

abstract class OnboardingEvent extends Equatable {
  const OnboardingEvent();

  @override
  List<Object?> get props => [];
}

class RequestSmsAccessAndScan extends OnboardingEvent {
  const RequestSmsAccessAndScan();
}

class StartInitialSmsScan extends OnboardingEvent {
  const StartInitialSmsScan();
}

class SkipSmsPermissionAndContinue extends OnboardingEvent {
  const SkipSmsPermissionAndContinue();
}

class CompleteOnboarding extends OnboardingEvent {
  const CompleteOnboarding();
}

class OpenSmsPermissionSettings extends OnboardingEvent {
  const OpenSmsPermissionSettings();
}

class RecheckOnboardingSmsPermission extends OnboardingEvent {
  const RecheckOnboardingSmsPermission();
}
