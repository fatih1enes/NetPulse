import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// User-selectable UI appearance and language preferences (pure Dart / Riverpod).
class AppPreferences {
  const AppPreferences({
    this.themeMode = ThemeMode.system,
    this.locale,
  });

  final ThemeMode themeMode;

  /// Null means follow system locale (`tr` -> Turkish, anything else -> English).
  final Locale? locale;

  AppPreferences copyWith({
    ThemeMode? themeMode,
    Locale? locale,
    bool clearLocale = false,
  }) {
    return AppPreferences(
      themeMode: themeMode ?? this.themeMode,
      locale: clearLocale ? null : (locale ?? this.locale),
    );
  }
}

/// Resolves system locale according to NetPulse's EN/TR default policy.
Locale resolveNetPulseLocale(Locale? deviceLocale) {
  if (deviceLocale != null && deviceLocale.languageCode.toLowerCase() == 'tr') {
    return const Locale('tr');
  }
  return const Locale('en');
}

class AppPreferencesController extends Notifier<AppPreferences> {
  @override
  AppPreferences build() => const AppPreferences();

  void setThemeMode(ThemeMode mode) {
    state = state.copyWith(themeMode: mode);
  }

  /// Toggles directly between light and dark based on the currently rendered brightness.
  void toggleBrightness(Brightness currentBrightness) {
    final next = currentBrightness == Brightness.dark
        ? ThemeMode.light
        : ThemeMode.dark;
    state = state.copyWith(themeMode: next);
  }

  void setLocale(Locale? locale) {
    if (locale == null) {
      state = state.copyWith(clearLocale: true);
    } else {
      state = state.copyWith(locale: locale);
    }
  }
}

final appPreferencesProvider =
    NotifierProvider<AppPreferencesController, AppPreferences>(
  AppPreferencesController.new,
);
