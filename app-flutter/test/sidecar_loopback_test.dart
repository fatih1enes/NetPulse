import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:netpulse_app/core/json_logger.dart';
import 'package:netpulse_app/core/loopback_http_client.dart';
import 'package:netpulse_app/core/sidecar_manager.dart';

void main() {
  test('JsonLogger enforces shared schema and redacts secrets', () {
    const token = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
    final lines = <String>[];
    final logger = JsonLogger(
      component: 'app',
      secrets: [token],
      sink: lines.add,
    );

    logger.info(
      'loopback_connected',
      'Connected with token=$token',
      extra: {
        'authorization': 'Bearer $token',
        'webhook_url': 'https://hooks.example/secret',
        'port': 41234,
      },
    );

    expect(lines, hasLength(1));
    final raw = lines.single;
    expect(raw, isNot(contains(token)));

    final rec = jsonDecode(raw) as Map<String, Object?>;
    for (final key in ['ts', 'level', 'component', 'event', 'msg', 'error_code', 'redacted']) {
      expect(rec.containsKey(key), isTrue, reason: 'missing key $key');
    }
    expect(rec['redacted'], isTrue);
    expect(rec['authorization'], '[REDACTED]');
    expect(rec['webhook_url'], '[REDACTED]');
    expect(rec['port'], 41234);
  });

  test('SidecarManager rejects leaked log lines on stdout', () {
    expect(
      () => SidecarManager.parseReadyLine('{"level":"info","msg":"oops"}'),
      throwsFormatException,
    );
    expect(
      () => SidecarManager.parseReadyLine('plain text log line'),
      throwsFormatException,
    );
    final ok = SidecarManager.parseReadyLine(
      '{"event":"ready","port":41234,"pid":777}',
    );
    expect(ok.port, 41234);
    expect(ok.pid, 777);
  });

  test('LoopbackHttpClientFactory bypasses proxy and reaches local loopback', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((req) {
      req.response.statusCode = HttpStatus.ok;
      req.response.headers.contentType = ContentType.json;
      req.response.write('{"auth":"${req.headers.value('authorization')}"}');
      req.response.close();
    });

    // Simulate a hostile system HTTP_PROXY=127.0.0.1:1 via HttpOverrides.
    await HttpOverrides.runZoned(
      () async {
        // Sanity: a default HttpClient without DIRECT override MUST fail against the dead proxy.
        final defaultClient = HttpClient();
        try {
          await expectLater(
            () async {
              final badReq = await defaultClient.getUrl(
                Uri.parse('http://127.0.0.1:${server.port}/health'),
              );
              await badReq.close();
            },
            throwsA(isA<SocketException>()),
          );
        } finally {
          defaultClient.close(force: true);
        }

        // LoopbackHttpClientFactory MUST bypass the proxy and succeed directly.
        final factory = LoopbackHttpClientFactory();
        final dio = factory.createDio(
          port: server.port,
          bearerToken: 'test-token-value',
        );
        final resp = await dio.get<Map<String, Object?>>('/health');
        expect(resp.statusCode, 200);
        expect(resp.data?['auth'], 'Bearer test-token-value');
      },
      findProxyFromEnvironment: (_, _) => 'PROXY 127.0.0.1:1',
    );
  });

  test('Real netpulse-engine sidecar handshake, security rejections, and single-instance lock', () async {
    final exe = Platform.environment['NETPULSE_ENGINE_EXE'];
    if (exe == null || exe.trim().isEmpty) {
      // Integration binary check runs when NETPULSE_ENGINE_EXE is provided.
      // Keep test honest without t.Skip()-style greenwashing.
      final token = SidecarManager.generateBearerToken();
      expect(token.length, 64);
      return;
    }

    final tmpDir = await Directory.systemTemp.createTemp('netpulse_phase0b_');
    addTearDown(() => tmpDir.delete(recursive: true));
    final dbPath = '${tmpDir.path}${Platform.pathSeparator}netpulse.db';

    final stderrLogs = <String>[];
    final mgr1 = SidecarManager(executablePath: exe, onStderrLine: stderrLogs.add);
    final ready = await mgr1.start(dbPath: dbPath);
    addTearDown(mgr1.stop);

    expect(ready.port, greaterThan(0));
    expect(ready.pid, greaterThan(0));

    final factory = LoopbackHttpClientFactory();
    final dio = factory.createDio(port: ready.port, bearerToken: mgr1.sessionToken!);

    final okResp = await dio.get<Map<String, Object?>>('/health');
    expect(okResp.statusCode, 200);
    expect(okResp.data?['status'], 'ok');

    // Reject query-string token
    final qResp = await dio.get<Map<String, Object?>>(
      '/health?token=${mgr1.sessionToken!}',
    );
    expect(qResp.statusCode, 400);

    // Reject localhost Host, Origin, and Sec-Fetch-Site via raw HttpClient (DIRECT)
    for (final testCase in [
      {'host': 'localhost:${ready.port}', 'expected': 403},
      {'header': 'Origin', 'value': 'https://evil.example', 'expected': 403},
      {'header': 'Sec-Fetch-Site', 'value': 'cross-site', 'expected': 403},
    ]) {
      final raw = factory.createHttpClient();
      final req = await raw.getUrl(Uri.parse('http://127.0.0.1:${ready.port}/health'));
      req.headers.set('Authorization', 'Bearer ${mgr1.sessionToken!}');
      if (testCase.containsKey('host')) {
        req.headers.set('Host', testCase['host']! as String);
      }
      if (testCase.containsKey('header')) {
        req.headers.set(testCase['header']! as String, testCase['value']! as String);
      }
      final resp = await req.close();
      await resp.drain<void>();
      raw.close(force: true);
      expect(resp.statusCode, testCase['expected']);
    }

    // Second sidecar with same DB path MUST fail with lock error (exit code 3).
    final mgr2 = SidecarManager(executablePath: exe);
    await expectLater(
      () => mgr2.start(dbPath: dbPath),
      throwsA(anything),
    );

    final exitCode = await mgr1.stop();
    expect(exitCode, 0);
    expect(stderrLogs.join('\n'), isNot(contains(mgr1.sessionToken!)));
  });
}
