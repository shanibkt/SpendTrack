import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../data/models/sms_tracking/sms_log_model.dart';
import '../../../../service/local_service/local_exception.dart';
import '../../../../service/local_service/sms/android_sms_channel.dart';
import '../../../../service/local_service/sms_tracking/sms_tracking_local_service.dart';
import '../../../../util/app_sp.dart';

part 'onboarding_event.dart';
part 'onboarding_state.dart';

class OnboardingBloc extends Bloc<OnboardingEvent, OnboardingState> {
  final SmsTrackingLocalService _smsService;

  OnboardingBloc({SmsTrackingLocalService? smsService})
    : _smsService = smsService ?? SmsTrackingLocalService(),
      super(OnboardingInitial()) {
    on<RequestSmsAccessAndScan>((event, emit) async {
      emit(OnboardingPermissionChecking());
      try {
        final perm = await _smsService.requestSmsPermission();
        if (perm == SmsPermissionStatus.granted) {
          await AppSp.setAutoTrackingEnabled(true);
          add(const StartInitialSmsScan());
        } else {
          emit(
            OnboardingPermissionDenied(
              isPermanent: perm == SmsPermissionStatus.permanentlyDenied,
            ),
          );
        }
      } on LocalException catch (e) {
        emit(OnboardingError(e.message));
      } catch (_) {
        emit(const OnboardingError('Unable to check SMS permission'));
      }
    });

    on<StartInitialSmsScan>((event, emit) async {
      emit(const OnboardingScanning(processed: 0, total: 3, detected: 0));
      try {
        final result = await _smsService.scanSmsInbox(
          useFallbackIfEmpty: false,
          since: DateTime.now().subtract(const Duration(days: 90)),
          onProgress: (processed, total, detected) {
            if (!emit.isDone) {
              emit(
                OnboardingScanning(
                  processed: processed,
                  total: total,
                  detected: detected,
                ),
              );
            }
          },
        );
        await AppSp.setOnboardingDone(true);
        emit(OnboardingScanCompleted(result));
      } on LocalException catch (e) {
        emit(OnboardingError(e.message));
      } catch (_) {
        emit(const OnboardingError('Initial SMS scan failed'));
      }
    });

    on<SkipSmsPermissionAndContinue>((event, emit) async {
      await AppSp.setSmsPermissionGranted(false);
      await AppSp.setAutoTrackingEnabled(false);
      await AppSp.setOnboardingDone(true);
      emit(OnboardingCompleted());
    });

    on<CompleteOnboarding>((event, emit) async {
      await AppSp.setOnboardingDone(true);
      emit(OnboardingCompleted());
    });

    on<OpenSmsPermissionSettings>((event, emit) async {
      await _smsService.openSystemSettings();
    });

    on<RecheckOnboardingSmsPermission>((event, emit) async {
      if (state is OnboardingScanning ||
          state is OnboardingScanCompleted ||
          state is OnboardingPermissionChecking ||
          state is OnboardingCompleted) {
        return;
      }
      final overview = await _smsService.fetchOverview();
      if (overview.hasSmsPermission) {
        await AppSp.setAutoTrackingEnabled(true);
        add(const StartInitialSmsScan());
      }
    });
  }
}
