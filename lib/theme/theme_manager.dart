import 'package:flutter/material.dart';
import 'app_theme.dart';

class ThemeManager with ChangeNotifier {
  Brightness _systemBrightness = Brightness.light;
  
  Brightness get systemBrightness => _systemBrightness;
  
  ThemeData get currentTheme => _systemBrightness == Brightness.dark
      ? AppTheme.darkTheme
      : AppTheme.lightTheme;

  void updateSystemBrightness(Brightness brightness) {
    if (_systemBrightness != brightness) {
      _systemBrightness = brightness;
      notifyListeners();
    }
  }

  void toggleTheme() {
    _systemBrightness = _systemBrightness == Brightness.light
        ? Brightness.dark
        : Brightness.light;
    notifyListeners();
  }
}
