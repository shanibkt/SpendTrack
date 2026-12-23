import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_constants.dart';

/// Local preferences wrapper for settings, flags, and user preferences.
class AppSp {
  AppSp._();

  static SharedPreferences? _prefs;

  static const String _keyOnboardingDone = 'onboarding_done';
  static const String _keyThemeMode = 'theme_mode'; // light | dark | system
  static const String _keyCurrencyFormat = 'currency_format'; // indian | intl
  static const String _keyAutoTracking = 'auto_tracking_enabled';
  static const String _keySmsPermission = 'sms_permission_granted';
  static const String _keyLastScanIso = 'last_sms_scan_iso';
  static const String _keySmsWatermarkIso = 'sms_watermark_iso';
  static const String _keyImportedCsvMinMs = 'imported_csv_min_ms';
  static const String _keyImportedCsvMaxMs = 'imported_csv_max_ms';
  static const String _keyScanFrequency = 'sms_scan_frequency';
  static const String _keyDetectTransfers = 'detect_transfers';
  static const String _keyDetectRefunds = 'detect_refunds';
  static const String _keyBudgetAlerts = 'budget_alerts_enabled';
  static const String _keyUserName = 'user_display_name';
  static const String _keyShowBalance = 'show_balance_card';

  static Future<void> init([SharedPreferences? instance]) async {
    _prefs = instance ?? await SharedPreferences.getInstance();
  }

  static Future<SharedPreferences> _getPrefs() async {
    _prefs ??= await SharedPreferences.getInstance();
    return _prefs!;
  }

  static bool get isOnboardingDone =>
      _prefs?.getBool(_keyOnboardingDone) ?? false;
  static Future<void> setOnboardingDone(bool value) async {
    final p = await _getPrefs();
    await p.setBool(_keyOnboardingDone, value);
  }

  static ThemeMode get themeMode {
    final val = _prefs?.getString(_keyThemeMode) ?? 'system';
    switch (val) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  static String get themeModeKey =>
      _prefs?.getString(_keyThemeMode) ?? 'system';

  static Future<void> setThemeModeKey(String key) async {
    final p = await _getPrefs();
    await p.setString(_keyThemeMode, key);
  }

  static String get currencyFormat =>
      _prefs?.getString(_keyCurrencyFormat) ?? 'indian';

  static Future<void> setCurrencyFormat(String format) async {
    final p = await _getPrefs();
    await p.setString(_keyCurrencyFormat, format);
  }

  static bool get isAutoTrackingEnabled =>
      _prefs?.getBool(_keyAutoTracking) ?? true;

  static Future<void> setAutoTrackingEnabled(bool value) async {
    final p = await _getPrefs();
    await p.setBool(_keyAutoTracking, value);
  }

  static bool get isSmsPermissionGranted =>
      _prefs?.getBool(_keySmsPermission) ?? false;

  static Future<void> setSmsPermissionGranted(bool value) async {
    final p = await _getPrefs();
    await p.setBool(_keySmsPermission, value);
  }

  static DateTime? get lastScanTime {
    final raw = _prefs?.getString(_keyLastScanIso);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  static Future<void> setLastScanTime(DateTime dt) async {
    final p = await _getPrefs();
    await p.setString(_keyLastScanIso, dt.toIso8601String());
  }

  static Future<void> clearLastScanTime() async {
    final p = await _getPrefs();
    await p.remove(_keyLastScanIso);
  }

  static DateTime? get smsWatermarkTime {
    final raw = _prefs?.getString(_keySmsWatermarkIso);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  static Future<void> setSmsWatermarkTime(DateTime dt) async {
    final p = await _getPrefs();
    await p.setString(_keySmsWatermarkIso, dt.toIso8601String());
  }

  static Future<void> clearSmsWatermarkTime() async {
    final p = await _getPrefs();
    await p.remove(_keySmsWatermarkIso);
  }

  static int? get importedCsvMinMs => _prefs?.getInt(_keyImportedCsvMinMs);
  static int? get importedCsvMaxMs => _prefs?.getInt(_keyImportedCsvMaxMs);

  static Future<void> setImportedCsvRange({
    required int minMs,
    required int maxMs,
  }) async {
    final p = await _getPrefs();
    await p.setInt(_keyImportedCsvMinMs, minMs);
    await p.setInt(_keyImportedCsvMaxMs, maxMs);
  }

  static Future<void> clearImportedCsvRange() async {
    final p = await _getPrefs();
    await p.remove(_keyImportedCsvMinMs);
    await p.remove(_keyImportedCsvMaxMs);
  }

  static String get scanFrequency =>
      _prefs?.getString(_keyScanFrequency) ??
      AppConstants.scanFrequencies.first;

  static Future<void> setScanFrequency(String value) async {
    final p = await _getPrefs();
    await p.setString(_keyScanFrequency, value);
  }

  static bool get detectTransfers =>
      _prefs?.getBool(_keyDetectTransfers) ?? true;
  static Future<void> setDetectTransfers(bool value) async {
    final p = await _getPrefs();
    await p.setBool(_keyDetectTransfers, value);
  }

  static bool get detectRefunds => _prefs?.getBool(_keyDetectRefunds) ?? true;
  static Future<void> setDetectRefunds(bool value) async {
    final p = await _getPrefs();
    await p.setBool(_keyDetectRefunds, value);
  }

  static bool get budgetAlertsEnabled =>
      _prefs?.getBool(_keyBudgetAlerts) ?? true;
  static Future<void> setBudgetAlertsEnabled(bool value) async {
    final p = await _getPrefs();
    await p.setBool(_keyBudgetAlerts, value);
  }

  static String get userName =>
      _prefs?.getString(_keyUserName) ?? 'SpendTrack User';
  static Future<void> setUserName(String name) async {
    final p = await _getPrefs();
    await p.setString(_keyUserName, name);
  }

  static bool get showBalanceCard => _prefs?.getBool(_keyShowBalance) ?? true;
  static Future<void> setShowBalanceCard(bool value) async {
    final p = await _getPrefs();
    await p.setBool(_keyShowBalance, value);
  }

  static Future<void> clearAll() async {
    final p = await _getPrefs();
    await p.clear();
  }
}
