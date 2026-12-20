import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// Thrown when a second NetPulse instance attempts to start while another holds the lock.
class SidecarAlreadyRunningException implements Exception {
  const SidecarAlreadyRunningException([
    this.message = 'NetPulse zaten çalışıyor. Açık olan diğer pencereyi kapatıp tekrar deneyin.',
  ]);

  final String message;

  @override
  String toString() => message;
}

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
    Duration readyTimeout = const Duration(seconds: 25),
  }) async {
    if (_process != null) {
      throw StateError('Motor zaten çalışıyor.');
    }
    final token = generateBearerToken();
    final appDir = File(executablePath).parent.path;
    final proc = await Process.start(
      executablePath,
      const <String>['--sidecar'],
      workingDirectory: appDir.isNotEmpty ? appDir : null,
      runInShell: false,
    );
    _process = proc;
    _sessionToken = token;

    String? lastStderrLine;
    _stderrSub = proc.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
      final trimmed = line.trim();
      if (trimmed.isNotEmpty) {
        lastStderrLine = trimmed;
      }
      onStderrLine?.call(line);
    });

    final handshake = jsonEncode(<String, Object?>{
      'token': token,
      'db_path': ?dbPath,
    });
    // Prevent unhandled async Broken pipe errors on POSIX if the child exits
    // before consuming stdin (e.g. instant exit code 3 already_running).
    unawaited(proc.stdin.done.catchError((Object _) {}));

    try {
      try {
        proc.stdin.writeln(handshake);
        await proc.stdin.flush();
      } catch (_) {
        // Child may have exited before reading stdin; inspect stdout/exitCode below.
      }

      final firstLine = await proc.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .cast<String?>()
          .firstWhere((_) => true, orElse: () => null)
          .timeout(readyTimeout);

      if (firstLine == null) {
        final exitCode = await stop();
        if (exitCode == 3 || (lastStderrLine?.contains('already_running') ?? false)) {
          throw const SidecarAlreadyRunningException();
        }
        final detail = lastStderrLine != null ? ' — $lastStderrLine' : '';
        throw StateError(
          'Motor hazır sinyali vermeden kapandı (çıkış kodu: $exitCode)$detail',
        );
      }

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
      await _stderrSub?.cancel();
      _stderrSub = null;
      _readyInfo = null;
      return 0;
    }
    _process = null;
    var exitCode = -1;
    try {
      try {
        await proc.stdin.close();
      } catch (_) {
        // Process may already have terminated.
      }
      try {
        exitCode = await proc.exitCode.timeout(gracePeriod);
      } on TimeoutException {
        proc.kill(ProcessSignal.sigterm);
        try {
          exitCode = await proc.exitCode.timeout(const Duration(seconds: 2));
        } on TimeoutException {
          proc.kill(ProcessSignal.sigkill);
          exitCode = -1;
        }
      }
    } finally {
      await _stderrSub?.cancel();
      _stderrSub = null;
      _readyInfo = null;
    }
    return exitCode;
  }
}
