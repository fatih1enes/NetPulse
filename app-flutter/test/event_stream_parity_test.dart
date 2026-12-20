import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:netpulse_app/core/event_stream_codec.dart';
import 'package:netpulse_app/generated/default_client/models/camera_audit_finding.dart';
import 'package:netpulse_app/generated/default_client/models/camera_audit_finding_source_layer.dart';
import 'package:netpulse_app/generated/default_client/models/capabilities.dart';
import 'package:netpulse_app/generated/default_client/models/device.dart';
import 'package:netpulse_app/generated/default_client/models/device_snapshot.dart';
import 'package:netpulse_app/generated/default_client/models/error_response.dart';
import 'package:netpulse_app/generated/default_client/models/error_response_code.dart';
import 'package:netpulse_app/generated/default_client/models/event_type.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile_identity_confidence.dart';

String _readFixture(String sub, String name) {
  return File('../contracts/examples/$sub/$name').readAsStringSync();
}

void main() {
  const codec = EventStreamCodec();

  group('Contract example parity (valid)', () {
    test('parses Device, DeviceSnapshot, CameraAuditFinding, NetworkProfile, Capabilities', () {
      final device = Device.fromJson(
        jsonDecode(_readFixture('valid', 'device_camera.json')) as Map<String, Object?>,
      );
      expect(device.classification.calibratedConfidence, isNull);
      expect(device.mergedInto, isNull);

      final snapshot = DeviceSnapshot.fromJson(
        jsonDecode(_readFixture('valid', 'device_snapshot_basic.json')) as Map<String, Object?>,
      );
      expect(snapshot.snapshotSeq, 41);
      expect(snapshot.devices.single.latestMeasurement, isNull);

      final finding = CameraAuditFinding.fromJson(
        jsonDecode(_readFixture('valid', 'camera_audit_finding_lan.json')) as Map<String, Object?>,
      );
      expect(finding.sourceLayer, CameraAuditFindingSourceLayer.lan);
      expect(finding.calibratedConfidence, isNull);
      expect(finding.mac, isNull);

      final net = NetworkProfile.fromJson(
        jsonDecode(_readFixture('valid', 'network_profile_wifi_denied.json')) as Map<String, Object?>,
      );
      expect(net.ssidHmac, isNull);
      expect(net.gatewayIpv6, isNull);
      expect(net.identityConfidence, NetworkProfileIdentityConfidence.low);

      final caps = Capabilities.fromJson(
        jsonDecode(_readFixture('valid', 'capabilities_windows_denied.json')) as Map<String, Object?>,
      );
      expect(caps.wifiSsidAccess.toJson(), 'denied');
    });

    test('round-trips EventEnvelope SSE frames and handles snapshot_seq filtering', () {
      final evJoined = codec.decodeEnvelope(_readFixture('valid', 'event_envelope_device_joined.json'));
      final evCam = codec.decodeEnvelope(_readFixture('valid', 'event_envelope_camera_detected.json'));
      final evResync = codec.decodeEnvelope(_readFixture('valid', 'event_envelope_resync_required.json'));

      final stream = [
        codec.formatSseFrame(evJoined),
        codec.formatSseFrame(evCam),
        codec.formatSseFrame(evResync),
      ].join();

      final parsed = codec.parseSseStream(stream);
      expect(parsed.map((e) => e.seq).toList(), [42, 43, 50]);
      expect(parsed[2].eventType, EventType.resyncRequired);
      expect(codec.requiresResync(parsed[2]), isTrue);

      final afterSnapshot = codec.filterAfterSnapshot(parsed, 42);
      expect(afterSnapshot.map((e) => e.seq).toList(), [43, 50]);
    });

    test('maps HTTP 410 Gone cursor_gap to StreamSyncAction.resyncRequired', () {
      final body = _readFixture('valid', 'error_response_cursor_gap.json');
      final err = ErrorResponse.fromJson(jsonDecode(body) as Map<String, Object?>);
      expect(err.code, ErrorResponseCode.cursorGap);
      expect(
        codec.handleHistoryStatus(410, body: body),
        StreamSyncAction.resyncRequired,
      );
      expect(
        codec.handleHistoryStatus(200),
        StreamSyncAction.continueStream,
      );
    });
  });

  group('Contract example parity (invalid rejected)', () {
    test('rejects invalid EventEnvelope and missing snapshot_seq', () {
      expect(
        () => codec.decodeEnvelope(_readFixture('invalid', 'event_envelope_invalid_type_and_seq.json')),
        throwsA(anything),
      );
      expect(
        () => DeviceSnapshot.fromJson(
          jsonDecode(_readFixture('invalid', 'device_snapshot_missing_seq.json')) as Map<String, Object?>,
        ),
        throwsA(anything),
      );
      expect(
        () => CameraAuditFinding.fromJson(
          jsonDecode(_readFixture('invalid', 'camera_audit_finding_future_layer.json')) as Map<String, Object?>,
        ),
        throwsA(anything),
      );
    });
  });
}
