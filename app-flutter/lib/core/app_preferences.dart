import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// User-selectable UI appearance and language preferences (pure Dart / Riverpod).
class AppPreferences {
  const AppPreferences({
    this.themeMode = ThemeMode.system,
    this.locale,
  });

  /// Reads saved preferences; unknown or missing values fall back to the defaults.
  factory AppPreferences.fromJson(Map<String, dynamic> json) {
    final language = json['language'];
    return AppPreferences(
      themeMode: ThemeMode.values.asNameMap()[json['theme']] ?? ThemeMode.system,
      locale: language == 'en' || language == 'tr'
          ? Locale(language as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'theme': themeMode.name,
        'language': locale?.languageCode,
      };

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

/// Where preferences are kept between runs.
abstract interface class AppPreferencesStore {
  AppPreferences load();
  void save(AppPreferences preferences);
}

/// Null keeps preferences in memory only; `main()` provides the file-backed store.
final appPreferencesStoreProvider = Provider<AppPreferencesStore?>((_) => null);

class AppPreferencesController extends Notifier<AppPreferences> {
  @override
  AppPreferences build() =>
      ref.watch(appPreferencesStoreProvider)?.load() ?? const AppPreferences();

  void _update(AppPreferences next) {
    state = next;
    ref.read(appPreferencesStoreProvider)?.save(next);
  }

  void setThemeMode(ThemeMode mode) {
    _update(state.copyWith(themeMode: mode));
  }

  /// Toggles directly between light and dark based on the currently rendered brightness.
  void toggleBrightness(Brightness currentBrightness) {
    final next = currentBrightness == Brightness.dark
        ? ThemeMode.light
        : ThemeMode.dark;
    _update(state.copyWith(themeMode: next));
  }

  void setLocale(Locale? locale) {
    _update(state.copyWith(locale: locale, clearLocale: locale == null));
  }
}

final appPreferencesProvider =
    NotifierProvider<AppPreferencesController, AppPreferences>(
  AppPreferencesController.new,
);
