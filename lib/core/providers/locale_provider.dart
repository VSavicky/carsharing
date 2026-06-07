import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocaleProvider extends ChangeNotifier {
  static const String _localeKey = 'app_locale';
  Locale _locale = const Locale('ru', 'RU');

  Locale get locale => _locale;

  static const List<Locale> supportedLocales = [
    Locale('ru', 'RU'),
    Locale('kk', 'KZ'),
    Locale('en', 'US'),
  ];

  static const List<Map<String, String>> localeNames = [
    {'code': 'ru', 'name': 'Русский', 'nativeName': 'Русский'},
    {'code': 'kk', 'name': 'Kazakh', 'nativeName': 'Қазақша'},
    {'code': 'en', 'name': 'English', 'nativeName': 'English'},
  ];

  LocaleProvider() {
    _loadLocale();
  }

  Future<void> _loadLocale() async {
    final prefs = await SharedPreferences.getInstance();
    final localeCode = prefs.getString(_localeKey);
    if (localeCode != null) {
      _locale = _parseLocale(localeCode);
      notifyListeners();
    }
  }

  Locale _parseLocale(String code) {
    switch (code) {
      case 'kk':
        return const Locale('kk', 'KZ');
      case 'en':
        return const Locale('en', 'US');
      default:
        return const Locale('ru', 'RU');
    }
  }

  Future<void> setLocale(Locale locale) async {
    if (!supportedLocales.contains(locale)) return;
    
    _locale = locale;
    notifyListeners();
    
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_localeKey, locale.languageCode);
  }

  String getLocaleName() {
    final code = _locale.languageCode;
    return localeNames.firstWhere(
      (l) => l['code'] == code,
      orElse: () => localeNames.first,
    )['nativeName']!;
  }
}
