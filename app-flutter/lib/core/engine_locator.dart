import 'dart:io';

/// Outcome of locating the local Go sidecar binary without crashing.
class EngineLocationResult {
  const EngineLocationResult({
    required this.found,
    this.path,
    this.errorMessage,
    this.searchedPaths = const [],
  });

  final bool found;
  final String? path;
  final String? errorMessage;
  final List<String> searchedPaths;
}

/// Resolves `netpulse-engine.exe` (or `netpulse-engine` on Linux):
///  1. Explicit `NETPULSE_ENGINE_EXE` compile-time define or environment variable
///  2. Sibling binary in `Platform.resolvedExecutable`'s parent directory
class EngineLocator {
  const EngineLocator();

  static const String _definedExe = String.fromEnvironment('NETPULSE_ENGINE_EXE');

  static String get binaryFileName =>
      Platform.isWindows ? 'netpulse-engine.exe' : 'netpulse-engine';

  EngineLocationResult resolve({
    String? overrideExe,
    Map<String, String>? environment,
    String? resolvedExecutable,
    bool Function(String path)? existsCheck,
  }) {
    final env = environment ?? Platform.environment;
    final exists = existsCheck ?? (String p) => File(p).existsSync();
    final searched = <String>[];

    final candidates = <String>[
      if (overrideExe != null && overrideExe.trim().isNotEmpty)
        overrideExe.trim(),
      if (_definedExe.trim().isNotEmpty) _definedExe.trim(),
      if ((env['NETPULSE_ENGINE_EXE'] ?? '').trim().isNotEmpty)
        env['NETPULSE_ENGINE_EXE']!.trim(),
    ];

    final execPath = resolvedExecutable ?? Platform.resolvedExecutable;
    if (execPath.trim().isNotEmpty) {
      final parentDir = File(execPath).parent.path;
      final sep = Platform.pathSeparator;
      candidates.add('$parentDir$sep$binaryFileName');
    }

    for (final candidate in candidates) {
      if (searched.contains(candidate)) {
        continue;
      }
      searched.add(candidate);
      if (exists(candidate)) {
        return EngineLocationResult(
          found: true,
          path: candidate,
          searchedPaths: searched,
        );
      }
    }

    return EngineLocationResult(
      found: false,
      errorMessage:
          'Yerel motor ikilisi ($binaryFileName) bulunamadı. NETPULSE_ENGINE_EXE ortam değişkenini tanımlayın veya $binaryFileName dosyasını uygulama klasörüne yerleştirin.',
      searchedPaths: searched,
    );
  }
}
