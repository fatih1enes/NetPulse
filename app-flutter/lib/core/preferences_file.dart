import 'dart:convert';
import 'dart:io';

import 'package:netpulse_app/core/app_preferences.dart';

/// Keeps [AppPreferences] in a small JSON file. A missing or damaged file means defaults,
/// and a failed write only means the choice is not remembered.
class FileAppPreferencesStore implements AppPreferencesStore {
  FileAppPreferencesStore(this.file);

  /// The store in the user's NetPulse folder, or null where there is no such folder.
  static FileAppPreferencesStore? forCurrentUser() {
    final env = Platform.environment;
    final home = env['HOME'];
    final base = env['LOCALAPPDATA'] ??
        env['XDG_CONFIG_HOME'] ??
        (home == null ? null : '$home/.config');
    if (base == null || base.isEmpty) return null;
    final sep = Platform.pathSeparator;
    return FileAppPreferencesStore(
      File('$base${sep}NetPulse${sep}preferences.json'),
    );
  }

  final File file;

  @override
  AppPreferences load() {
    try {
      final json = jsonDecode(file.readAsStringSync());
      if (json is Map<String, dynamic>) return AppPreferences.fromJson(json);
    } on FileSystemException {
      // Not saved yet, or unreadable.
    } on FormatException {
      // Damaged file.
    }
    return const AppPreferences();
  }

  @override
  void save(AppPreferences preferences) {
    try {
      file.parent.createSync(recursive: true);
      // Written aside first, so an interrupted write cannot damage the saved file.
      File('${file.path}.tmp')
        ..writeAsStringSync(jsonEncode(preferences.toJson()), flush: true)
        ..renameSync(file.path);
    } on FileSystemException {
      // The choice still applies to this run.
    }
  }
}
