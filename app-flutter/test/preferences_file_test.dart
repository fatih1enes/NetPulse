import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/core/app_preferences.dart';
import 'package:netpulse_app/core/preferences_file.dart';

void main() {
  late File file;

  setUp(() {
    final dir = Directory.systemTemp.createTempSync('netpulse_prefs_');
    addTearDown(() => dir.deleteSync(recursive: true));
    file = File('${dir.path}/NetPulse/preferences.json');
  });

  // Each call is a new run of the app.
  ProviderContainer start() {
    final container = ProviderContainer(
      overrides: [
        appPreferencesStoreProvider
            .overrideWithValue(FileAppPreferencesStore(file)),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('theme and language survive a restart', () {
    final first = start();
    expect(first.read(appPreferencesProvider).themeMode, ThemeMode.system);
    first.read(appPreferencesProvider.notifier)
      ..setThemeMode(ThemeMode.dark)
      ..setLocale(const Locale('tr'));

    final second = start();
    expect(second.read(appPreferencesProvider).themeMode, ThemeMode.dark);
    expect(second.read(appPreferencesProvider).locale, const Locale('tr'));
    second.read(appPreferencesProvider.notifier)
      ..toggleBrightness(Brightness.dark)
      ..setLocale(null);

    final third = start().read(appPreferencesProvider);
    expect(third.themeMode, ThemeMode.light);
    expect(third.locale, isNull);
  });

  test('damaged or unknown content falls back to defaults', () {
    file.parent.createSync(recursive: true);
    for (final text in ['', '{"theme":', '[]', '{"theme":7,"language":"xx"}']) {
      file.writeAsStringSync(text);
      final prefs = start().read(appPreferencesProvider);
      expect(prefs.themeMode, ThemeMode.system, reason: text);
      expect(prefs.locale, isNull, reason: text);
    }
  });

  test('a failed save keeps the choice for this run', () {
    // A file where the folder should be makes every write fail.
    file.parent.parent.createSync(recursive: true);
    File(file.parent.path).writeAsStringSync('x');
    final container = start();
    container.read(appPreferencesProvider.notifier).setThemeMode(ThemeMode.dark);
    expect(container.read(appPreferencesProvider).themeMode, ThemeMode.dark);
  });
}
