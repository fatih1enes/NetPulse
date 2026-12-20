import 'dart:convert';

/// Shared structured JSON log formatter matching Go `log/slog` schema:
/// `ts`, `level`, `component`, `event`, `msg`, `error_code`, `redacted`.
class JsonLogger {
  JsonLogger({
    required this.component,
    Iterable<String> secrets = const [],
    void Function(String line)? sink,
  })  : _secrets = secrets
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList(growable: false),
        _sink = sink ?? _noopSink;

  final String component;
  final List<String> _secrets;
  final void Function(String line) _sink;

  static void _noopSink(String _) {}

  static final RegExp _sensitiveKeyPattern = RegExp(
    r'token|authorization|secret|password|webhook|bearer',
    caseSensitive: false,
  );

  String formatLine({
    required String level,
    required String event,
    required String msg,
    String errorCode = '',
    Map<String, Object?> extra = const {},
    DateTime? timestamp,
  }) {
    final record = <String, Object?>{
      'ts': (timestamp ?? DateTime.now()).toUtc().toIso8601String(),
      'level': level.toLowerCase(),
      'component': component,
      'event': event,
      'msg': _redactString(msg),
      'error_code': errorCode,
      'redacted': true,
    };
    for (final entry in extra.entries) {
      if (_sensitiveKeyPattern.hasMatch(entry.key)) {
        record[entry.key] = '[REDACTED]';
      } else if (entry.value is String) {
        record[entry.key] = _redactString(entry.value as String);
      } else {
        record[entry.key] = entry.value;
      }
    }
    return jsonEncode(record);
  }

  void info(
    String event,
    String msg, {
    String errorCode = '',
    Map<String, Object?> extra = const {},
  }) {
    _sink(
      formatLine(
        level: 'info',
        event: event,
        msg: msg,
        errorCode: errorCode,
        extra: extra,
      ),
    );
  }

  void error(
    String event,
    String msg, {
    String errorCode = 'error',
    Map<String, Object?> extra = const {},
  }) {
    _sink(
      formatLine(
        level: 'error',
        event: event,
        msg: msg,
        errorCode: errorCode,
        extra: extra,
      ),
    );
  }

  String _redactString(String input) {
    var out = input;
    for (final secret in _secrets) {
      if (out.contains(secret)) {
        out = out.replaceAll(secret, '[REDACTED]');
      }
    }
    return out;
  }
}
