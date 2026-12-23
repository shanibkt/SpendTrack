import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../data/models/sms_tracking/sms_log_model.dart';
import '../../../../service/local_service/local_exception.dart';
import '../../../../service/local_service/sms/android_sms_channel.dart';
import '../../../../service/local_service/sms_tracking/sms_tracking_local_service.dart';
import '../../../../util/app_constants.dart';
import '../../../../util/app_sp.dart';

part 'sms_tracking_event.dart';
part 'sms_tracking_state.dart';

class SmsTrackingBloc extends Bloc<SmsTrackingEvent, SmsTrackingState> {
  final SmsTrackingLocalService _service;

  SmsTrackingBloc({SmsTrackingLocalService? service})
    : _service = service ?? SmsTrackingLocalService(),
      super(SmsTrackingInitial()) {
    on<FetchSmsTrackingStatus>((event, emit) async {
      emit(SmsTrackingLoading());
      try {
        final overview = await _service.fetchOverview();
        emit(SmsTrackingLoaded(overview));
      } on LocalException catch (e) {
        emit(SmsTrackingError(e.message));
      } catch (_) {
        emit(const SmsTrackingError('Unable to load SMS tracking status'));
      }
    });

    on<ToggleAutoTracking>((event, emit) async {
      await AppSp.setAutoTrackingEnabled(event.enabled);
      emit(
        SmsTrackingActionSuccess(
          event.enabled
              ? 'Automatic SMS tracking enabled'
              : 'Automatic SMS tracking paused',
        ),
      );
    });

    on<ToggleDetectionPreferences>((event, emit) async {
      if (event.detectTransfers != null) {
        await AppSp.setDetectTransfers(event.detectTransfers!);
      }
      if (event.detectRefunds != null) {
        await AppSp.setDetectRefunds(event.detectRefunds!);
      }
      emit(const SmsTrackingActionSuccess('Detection preferences updated'));
    });

    on<ToggleBankSender>((event, emit) async {
      try {
        await _service.toggleBankSender(event.id, event.enabled);
        emit(const SmsTrackingActionSuccess('Sender filter updated'));
      } on LocalException catch (e) {
        emit(SmsTrackingError(e.message));
      } catch (_) {
        emit(const SmsTrackingError('Unable to update bank sender'));
      }
    });

    on<AddCustomBankSender>((event, emit) async {
      if (event.senderCode.trim().isEmpty || event.bankName.trim().isEmpty) {
        emit(const SmsTrackingError('Enter both sender code and bank name'));
        return;
      }
      try {
        await _service.addBankSender(
          senderCode: event.senderCode,
          bankName: event.bankName,
        );
        emit(const SmsTrackingActionSuccess('Bank sender added'));
      } on LocalException catch (e) {
        emit(SmsTrackingError(e.message));
      } catch (_) {
        emit(const SmsTrackingError('Unable to add bank sender'));
      }
    });

    on<RequestSmsTrackingPermission>((event, emit) async {
      try {
        final status = await _service.requestSmsPermission();
        if (status == SmsPermissionStatus.granted) {
          await AppSp.setAutoTrackingEnabled(true);
          emit(const SmsTrackingActionSuccess('SMS permission granted'));
        } else {
          emit(
            SmsTrackingPermissionDenied(
              isPermanent: status == SmsPermissionStatus.permanentlyDenied,
            ),
          );
        }
      } catch (_) {
        emit(const SmsTrackingError('Unable to request SMS permission'));
      }
    });

    on<RequestNotificationTrackingPermission>((event, emit) async {
      try {
        final granted = await _service.requestNotificationPermission();
        if (granted) {
          emit(
            const SmsTrackingActionSuccess(
              'Transaction alert notifications enabled',
            ),
          );
        } else {
          await _service.openSystemSettings();
        }
      } catch (_) {
        emit(const SmsTrackingError('Unable to enable notifications'));
      }
    });

    on<OpenSmsTrackingSettings>((event, emit) async {
      await _service.openSystemSettings();
    });

    on<RunSmsScan>((event, emit) async {
      emit(const SmsTrackingScanning(processed: 0, total: 3, detected: 0));
      try {
        final result = await _service.scanSmsInbox(
          useFallbackIfEmpty: false,
          incremental: !event.scanAll,
          scanAll: event.scanAll,
          onProgress: (processed, total, detected) {
            if (!emit.isDone) {
              emit(
                SmsTrackingScanning(
                  processed: processed,
                  total: total,
                  detected: detected,
                ),
              );
            }
          },
        );
        emit(SmsTrackingScanCompleted(result));
      } on LocalException catch (e) {
        emit(SmsTrackingError(e.message));
      } catch (_) {
        emit(const SmsTrackingError('SMS scan failed'));
      }
    });

    on<TestCustomSmsParse>((event, emit) async {
      if (event.body.trim().isEmpty) {
        emit(const SmsTrackingError('Paste a bank SMS message to parse'));
        return;
      }
      try {
        final outcome = await _service.testAndSaveCustomSms(
          sender: event.sender,
          body: event.body,
          saveIfValid: event.saveIfValid,
        );
        if (outcome.transaction != null) {
          emit(
            SmsTrackingActionSuccess(
              event.saveIfValid
                  ? 'Detected & saved ₹${outcome.transaction!.amount.toStringAsFixed(0)} at ${outcome.transaction!.merchant}'
                  : 'Parsed ₹${outcome.transaction!.amount.toStringAsFixed(0)} (${outcome.transaction!.categoryName})',
            ),
          );
        } else if (outcome.log.status == AppConstants.smsStatusIgnored) {
          emit(
            SmsTrackingError(
              'Ignored: ${outcome.log.failureReason ?? 'Non-transactional message'}',
            ),
          );
        } else {
          emit(
            SmsTrackingError(
              'Unrecognized format: ${outcome.log.failureReason ?? 'Unsupported bank template'}',
            ),
          );
        }
      } on LocalException catch (e) {
        emit(SmsTrackingError(e.message));
      } catch (_) {
        emit(const SmsTrackingError('Unable to parse SMS message'));
      }
    });
  }
}
