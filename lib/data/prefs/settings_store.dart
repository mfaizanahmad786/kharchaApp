import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Plain user preferences. Nothing sensitive lives here — see [SecurityStore].
class SettingsStore {
  SettingsStore(this._prefs);

  final SharedPreferences _prefs;

  static const _kUserName = 'user_name';
  static const _kHideAmounts = 'hide_amounts';
  static const _kBudgetAlerts = 'budget_alerts';
  static const _kBillReminders = 'bill_reminders';
  static const _kOnboarded = 'onboarded';
  static const _kThemeMode = 'theme_mode';
  static const _kLastBackup = 'last_backup';

  static Future<SettingsStore> create() async =>
      SettingsStore(await SharedPreferences.getInstance());

  String get userName => _prefs.getString(_kUserName) ?? 'Faizan';
  Future<void> setUserName(String v) => _prefs.setString(_kUserName, v);

  /// Blurs every amount on screen — handy when someone is looking over your shoulder.
  bool get hideAmounts => _prefs.getBool(_kHideAmounts) ?? false;
  Future<void> setHideAmounts(bool v) => _prefs.setBool(_kHideAmounts, v);

  bool get budgetAlerts => _prefs.getBool(_kBudgetAlerts) ?? true;
  Future<void> setBudgetAlerts(bool v) => _prefs.setBool(_kBudgetAlerts, v);

  /// Null until the user has said either way.
  bool? get billReminders => _prefs.getBool(_kBillReminders);
  Future<void> setBillReminders(bool v) => _prefs.setBool(_kBillReminders, v);

  /// Defaults to following the system, so someone who never opens this
  /// setting still gets the appearance they chose on their phone.
  ThemeMode get themeMode => switch (_prefs.getString(_kThemeMode)) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  Future<void> setThemeMode(ThemeMode v) =>
      _prefs.setString(_kThemeMode, v.name);

  /// When a backup was last saved from this phone.
  DateTime? get lastBackup => switch (_prefs.getInt(_kLastBackup)) {
    null => null,
    final ms => DateTime.fromMillisecondsSinceEpoch(ms),
  };
  Future<void> setLastBackup(DateTime v) =>
      _prefs.setInt(_kLastBackup, v.millisecondsSinceEpoch);

  /// Whether the welcome is done with. True when nothing is stored: that is
  /// someone who was using the app before there was one.
  bool get onboarded => _prefs.getBool(_kOnboarded) ?? true;
  Future<void> setOnboarded(bool v) => _prefs.setBool(_kOnboarded, v);
}
