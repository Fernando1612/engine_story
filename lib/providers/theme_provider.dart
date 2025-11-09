// filepath: lib/providers/theme_provider.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final themeNotifierProvider = NotifierProvider<ThemeNotifier, ThemeMode>(
  ThemeNotifier.new,
);

class ThemeNotifier extends Notifier<ThemeMode> {
  static const String _key = 'theme_mode';

  @override
  ThemeMode build() {
    // Estado inicial sincronizado
    // Luego intentamos cargar el almacenado
    _load();
    return ThemeMode.system;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final mode = prefs.getString(_key);
      if (mode == 'light') {
        state = ThemeMode.light;
      } else if (mode == 'dark') {
        state = ThemeMode.dark;
      } else if (mode == 'system') {
        state = ThemeMode.system;
      }
    } catch (_) {
      // Ignore and keep default
    }
  }

  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = mode == ThemeMode.light
          ? 'light'
          : (mode == ThemeMode.dark ? 'dark' : 'system');
      await prefs.setString(_key, value);
    } catch (_) {
      // ignore
    }
  }

  Future<void> toggle() async {
    if (state == ThemeMode.dark) {
      await setMode(ThemeMode.light);
    } else {
      await setMode(ThemeMode.dark);
    }
  }
}
