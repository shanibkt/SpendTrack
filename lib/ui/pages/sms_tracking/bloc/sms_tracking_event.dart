part of 'sms_tracking_bloc.dart';

abstract class SmsTrackingEvent extends Equatable {
  const SmsTrackingEvent();

  @override
  List<Object?> get props => [];
}

class FetchSmsTrackingStatus extends SmsTrackingEvent {
  const FetchSmsTrackingStatus();
}

class ToggleAutoTracking extends SmsTrackingEvent {
  final bool enabled;

  const ToggleAutoTracking(this.enabled);

  @override
  List<Object?> get props => [enabled];
}

class ToggleDetectionPreferences extends SmsTrackingEvent {
  final bool? detectTransfers;
  final bool? detectRefunds;

  const ToggleDetectionPreferences({this.detectTransfers, this.detectRefunds});

  @override
  List<Object?> get props => [detectTransfers, detectRefunds];
}

class ToggleBankSender extends SmsTrackingEvent {
  final String id;
  final bool enabled;

  const ToggleBankSender({required this.id, required this.enabled});

  @override
  List<Object?> get props => [id, enabled];
}

class AddCustomBankSender extends SmsTrackingEvent {
  final String senderCode;
  final String bankName;

  const AddCustomBankSender({required this.senderCode, required this.bankName});

  @override
  List<Object?> get props => [senderCode, bankName];
}

class RequestSmsTrackingPermission extends SmsTrackingEvent {
  const RequestSmsTrackingPermission();
}

class RequestNotificationTrackingPermission extends SmsTrackingEvent {
  const RequestNotificationTrackingPermission();
}

class OpenSmsTrackingSettings extends SmsTrackingEvent {
  const OpenSmsTrackingSettings();
}

class RunSmsScan extends SmsTrackingEvent {
  final bool scanAll;

  const RunSmsScan({this.scanAll = false});

  @override
  List<Object?> get props => [scanAll];
}

class TestCustomSmsParse extends SmsTrackingEvent {
  final String sender;
  final String body;
  final bool saveIfValid;

  const TestCustomSmsParse({
    required this.sender,
    required this.body,
    this.saveIfValid = true,
  });

  @override
  List<Object?> get props => [sender, body, saveIfValid];
}
