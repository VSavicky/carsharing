import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_theme.dart';

class ThemeProvider extends ChangeNotifier {
  AppThemeType _currentTheme = AppThemeType.qent;
  static const String _themeKey = 'app_theme';

  AppThemeType get currentTheme => _currentTheme;

  ThemeProvider() {
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final themeIndex = prefs.getInt(_themeKey) ?? 0;
    _currentTheme = AppThemeType.values[themeIndex];
    notifyListeners();
  }

  Future<void> setTheme(AppThemeType themeType) async {
    _currentTheme = themeType;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_themeKey, themeType.index);
    notifyListeners();
  }

  ThemeData getTheme() {
    return AppTheme.getTheme(_currentTheme);
  }
}
