import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yogo_kds/core/storage/preferences.dart';

final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>((ref) {
  return ThemeModeNotifier();
});

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  // Preferences is initialised in main() before runApp, so the saved theme
  // is read straight away — no async load.
  ThemeModeNotifier()
    : super(Preferences.isDarkMode ? ThemeMode.dark : ThemeMode.light);

  Future<void> toggle() async {
    final isDark = state == ThemeMode.dark;
    state = isDark ? ThemeMode.light : ThemeMode.dark;
    Preferences.isDarkMode = !isDark;
  }

  bool get isDark => state == ThemeMode.dark;
}
