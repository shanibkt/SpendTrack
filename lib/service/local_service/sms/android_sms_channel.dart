import 'package:flutter/services.dart';

import '../../../util/app_constants.dart';
import 'sms_parser_engine.dart';

enum SmsPermissionStatus { granted, denied, permanentlyDenied, unavailable }

class SmsInboxPage {
  final List<RawSmsMessage> messages;
  final int totalCount;
  final int nextOffset;
  final bool hasMore;

  const SmsInboxPage({
    required this.messages,
    required this.totalCount,
    required this.nextOffset,
    required this.hasMore,
  });
}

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

  Future<bool> checkNotificationPermission() async {
    try {
      final granted = await _channel.invokeMethod<bool>(
        'checkNotificationPermission',
      );
      return granted ?? true;
    } on MissingPluginException {
      return true;
    } on PlatformException {
      return true;
    }
  }

  Future<bool> requestNotificationPermission() async {
    try {
      final granted = await _channel.invokeMethod<bool>(
        'requestNotificationPermission',
      );
      return granted ?? false;
    } on MissingPluginException {
      return true;
    } on PlatformException {
      return false;
    }
  }

  Future<List<RawSmsMessage>> drainPendingSms() async {
    try {
      final rawList = await _channel.invokeMethod<List<Object?>>(
        'drainPendingSms',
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

  /// Reads the installed app version and build number from Android PackageInfo.
  Future<String> getAppVersion() async {
    try {
      final version = await _channel.invokeMethod<String>('getAppVersion');
      if (version != null && version.trim().isNotEmpty) {
        return version.trim();
      }
      return AppConstants.appVersion;
    } on MissingPluginException {
      return AppConstants.appVersion;
    } on PlatformException {
      return AppConstants.appVersion;
    }
  }

  Future<SmsInboxPage> readInboxPage({
    int pageSize = 400,
    int offset = 0,
    int? sinceMs,
  }) async {
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'readInboxSmsPage',
        {'pageSize': pageSize, 'offset': offset, 'sinceMs': ?sinceMs},
      );
      if (raw == null) {
        return const SmsInboxPage(
          messages: [],
          totalCount: 0,
          nextOffset: 0,
          hasMore: false,
        );
      }
      final rawMessages = raw['messages'];
      final messages = <RawSmsMessage>[];
      if (rawMessages is List) {
        for (final item in rawMessages) {
          if (item is Map<Object?, Object?>) {
            final parsed = _mapToRawSms(item);
            if (parsed.body.trim().isNotEmpty) {
              messages.add(parsed);
            }
          }
        }
      }
      final totalCount = (raw['totalCount'] as num?)?.toInt() ?? messages.length;
      final nextOffset = (raw['nextOffset'] as num?)?.toInt() ?? (offset + messages.length);
      final hasMore = raw['hasMore'] == true;
      return SmsInboxPage(
        messages: messages,
        totalCount: totalCount,
        nextOffset: nextOffset,
        hasMore: hasMore,
      );
    } on MissingPluginException {
      return const SmsInboxPage(
        messages: [],
        totalCount: 0,
        nextOffset: 0,
        hasMore: false,
      );
    } on PlatformException {
      return const SmsInboxPage(
        messages: [],
        totalCount: 0,
        nextOffset: 0,
        hasMore: false,
      );
    }
  }

  Future<List<RawSmsMessage>> readInboxMessages({
    int? limit = 250,
    int? sinceMs,
  }) async {
    if (limit == null || limit <= 0) {
      final all = <RawSmsMessage>[];
      int offset = 0;
      while (true) {
        final page = await readInboxPage(
          pageSize: 400,
          offset: offset,
          sinceMs: sinceMs,
        );
        all.addAll(page.messages);
        if (!page.hasMore || page.nextOffset <= offset) break;
        offset = page.nextOffset;
      }
      return all;
    }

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
    final notificationShown = item['notificationShown'] == true;
    return RawSmsMessage(
      id: id,
      sender: sender,
      body: body,
      receivedAt: DateTime.fromMillisecondsSinceEpoch(dateMs),
      notificationShown: notificationShown,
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
