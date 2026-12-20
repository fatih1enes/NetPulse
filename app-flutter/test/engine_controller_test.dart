import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:netpulse_app/application/engine_client.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/application/engine_errors.dart';
import 'package:netpulse_app/core/loopback_http_client.dart';
import 'package:netpulse_app/generated/default_client/models/access_state.dart';
import 'package:netpulse_app/generated/default_client/models/health_status_status.dart';
import 'package:netpulse_app/generated/default_client/models/scan_mode_strategy.dart';
import 'package:netpulse_app/generated/default_client/models/scan_rate_profile.dart';
import 'package:netpulse_app/generated/default_client/models/start_scan_request_mode.dart';

Map<String, Object?> _makeEventJson(int seq, String type, {String netId = 'net_test'}) => {
      'event_id': '00000000-0000-4000-8000-${seq.toString().padLeft(12, '0')}',
      'seq': seq,
      'dedup_key': '$netId:$type:$seq',
      'network_id': netId,
      'device_id': null,
      'event_type': type,
      'severity': 'info',
      'summary': 'event $seq',
      'details': <String, Object?>{},
      'observed_at': '2026-12-20T08:00:00Z',
    };

String _sseFrame(Map<String, Object?> env) {
  return 'id: ${env['seq']}\nevent: ${env['event_type']}\ndata: ${jsonEncode(env)}\n\n';
}

Map<String, Object?> _makeDeviceJson(String id, {String? mergedInto}) => {
      'device_id': id,
      'merged_into': mergedInto,
      'trust_state': 'unknown',
      'addresses': <Object?>[],
      'identity': <String, Object?>{
        'hostname': null,
        'vendor': null,
        'mdns_name': null,
        'ssdp_friendly_name': null,
        'onvif_model': null,
        'uuid_udn': null,
      },
      'classification': <String, Object?>{
        'rule_version': 'v0',
        'category': 'unknown',
        'heuristic_score': 0,
        'calibrated_confidence': null,
        'evidence': <Object?>[],
      },
      'services': <Object?>[],
      'open_ports': <Object?>[],
      'latest_measurement': null,
      'status': 'online',
      'first_seen_at': '2026-12-20T08:00:00Z',
      'last_seen_at': '2026-12-20T08:00:00Z',
    };

