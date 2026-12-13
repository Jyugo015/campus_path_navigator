import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Device-level navigation preferences, shared by guests and signed-in users.
class NavigationSettings {
  static const _arKey = 'ar_navigation_enabled';
  static final _arEnabled = ValueNotifier<bool>(true);
  static ValueListenable<bool> get arEnabled => _arEnabled;

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _arEnabled.value = prefs.getBool(_arKey) ?? true;
  }

  static Future<void> setArEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(_arKey, enabled)) {
      throw StateError('Could not save AR navigation preference');
    }
    _arEnabled.value = enabled;
  }
}
