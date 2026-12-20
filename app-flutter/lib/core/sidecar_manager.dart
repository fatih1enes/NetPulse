import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// Parsed ready payload emitted as the sole line on the sidecar's stdout.
class SidecarReadyInfo {
  const SidecarReadyInfo({
    required this.port,
    required this.pid,
  });

  final int port;
  final int pid;
}

/// Manages a v1.0 Go sidecar process:
/// - Generates a 256-bit session Bearer token and delivers it ONLY via stdin JSON.
/// - Reads strictly one ready JSON line from stdout (fails if logs leak to stdout).
/// - Drains stderr independently.
class SidecarManager {
  SidecarManager({
    required this.executablePath,
    this.onStderrLine,
  });

  final String executablePath;
  final void Function(String line)? onStderrLine;

  Process? _process;
  StreamSubscription<String>? _stderrSub;
  String? _sessionToken;
  SidecarReadyInfo? _readyInfo;

  String? get sessionToken => _sessionToken;
  SidecarReadyInfo? get readyInfo => _readyInfo;

  /// Generates a 256-bit (32-byte) hex-encoded session token using Random.secure().
  static String generateBearerToken() {
    final rng = Random.secure();
    final bytes = List<int>.generate(32, (_) => rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Parses and strictly validates the sole stdout ready JSON line.
  static SidecarReadyInfo parseReadyLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Sidecar stdout ready line was empty');
    }
    final decoded = jsonDecode(trimmed);
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('Sidecar stdout line must be a JSON object');
    }
    if (decoded['event'] != 'ready') {
      throw FormatException(
        'Unexpected stdout output from sidecar (log leak?): $trimmed',
      );
    }
    final port = decoded['port'];
    final pid = decoded['pid'];
    if (port is! int || port <= 0 || port > 65535 || pid is! int || pid <= 0) {
      throw FormatException('Invalid ready payload: $trimmed');
    }
    return SidecarReadyInfo(port: port, pid: pid);
  }

  Future<SidecarReadyInfo> start({
    String? dbPath,
    Duration readyTimeout = const Duration(seconds: 5),
  }) async {
    if (_process != null) {
      throw StateError('Sidecar is already running');
    }
    final token = generateBearerToken();
    final proc = await Process.start(
      executablePath,
      const <String>['--sidecar'],
      runInShell: false,
    );
    _process = proc;
    _sessionToken = token;

    _stderrSub = proc.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) => onStderrLine?.call(line));

    final handshake = jsonEncode(<String, Object?>{
      'token': token,
      'db_path': ?dbPath,
    });
    proc.stdin.writeln(handshake);
    await proc.stdin.flush();

    try {
      final firstLine = await proc.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .first
          .timeout(readyTimeout);
      final ready = parseReadyLine(firstLine);
      _readyInfo = ready;
      return ready;
    } catch (err) {
      await stop();
      rethrow;
    }
  }

  Future<int> stop({Duration gracePeriod = const Duration(seconds: 3)}) async {
    final proc = _process;
    if (proc == null) {
      return 0;
    }
    _process = null;
    try {
      await proc.stdin.close();
    } catch (_) {
      // Process may already have terminated.
    }
    int exitCode;
    try {
      exitCode = await proc.exitCode.timeout(gracePeriod);
    } on TimeoutException {
      proc.kill(ProcessSignal.sigterm);
      exitCode = await proc.exitCode.timeout(const Duration(seconds: 2));
    }
    await _stderrSub?.cancel();
    _stderrSub = null;
    _readyInfo = null;
    return exitCode;
  }
}
