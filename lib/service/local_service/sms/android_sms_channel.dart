import 'package:flutter/services.dart';

import '../../../util/app_constants.dart';
import 'sms_parser_engine.dart';

enum SmsPermissionStatus { granted, denied, permanentlyDenied, unavailable }

/// Platform channel wrapper for Android READ_SMS runtime permissions and inbox query.
class AndroidSmsChannel {
  static const MethodChannel _channel = MethodChannel(
    AppConstants.smsMethodChannel,
  );
  static const EventChannel _eventChannel = EventChannel(
    AppConstants.smsStreamChannel,
  );

  Stream<RawSmsMessage> get incomingSmsStream {
    return _eventChannel
        .receiveBroadcastStream()
        .map((dynamic event) {
          if (event is Map<Object?, Object?>) {
            return _mapToRawSms(event);
          }
          return RawSmsMessage(
            id: '',
            sender: 'UNKNOWN',
            body: '',
            receivedAt: DateTime.now(),
          );
        })
        .where((msg) => msg.body.trim().isNotEmpty);
  }

  Future<SmsPermissionStatus> checkPermission() async {
    try {
      final result = await _channel.invokeMethod<String>('checkSmsPermission');
      return _parseStatus(result);
    } on MissingPluginException {
      return SmsPermissionStatus.unavailable;
    } on PlatformException {
      return SmsPermissionStatus.denied;
    }
  }

  Future<SmsPermissionStatus> requestPermission() async {
    try {
      final result = await _channel.invokeMethod<String>(
        'requestSmsPermission',
      );
      return _parseStatus(result);
    } on MissingPluginException {
      // Desktop / test environment fallback: allow simulated scan flow.
      return SmsPermissionStatus.granted;
    } on PlatformException {
      return SmsPermissionStatus.denied;
    }
  }

  Future<bool> openAppSettings() async {
    try {
      final opened = await _channel.invokeMethod<bool>('openAppSettings');
      return opened ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> showNotification({
    required String title,
    required String message,
  }) async {
    try {
      await _channel.invokeMethod('showTransactionNotification', {
        'title': title,
        'message': message,
      });
    } catch (_) {}
  }

  Future<List<RawSmsMessage>> readInboxMessages({
    int limit = 250,
    int? sinceMs,
  }) async {
    try {
      final rawList = await _channel.invokeMethod<List<Object?>>(
        'readInboxSms',
        {'limit': limit, 'sinceMs': ?sinceMs},
      );
      if (rawList == null || rawList.isEmpty) {
        return const [];
      }
      final messages = <RawSmsMessage>[];
      for (final item in rawList) {
        if (item is Map<Object?, Object?>) {
          final parsed = _mapToRawSms(item);
          if (parsed.body.trim().isNotEmpty) {
            messages.add(parsed);
          }
        }
      }
      return messages;
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  RawSmsMessage _mapToRawSms(Map<Object?, Object?> item) {
    final id = (item['id'] ?? '').toString();
    final sender = (item['sender'] ?? 'UNKNOWN').toString();
    final body = (item['body'] ?? '').toString();
    final dateMs =
        int.tryParse((item['dateMs'] ?? '').toString()) ??
        DateTime.now().millisecondsSinceEpoch;
    return RawSmsMessage(
      id: id,
      sender: sender,
      body: body,
      receivedAt: DateTime.fromMillisecondsSinceEpoch(dateMs),
    );
  }

  SmsPermissionStatus _parseStatus(String? value) {
    switch (value) {
      case 'granted':
        return SmsPermissionStatus.granted;
      case 'permanentlyDenied':
        return SmsPermissionStatus.permanentlyDenied;
      default:
        return SmsPermissionStatus.denied;
    }
  }
}
