import 'dart:io';

/// Writes an exported text file (JSON or CSV) inside NetPulse's local `exports/`
/// directory without exposing `dart:io` or OS paths directly to feature screens.
Future<String> writeLocalExportFile({
  required String prefix,
  required String extension,
  required String contents,
}) async {
  final base = Platform.environment['LOCALAPPDATA'] ??
      Platform.environment['XDG_DATA_HOME'] ??
      Directory.systemTemp.path;
  final dir = Directory(
    '$base${Platform.pathSeparator}NetPulse${Platform.pathSeparator}exports',
  );
  await dir.create(recursive: true);
  final ts = DateTime.now()
      .toUtc()
      .toIso8601String()
      .replaceAll(':', '-')
      .replaceAll('.', '-');
  final file = File('${dir.path}${Platform.pathSeparator}$prefix-$ts.$extension');
  await file.writeAsString(contents, flush: true);
  return file.path;
}