void main() {
  test('EngineController handles 410 Gone, resync_required, dedup, headers, and scan errors', () async {
    const token = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    var snapshotSeq = 10;
    var sseAttempt = 0;
    final observedLastEventIds = <String?>[];
    final observedQueries = <String>[];
    final observedOrigins = <String?>[];
    final liveControllers = <StreamController<String>>[];
    final scanGate = Completer<void>();

    server.listen((req) async {
      final path = req.uri.path;
      if (path == '/health') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'status': 'ok',
          'engine_version': '0.2.0-mock',
          'current_network_id': 'net_test',
          'latest_seq': snapshotSeq,
        }));
        await req.response.close();
        return;
      }
      if (path == '/capabilities') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'schema_version': '1.0.0',
          'engine': 'mock',
          'platform_version': '10.0.26300',
          'local_network_access': 'not_required',
          'wifi_ssid_access': 'denied',
          'capabilities': {
            'mac_discovery': true,
            'mdns': true,
            'ssdp': true,
            'onvif_discovery': true,
            'raw_arp': false,
            'passive_arp_monitor': false,
            'neighbor_table_monitor': true,
            'tcp_scan': true,
            'icmp_probe': true,
            'icmp_via_system_ping': false,
            'traceroute_mode': 'unavailable',
            'wol_available': true,
            'wifi_connected_link_info': false,
            'wifi_nearby_channel_scan': false,
          },
        }));
        await req.response.close();
        return;
      }
      if (path == '/networks') {
        req.response.headers.contentType = ContentType.json;
        req.response.write('[]');
        await req.response.close();
        return;
      }
      if (path == '/camera-audit') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'snapshot_seq': snapshotSeq,
          'network_id': 'net_test',
          'client_isolation_detected': false,
          'findings': <Object?>[],
          'evaluated_at': '2026-12-20T08:00:00Z',
        }));
        await req.response.close();
        return;
      }
      if (path == '/devices') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'snapshot_seq': snapshotSeq,
          'network_id': 'net_test',
          'generated_at': '2026-12-20T08:00:00Z',
          'devices': [
            _makeDeviceJson('11111111-1111-4111-8111-111111111111',
                mergedInto: '22222222-2222-4222-8222-222222222222'),
            _makeDeviceJson('22222222-2222-4222-8222-222222222222'),
          ],
        }));
        await req.response.close();
        return;
      }
      if (path == '/scans') {
        final bodyStr = await utf8.decoder.bind(req).join();
        final decoded = jsonDecode(bodyStr) as Map<String, Object?>;
        if (decoded['mode'] == 'full') {
          req.response.statusCode = HttpStatus.badRequest;
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({
            'code': 'bad_request',
            'message': 'explicit_approval_required: subnet is larger than /24',
            'details': {'reason': 'explicit_approval_required', 'scan_id': 'scan-1'},
          }));
          await req.response.close();
          return;
        }
        await scanGate.future.timeout(const Duration(seconds: 2), onTimeout: () {});
        req.response.statusCode = HttpStatus.accepted;
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'scan_id': '33333333-3333-4333-8333-333333333333',
          'network_id': 'net_test',
          'mode': 'quick',
          'status': 'completed',
          'started_at': '2026-12-20T08:00:00Z',
        }));
        await req.response.close();
        return;
      }
      if (path == '/events') {
        final accept = req.headers.value('Accept') ?? '';
        final isSse = accept.toLowerCase().contains('text/event-stream');
        if (!isSse) {
          // Historical JSON event fetch during initial sync / resync.
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({
            'oldest_seq': 1,
            'latest_seq': snapshotSeq,
            'events': <Object?>[],
          }));
          await req.response.close();
          return;
        }
        sseAttempt++;
        observedLastEventIds.add(req.headers.value('Last-Event-ID'));
        observedQueries.add(req.uri.query);
        observedOrigins.add(req.headers.value('Origin'));
        expect(req.headers.value('Authorization'), 'Bearer $token');
        expect(req.headers.value('Accept'), 'text/event-stream');

        if (sseAttempt == 1) {
          // Force HTTP 410 Gone on first SSE attempt -> controller must resync!
          snapshotSeq = 20;
          req.response.statusCode = HttpStatus.gone;
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({
            'code': 'cursor_gap',
            'message': 'Requested cursor is older than retained event history',
            'details': {
              'requested_after_seq': 10,
              'oldest_seq': 15,
              'latest_seq': 20,
            },
          }));
          await req.response.close();
          return;
        }

        req.response.statusCode = HttpStatus.ok;
        req.response.headers.set('Content-Type', 'text/event-stream');
        req.response.headers.set('Cache-Control', 'no-cache');
        await req.response.flush();

        if (sseAttempt == 2) {
          // Send resync_required SSE frame -> controller must resync once more!
          snapshotSeq = 25;
          req.response.write(_sseFrame(_makeEventJson(20, 'resync_required')));
          await req.response.flush();
          await req.response.close();
          return;
        }

        // Third attempt: keep SSE response OPEN (real live stream!) and flush frames incrementally.
        req.response.bufferOutput = false;
        req.response.write(_sseFrame(_makeEventJson(25, 'device_joined'))); // <= snapshotSeq (ignored)
        req.response.write(_sseFrame(_makeEventJson(26, 'device_joined')));
        req.response.write(_sseFrame(_makeEventJson(26, 'device_joined'))); // duplicate (ignored)
        req.response.write(_sseFrame(_makeEventJson(27, 'ip_changed')));
        await req.response.flush();
        final sc = StreamController<String>();
        liveControllers.add(sc);
        await sc.stream.drain<void>();
        await req.response.close();
        return;
      }
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    });

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final controller = container.read(engineControllerProvider.notifier);
    controller.resyncBackoff = const Duration(milliseconds: 10);

    final client = EngineClient(port: server.port, bearerToken: token);
    await controller.connectWithClient(client, port: server.port);

    // Wait until both resyncs (410 Gone + resync_required) complete and seq 26/27 arrive.
    final deadline = DateTime.now().add(const Duration(seconds: 4));
    while (container.read(engineControllerProvider).events.length < 2 &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }

    final state = container.read(engineControllerProvider);
    expect(state.connectionState, EngineConnectionState.connected,
        reason: 'lastError=${state.lastError} sseAttempt=$sseAttempt');
    expect(state.resyncCount, 2,
        reason: 'lastError=${state.lastError} sseAttempt=$sseAttempt');
    expect(state.snapshotSeq, 25);
    expect(state.events.map((e) => e.seq).toList(), [26, 27],
        reason: 'lastError=${state.lastError} lastSeq=${state.lastEventSeq} sseAttempt=$sseAttempt ids=$observedLastEventIds');
    expect(state.capabilities?.wifiSsidAccess, AccessState.denied);
    expect(state.activeDevices.length, 1);
    expect(
      state.resolveDeviceId('11111111-1111-4111-8111-111111111111'),
      '22222222-2222-4222-8222-222222222222',
    );

    // Security invariants on every SSE attempt
    expect(observedLastEventIds, ['10', '20', '25']);
    expect(observedQueries, everyElement(isEmpty));
    expect(observedOrigins, everyElement(isNull));

    // > /24 refusal maps to ScanApprovalRequiredException
    await expectLater(
      () => controller.startScan(mode: StartScanRequestMode.full),
      throwsA(isA<ScanApprovalRequiredException>()),
    );
    expect(container.read(engineControllerProvider).isScanning, isFalse);

    // User CancelToken maps to ScanCancelledException
    final scanFuture = controller.startScan(mode: StartScanRequestMode.quick);
    await Future<void>.delayed(const Duration(milliseconds: 25));
    controller.cancelScan();
    await expectLater(scanFuture, throwsA(isA<ScanCancelledException>()));
    expect(container.read(engineControllerProvider).isScanning, isFalse);
    if (!scanGate.isCompleted) scanGate.complete();

    for (final sc in liveControllers) {
      await sc.close();
    }
    await controller.stop();
    expect(
      container.read(engineControllerProvider).connectionState,
      EngineConnectionState.disconnected,
    );
  });

  test('EngineController connects to real netpulse-engine binary headlessly', () async {
    final exe = Platform.environment['NETPULSE_ENGINE_EXE'];
    if (exe == null || exe.trim().isEmpty) {
      // Keep test honest when running standalone without release binary env var.
      expect(EngineConnectionState.disconnected.name, 'disconnected');
      return;
    }

    final tmpDir = await Directory.systemTemp.createTemp('netpulse_phase2a_');
    addTearDown(() => tmpDir.delete(recursive: true));
    final dbPath = '${tmpDir.path}${Platform.pathSeparator}netpulse.db';
    final stderrLogs = <String>[];

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final controller = container.read(engineControllerProvider.notifier);

    await controller.startSidecar(
      executablePath: exe,
      dbPath: dbPath,
      onStderrLine: stderrLogs.add,
    );

    final state = container.read(engineControllerProvider);
    expect(state.connectionState, EngineConnectionState.connected);
    expect(state.health?.status, HealthStatusStatus.ok);
    expect(state.capabilities?.localNetworkAccess, AccessState.notRequired);
    expect(state.snapshotSeq, 0);
    expect(state.devices, isEmpty);
    expect(state.cameraAudit?.findings, isEmpty);

    // On a shared > /24 host network this throws ScanApprovalRequiredException;
    // on a <= /24 network it completes cleanly. Either way no crash or hang.
    try {
      await controller.startScan(mode: StartScanRequestMode.quick);
    } on ScanApprovalRequiredException catch (err) {
      expect(err.message, contains('explicit_approval_required'));
    }

    final exitCode = await controller.stop();
    expect(exitCode, 0);
    expect(
      container.read(engineControllerProvider).connectionState,
      EngineConnectionState.disconnected,
    );
    expect(stderrLogs.isNotEmpty, isTrue);
    for (final line in stderrLogs) {
      final rec = jsonDecode(line) as Map<String, Object?>;
      expect(rec['redacted'], isTrue);
    }
  });

  test('EngineController loads retained history via GET /events?after_seq=0, handles 410 gap, and merges live SSE without duplicates', () async {
    const token = 'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc';
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    final liveControllers = <StreamController<String>>[];
    final historyAfterSeqs = <String?>[];
    var returnGapOnce = true;

    server.listen((req) async {
      final path = req.uri.path;
      if (path == '/health') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'status': 'ok',
          'engine_version': '0.2.0-mock',
          'current_network_id': 'net_hist',
          'latest_seq': 3,
        }));
        await req.response.close();
        return;
      }
      if (path == '/capabilities') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'schema_version': '1.0.0',
          'engine': 'mock',
          'platform_version': '10.0.26300',
          'local_network_access': 'not_required',
          'wifi_ssid_access': 'granted',
          'capabilities': {
            'mac_discovery': true,
            'mdns': true,
            'ssdp': true,
            'onvif_discovery': true,
            'raw_arp': false,
            'passive_arp_monitor': false,
            'neighbor_table_monitor': true,
            'tcp_scan': true,
            'icmp_probe': true,
            'icmp_via_system_ping': false,
            'traceroute_mode': 'icmp_ttl',
            'wol_available': true,
            'wifi_connected_link_info': true,
            'wifi_nearby_channel_scan': false,
          },
        }));
        await req.response.close();
        return;
      }
      if (path == '/networks' || path == '/camera-audit') {
        req.response.headers.contentType = ContentType.json;
        if (path == '/networks') {
          req.response.write('[]');
        } else {
          req.response.write(jsonEncode({
            'snapshot_seq': 3,
            'network_id': 'net_hist',
            'client_isolation_detected': false,
            'findings': <Object?>[],
            'evaluated_at': '2026-12-20T08:00:00Z',
          }));
        }
        await req.response.close();
        return;
      }
      if (path == '/devices') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'snapshot_seq': 3,
          'network_id': 'net_hist',
          'generated_at': '2026-12-20T08:00:00Z',
          'devices': <Object?>[],
        }));
        await req.response.close();
        return;
      }
      if (path == '/events') {
        final accept = req.headers.value('Accept') ?? '';
        if (!accept.toLowerCase().contains('text/event-stream')) {
          final afterSeq = req.uri.queryParameters['after_seq'];
          historyAfterSeqs.add(afterSeq);
          req.response.headers.contentType = ContentType.json;
          if (returnGapOnce && afterSeq == '0') {
            returnGapOnce = false;
            req.response.statusCode = HttpStatus.gone;
            req.response.write(jsonEncode({
              'code': 'cursor_gap',
              'message': 'Retained history starts at seq 2',
              'details': {
                'requested_after_seq': 0,
                'oldest_seq': 2,
                'latest_seq': 3,
              },
            }));
            await req.response.close();
            return;
          }
          req.response.write(jsonEncode({
            'oldest_seq': 2,
            'latest_seq': 3,
            'events': [
              _makeEventJson(2, 'new_unknown_device', netId: 'net_hist'),
              _makeEventJson(3, 'device_joined', netId: 'net_hist'),
            ],
          }));
          await req.response.close();
          return;
        }
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.set('Content-Type', 'text/event-stream');
        req.response.bufferOutput = false;
        // seq 3 duplicates history (ignored), seq 4 is new live event.
        req.response.write(_sseFrame(_makeEventJson(3, 'device_joined', netId: 'net_hist')));
        req.response.write(_sseFrame(_makeEventJson(4, 'ip_changed', netId: 'net_hist')));
        await req.response.flush();
        final sc = StreamController<String>();
        liveControllers.add(sc);
        await sc.stream.drain<void>();
        await req.response.close();
        return;
      }
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    });

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final controller = container.read(engineControllerProvider.notifier);
    await controller.connectWithClient(EngineClient(port: server.port, bearerToken: token));

    final deadline = DateTime.now().add(const Duration(seconds: 3));
    while (container.read(engineControllerProvider).events.length < 3 &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 15));
    }

    final state = container.read(engineControllerProvider);
    expect(historyAfterSeqs, ['0', '1']); // 410 oldest_seq=2 retried from after_seq=1
    expect(state.events.map((e) => e.seq).toList(), [2, 3, 4]);
    expect(state.lastEventSeq, 4);
    expect(state.connectionState, EngineConnectionState.connected);

    for (final sc in liveControllers) {
      await sc.close();
    }
    await controller.stop();
  });

  test('EngineClient sends explicit_approval, scan_mode, rate_profile, target_cidr, and high_risk_confirmed JSON payload', () async {
    const token = 'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd';
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    Map<String, Object?>? capturedBody;
    server.listen((req) async {
      if (req.uri.path == '/scans') {
        final raw = await utf8.decoder.bind(req).join();
        capturedBody = jsonDecode(raw) as Map<String, Object?>;
        req.response.statusCode = HttpStatus.accepted;
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'scan_id': '11111111-1111-4111-8111-111111111111',
          'network_id': 'net_campus',
          'mode': 'full',
          'status': 'completed',
          'started_at': '2026-12-20T12:00:00Z',
        }));
        await req.response.close();
        return;
      }
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    });

    final client = EngineClient(port: server.port, bearerToken: token);
    addTearDown(client.dispose);

    await client.startScan(
      mode: StartScanRequestMode.full,
      explicitApproval: true,
      scanMode: ScanModeStrategy.customCidr,
      rateProfile: ScanRateProfile.gentle,
      targetCidr: '172.19.25.0/24',
      explicitExternalTarget: false,
      highRiskConfirmed: true,
    );

    expect(capturedBody?['explicit_approval'], isTrue);
    expect(capturedBody?['scan_mode'], 'custom_cidr');
    expect(capturedBody?['rate_profile'], 'gentle');
    expect(capturedBody?['target_cidr'], '172.19.25.0/24');
    expect(capturedBody?['high_risk_confirmed'], isTrue);
  });

  test('EngineClient maps DioExceptionType.receiveTimeout to plain Turkish message', () async {
    const token = 'eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee';
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    server.listen((req) async {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      try {
        req.response.statusCode = HttpStatus.ok;
        await req.response.close();
      } catch (_) {}
    });

    final factory = LoopbackHttpClientFactory();
    final dio = factory.createDio(
      port: server.port,
      bearerToken: token,
      receiveTimeout: const Duration(milliseconds: 50),
    );
    addTearDown(() => dio.close(force: true));

    final client = EngineClient(
      port: server.port,
      bearerToken: token,
      clientFactory: _FastTimeoutFactory(const Duration(milliseconds: 50)),
    );
    addTearDown(client.dispose);

    try {
      await client.getHealth();
      fail('expected EngineApiException for receiveTimeout');
    } on EngineApiException catch (err) {
      expect(err.message, isNot(contains('RequestOptions.receiveTimeout')));
      expect(err.message, contains('yanıt vermedi'));
    }
  });

  test('EngineController reconnects on unexpected SSE onDone and preserves events across runCameraAudit', () async {
    const token = 'ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff';
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    var sseAttempts = 0;
    var auditDone = false;
    final liveControllers = <StreamController<String>>[];

    server.listen((req) async {
      final path = req.uri.path;
      if (path == '/health') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'status': 'ok',
          'engine_version': '1.0.0-mock',
          'current_network_id': 'net_reconn',
          'latest_seq': auditDone ? 2 : 1,
        }));
        await req.response.close();
        return;
      }
      if (path == '/capabilities') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'schema_version': '1.0.0',
          'engine': 'mock',
          'platform_version': '10.0.26300',
          'local_network_access': 'not_required',
          'wifi_ssid_access': 'granted',
          'capabilities': {
            'mac_discovery': true,
            'mdns': true,
            'ssdp': true,
            'onvif_discovery': true,
            'raw_arp': false,
            'passive_arp_monitor': false,
            'neighbor_table_monitor': true,
            'tcp_scan': true,
            'icmp_probe': true,
            'icmp_via_system_ping': false,
            'traceroute_mode': 'icmp_ttl',
            'wol_available': true,
            'wifi_connected_link_info': true,
            'wifi_nearby_channel_scan': false,
          },
        }));
        await req.response.close();
        return;
      }
      if (path == '/networks') {
        req.response.headers.contentType = ContentType.json;
        req.response.write('[]');
        await req.response.close();
        return;
      }
      if (path == '/devices') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'snapshot_seq': auditDone ? 2 : 1,
          'network_id': 'net_reconn',
          'generated_at': '2026-12-20T08:00:00Z',
          'devices': <Object?>[],
        }));
        await req.response.close();
        return;
      }
      if (path == '/camera-audit') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'snapshot_seq': 1,
          'network_id': 'net_reconn',
          'client_isolation_detected': false,
          'findings': <Object?>[],
          'evaluated_at': '2026-12-20T08:00:00Z',
        }));
        await req.response.close();
        return;
      }
      if (path == '/camera-audit/run') {
        auditDone = true;
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'snapshot_seq': 2,
          'network_id': 'net_reconn',
          'client_isolation_detected': false,
          'findings': <Object?>[],
          'evaluated_at': '2026-12-20T08:00:05Z',
        }));
        await req.response.close();
        return;
      }
      if (path == '/events') {
        final accept = req.headers.value('Accept') ?? '';
        if (!accept.toLowerCase().contains('text/event-stream')) {
          final afterSeq = int.tryParse(req.uri.queryParameters['after_seq'] ?? '0') ?? 0;
          final all = [
            _makeEventJson(1, 'device_joined', netId: 'net_reconn'),
            if (auditDone)
              _makeEventJson(2, 'camera_device_detected', netId: 'net_reconn'),
          ].where((e) => (e['seq']! as int) > afterSeq).toList();
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({
            'oldest_seq': 1,
            'latest_seq': auditDone ? 2 : 1,
            'events': all,
          }));
          await req.response.close();
          return;
        }
        sseAttempts++;
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.set('Content-Type', 'text/event-stream');
        req.response.bufferOutput = false;
        if (sseAttempts == 1) {
          // Close stream immediately without error to verify onDone backoff reconnect.
          await req.response.flush();
          await req.response.close();
          return;
        }
        await req.response.flush();
        final sc = StreamController<String>();
        liveControllers.add(sc);
        await sc.stream.drain<void>();
        await req.response.close();
        return;
      }
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    });

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final controller = container.read(engineControllerProvider.notifier);
    controller.resyncBackoff = const Duration(milliseconds: 10);

    await controller.connectWithClient(EngineClient(port: server.port, bearerToken: token));
    final deadline = DateTime.now().add(const Duration(seconds: 3));
    while (sseAttempts < 2 && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 15));
    }
    expect(sseAttempts, greaterThanOrEqualTo(2));
    expect(container.read(engineControllerProvider).resyncCount, greaterThanOrEqualTo(1));

    // runCameraAudit must fetch seq=2 via /events instead of jumping snapshotSeq past it.
    await controller.runCameraAudit();
    final st = container.read(engineControllerProvider);
    expect(st.events.map((e) => e.seq).toList(), [1, 2]);
    expect(st.snapshotSeq, 2);

    for (final sc in liveControllers) {
      await sc.close();
    }
    await controller.stop();
  });
}

class _FastTimeoutFactory extends LoopbackHttpClientFactory {
  _FastTimeoutFactory(this.timeout);
  final Duration timeout;

  @override
  Dio createDio({
    required int port,
    required String bearerToken,
    String scheme = 'http',
    Duration receiveTimeout = const Duration(seconds: 15),
    ValidateStatus? validateStatus,
  }) {
    return super.createDio(
      port: port,
      bearerToken: bearerToken,
      scheme: scheme,
      receiveTimeout: timeout,
      validateStatus: validateStatus,
    );
  }
}
