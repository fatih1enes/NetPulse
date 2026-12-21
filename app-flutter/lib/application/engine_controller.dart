import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:netpulse_app/application/engine_client.dart';
import 'package:netpulse_app/application/engine_errors.dart';
import 'package:netpulse_app/application/network_scope.dart';
import 'package:netpulse_app/core/event_stream_codec.dart';
import 'package:netpulse_app/core/loopback_http_client.dart';
import 'package:netpulse_app/core/sidecar_manager.dart';
import 'package:netpulse_app/generated/default_client/models/activity_kind.dart';
import 'package:netpulse_app/generated/default_client/models/activity_progress.dart';
import 'package:netpulse_app/generated/default_client/models/camera_audit_layer.dart';
import 'package:netpulse_app/generated/default_client/models/camera_audit_report.dart';
import 'package:netpulse_app/generated/default_client/models/capabilities.dart';
import 'package:netpulse_app/generated/default_client/models/cleanup_stale_devices_report.dart';
import 'package:netpulse_app/generated/default_client/models/delete_device_response.dart';
import 'package:netpulse_app/generated/default_client/models/delete_network_report.dart';
import 'package:netpulse_app/generated/default_client/models/device.dart';
import 'package:netpulse_app/generated/default_client/models/dns_record_type.dart';
import 'package:netpulse_app/generated/default_client/models/dns_tool_report.dart';
import 'package:netpulse_app/generated/default_client/models/event_envelope.dart';
import 'package:netpulse_app/generated/default_client/models/health_status.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile.dart';
import 'package:netpulse_app/generated/default_client/models/ping_tool_report.dart';
import 'package:netpulse_app/generated/default_client/models/port_scan_tool_report.dart';
import 'package:netpulse_app/generated/default_client/models/purge_preview.dart';
import 'package:netpulse_app/generated/default_client/models/purge_report.dart';
import 'package:netpulse_app/generated/default_client/models/reset_storage_report.dart';
import 'package:netpulse_app/generated/default_client/models/scan_job_status.dart';
import 'package:netpulse_app/generated/default_client/models/scan_mode_strategy.dart';
import 'package:netpulse_app/generated/default_client/models/scan_progress.dart';
import 'package:netpulse_app/generated/default_client/models/scan_rate_profile.dart';
import 'package:netpulse_app/generated/default_client/models/start_scan_request_mode.dart';
import 'package:netpulse_app/generated/default_client/models/traceroute_tool_report.dart';
import 'package:netpulse_app/generated/default_client/models/trust_state.dart';
import 'package:netpulse_app/generated/default_client/models/wol_tool_report.dart';

enum EngineConnectionState {
  disconnected,
  starting,
  connected,
  resyncing,
  error,
}

class EngineState {
  const EngineState({
    this.connectionState = EngineConnectionState.disconnected,
    this.port,
    this.pid,
    this.health,
    this.capabilities,
    this.networks = const [],
    this.devices = const [],
    this.cameraAudit,
    this.events = const [],
    this.snapshotSeq = 0,
    this.lastEventSeq = 0,
    this.isScanning = false,
    this.scanProgress,
    this.resyncCount = 0,
    this.lastError,
    this.scanNote,
  });

  final EngineConnectionState connectionState;
  final int? port;
  final int? pid;
  final HealthStatus? health;
  final Capabilities? capabilities;
  final List<NetworkProfile> networks;
  final List<Device> devices;
  final CameraAuditReport? cameraAudit;
  final List<EventEnvelope> events;
  final int snapshotSeq;
  final int lastEventSeq;
  final bool isScanning;
  final ScanProgress? scanProgress;
  final int resyncCount;
  final Object? lastError;

  /// Non-error informational note produced after a finished scan.
  final String? scanNote;

  /// Network profile that matches the engine's live `current_network_id` (or null).
  NetworkProfile? get activeNetwork {
    final id = health?.currentNetworkId;
    if (id == null) return null;
    for (final n in networks) {
      if (n.networkId == id) return n;
    }
    return null;
  }

  /// True when [d] has an IPv4 address inside the active network subnet.
  bool isOnActiveNetwork(Device d) {
    final net = activeNetwork;
    return net != null && deviceInSubnet(d, net.subnet);
  }

  /// Non-tombstoned devices that belong to the active network (empty if unknown).
  List<Device> get activeNetworkDevices =>
      activeDevices.where(isOnActiveNetwork).toList(growable: false);

  /// Active devices excluding merged tombstones.
  List<Device> get activeDevices =>
      devices.where((d) => d.mergedInto == null).toList(growable: false);

  /// Follows merged_into pointers (capped to prevent malformed cycles).
  String resolveDeviceId(String deviceId) {
    final byId = {for (final d in devices) d.deviceId: d};
    var current = deviceId;
    for (var i = 0; i < 16; i++) {
      final dev = byId[current];
      final target = dev?.mergedInto;
      if (target == null || target.isEmpty) {
        break;
      }
      current = target;
    }
    return current;
  }

  EngineState copyWith({
    EngineConnectionState? connectionState,
    int? port,
    int? pid,
    HealthStatus? health,
    Capabilities? capabilities,
    List<NetworkProfile>? networks,
    List<Device>? devices,
    CameraAuditReport? cameraAudit,
    List<EventEnvelope>? events,
    int? snapshotSeq,
    int? lastEventSeq,
    bool? isScanning,
    ScanProgress? scanProgress,
    bool clearScanProgress = false,
    int? resyncCount,
    Object? lastError,
    bool clearError = false,
    String? scanNote,
    bool clearScanNote = false,
  }) {
    return EngineState(
      connectionState: connectionState ?? this.connectionState,
      port: port ?? this.port,
      pid: pid ?? this.pid,
      health: health ?? this.health,
      capabilities: capabilities ?? this.capabilities,
      networks: networks ?? this.networks,
      devices: devices ?? this.devices,
      cameraAudit: cameraAudit ?? this.cameraAudit,
      events: events ?? this.events,
      snapshotSeq: snapshotSeq ?? this.snapshotSeq,
      lastEventSeq: lastEventSeq ?? this.lastEventSeq,
      isScanning: isScanning ?? this.isScanning,
      scanProgress: clearScanProgress ? null : (scanProgress ?? this.scanProgress),
      resyncCount: resyncCount ?? this.resyncCount,
      lastError: clearError ? null : (lastError ?? this.lastError),
      scanNote: clearScanNote ? null : (scanNote ?? this.scanNote),
    );
  }
}

final engineControllerProvider =
    NotifierProvider<EngineController, EngineState>(EngineController.new);

/// Manages sidecar lifecycle, snapshot_seq-first REST loading, and race-free
/// SSE synchronization with bounded automatic resync on 410 Gone / resync_required.
class EngineController extends Notifier<EngineState> {
  static const int maxConsecutiveResyncs = 5;

  final EventStreamCodec _codec = const EventStreamCodec();
  SidecarManager? _sidecar;
  EngineClient? _client;
  StreamSubscription<EventEnvelope>? _sseSub;
  CancelToken? _scanCancelToken;
  bool _scanCancelRequested = false;
  final Set<int> _seenSeqs = <int>{};
  bool _resyncInFlight = false;
  int _consecutiveResyncs = 0;
  bool _stopping = false;
  Duration resyncBackoff = const Duration(milliseconds: 50);

  @override
  EngineState build() {
    ref.onDispose(() {
      unawaited(_cleanupResources());
    });
    return const EngineState();
  }

  /// Launches the Go sidecar process via stdin handshake, then performs
  /// snapshot_seq-first sync and opens the live SSE stream.
  Future<void> startSidecar({
    required String executablePath,
    String? dbPath,
    LoopbackHttpClientFactory? clientFactory,
    void Function(String line)? onStderrLine,
  }) async {
    await stop();
    _stopping = false;
    state = state.copyWith(
      connectionState: EngineConnectionState.starting,
      clearError: true,
    );

    final mgr = SidecarManager(
      executablePath: executablePath,
      onStderrLine: onStderrLine,
    );
    try {
      final ready = await mgr.start(dbPath: dbPath);
      _sidecar = mgr;
      final client = EngineClient(
        port: ready.port,
        bearerToken: mgr.sessionToken!,
        clientFactory: clientFactory,
        codec: _codec,
      );
      await connectWithClient(client, port: ready.port, pid: ready.pid);
    } catch (err) {
      await mgr.stop();
      _sidecar = null;
      state = state.copyWith(
        connectionState: EngineConnectionState.error,
        lastError: err,
      );
      rethrow;
    }
  }

  /// Connects directly to an already-listening [EngineClient] (used both by
  /// [startSidecar] and headless mock/integration tests).
  Future<void> connectWithClient(
    EngineClient client, {
    int? port,
    int? pid,
  }) async {
    _stopping = false;
    _consecutiveResyncs = 0;
    _client = client;
    _seenSeqs.clear();
    state = state.copyWith(
      connectionState: EngineConnectionState.starting,
      port: port ?? client.port,
      pid: pid,
      events: const [],
      snapshotSeq: 0,
      lastEventSeq: 0,
      resyncCount: 0,
      clearError: true,
    );

    await _performSnapshotAndOpenStream(isResync: false);
  }

  Future<void> _performSnapshotAndOpenStream({required bool isResync}) async {
    final client = _client;
    if (client == null || _stopping) {
      return;
    }

    await _sseSub?.cancel();
    _sseSub = null;

    if (isResync) {
      state = state.copyWith(
        connectionState: EngineConnectionState.resyncing,
        resyncCount: state.resyncCount + 1,
      );
    }

    // Load metadata + atomic snapshot FIRST so snapshot_seq is established before SSE.
    final health = await client.getHealth();
    final capabilities = await client.getCapabilities();
    final networks = await client.listNetworks();
    final snapshot = await client.listDevicesSnapshot();
    final cameraAudit = await client.getCameraAudit();

    if (_stopping) {
      return;
    }

    final seq = snapshot.snapshotSeq;
    final historyEvents = await _loadHistoricalEvents(client);
    if (_stopping) {
      return;
    }

    _seenSeqs.clear();
    final mergedBySeq = <int, EventEnvelope>{};
    for (final ev in historyEvents) {
      mergedBySeq[ev.seq] = ev;
      _seenSeqs.add(ev.seq);
    }
    final sortedEvents = mergedBySeq.values.toList()
      ..sort((a, b) => a.seq.compareTo(b.seq));
    var latestSeq = seq;
    if (sortedEvents.isNotEmpty && sortedEvents.last.seq > latestSeq) {
      latestSeq = sortedEvents.last.seq;
    }

    state = state.copyWith(
      connectionState: EngineConnectionState.connected,
      health: health,
      capabilities: capabilities,
      networks: networks,
      devices: snapshot.devices,
      cameraAudit: cameraAudit,
      events: sortedEvents,
      snapshotSeq: seq,
      lastEventSeq: latestSeq > state.lastEventSeq ? latestSeq : state.lastEventSeq,
      clearError: true,
    );

    _openStreamAfter(client, seq);
  }

  /// Loads retained event history starting from `after_seq=0` before opening SSE.
  /// Handles pagination cleanly and recovers once from `410 Gone` (`cursor_gap`)
  /// by resuming from `oldest_seq - 1`.
  Future<List<EventEnvelope>> _loadHistoricalEvents(EngineClient client) async {
    const pageLimit = 500;
    const maxPages = 10;
    final collected = <EventEnvelope>[];
    var cursor = 0;
    var gapRecovered = false;

    for (var pageIdx = 0; pageIdx < maxPages; pageIdx++) {
      if (_stopping) {
        break;
      }
      try {
        final page = await client.listEvents(afterSeq: cursor, limit: pageLimit);
        if (page.events.isEmpty) {
          break;
        }
        collected.addAll(page.events);
        final lastInPage = page.events
            .map((e) => e.seq)
            .reduce((a, b) => a > b ? a : b);
        if (lastInPage <= cursor ||
            lastInPage >= page.latestSeq ||
            page.events.length < pageLimit) {
          break;
        }
        cursor = lastInPage;
      } on EngineCursorGapException catch (err) {
        final oldest = err.oldestSeq;
        if (!gapRecovered && oldest != null && oldest > 1) {
          gapRecovered = true;
          cursor = oldest - 1;
          continue;
        }
        break;
      }
    }
    return collected;
  }

  void _openStreamAfter(EngineClient client, int afterSeq) {
    _sseSub = client.openEventStream(afterSeq: afterSeq).listen(
      (env) {
        if (_stopping || !ref.mounted) {
          return;
        }
        if (_codec.requiresResync(env)) {
          unawaited(_triggerResync('resync_required SSE event'));
          return;
        }
        // Strictly ignore events <= snapshot_seq and deduplicate by seq.
        if (env.seq <= state.snapshotSeq || _seenSeqs.contains(env.seq)) {
          return;
        }
        _consecutiveResyncs = 0;
        _seenSeqs.add(env.seq);
        final nextEvents = <EventEnvelope>[...state.events, env]
          ..sort((a, b) => a.seq.compareTo(b.seq));
        state = state.copyWith(
          events: nextEvents,
          lastEventSeq:
              env.seq > state.lastEventSeq ? env.seq : state.lastEventSeq,
        );
      },
      onError: (Object err) {
        if (_stopping || !ref.mounted) {
          return;
        }
        if (err is EngineCursorGapException) {
          unawaited(_triggerResync(err.message));
          return;
        }
        state = state.copyWith(
          connectionState: EngineConnectionState.error,
          lastError: err,
        );
      },
      onDone: () {
        if (_stopping || _resyncInFlight || !ref.mounted) {
          return;
        }
        unawaited(_triggerResync('SSE stream closed unexpectedly'));
      },
    );
  }

  /// Fetches any persisted events newer than [state.lastEventSeq] before advancing
  /// [state.snapshotSeq] so REST refreshes never skip unseen events on the SSE filter.
  Future<({List<EventEnvelope> events, int latestSeq})> _refreshEventsDelta(
    EngineClient client,
  ) async {
    const pageLimit = 500;
    const maxPages = 10;
    final mergedBySeq = <int, EventEnvelope>{
      for (final ev in state.events) ev.seq: ev,
    };
    var cursor = state.lastEventSeq;
    var gapRecovered = false;
    var maxSeq = state.lastEventSeq;

    for (var pageIdx = 0; pageIdx < maxPages; pageIdx++) {
      if (_stopping) {
        break;
      }
      try {
        final page = await client.listEvents(afterSeq: cursor, limit: pageLimit);
        if (page.latestSeq > maxSeq) {
          maxSeq = page.latestSeq;
        }
        if (page.events.isEmpty) {
          break;
        }
        var lastInPage = cursor;
        for (final ev in page.events) {
          mergedBySeq[ev.seq] = ev;
          _seenSeqs.add(ev.seq);
          if (ev.seq > lastInPage) {
            lastInPage = ev.seq;
          }
          if (ev.seq > maxSeq) {
            maxSeq = ev.seq;
          }
        }
        if (lastInPage <= cursor ||
            lastInPage >= page.latestSeq ||
            page.events.length < pageLimit) {
          break;
        }
        cursor = lastInPage;
      } on EngineCursorGapException catch (err) {
        final oldest = err.oldestSeq;
        if (!gapRecovered && oldest != null && oldest > 1) {
          gapRecovered = true;
          cursor = oldest - 1;
          continue;
        }
        break;
      } catch (_) {
        break;
      }
    }
    final sorted = mergedBySeq.values.toList()
      ..sort((a, b) => a.seq.compareTo(b.seq));
    return (events: sorted, latestSeq: maxSeq);
  }

  Future<void> _triggerResync(String reason) async {
    if (_stopping || _resyncInFlight || !ref.mounted) {
      return;
    }
    if (_consecutiveResyncs >= maxConsecutiveResyncs) {
      state = state.copyWith(
        connectionState: EngineConnectionState.error,
        lastError: EngineCursorGapException(
          'Exceeded max consecutive resync attempts ($maxConsecutiveResyncs): $reason',
        ),
      );
      return;
    }
    _resyncInFlight = true;
    _consecutiveResyncs++;
    try {
      await Future<void>.delayed(resyncBackoff * _consecutiveResyncs);
      if (_stopping || !ref.mounted) {
        return;
      }
      await _performSnapshotAndOpenStream(isResync: true);
    } catch (err) {
      if (!_stopping && ref.mounted) {
        state = state.copyWith(
          connectionState: EngineConnectionState.error,
          lastError: err,
        );
      }
    } finally {
      _resyncInFlight = false;
    }
  }

  /// Triggers a flexible staged scan with typed handling for approval, high-risk,
  /// external CIDR, invalid CIDR, and user cancellation, polling live progress.
  Future<void> startScan({
    StartScanRequestMode mode = StartScanRequestMode.quick,
    String? networkId,
    bool explicitApproval = false,
    ScanModeStrategy? scanMode,
    ScanRateProfile? rateProfile,
    String? targetCidr,
    bool explicitExternalTarget = false,
    bool highRiskConfirmed = false,
  }) async {
    final client = _requireClient();
    final cancelToken = CancelToken();
    _scanCancelToken = cancelToken;
    _scanCancelRequested = false;
    state = state.copyWith(
      isScanning: true,
      clearScanProgress: true,
      clearError: true,
      clearScanNote: true,
    );

    try {
      final job = await client.startScan(
        mode: mode,
        networkId: networkId,
        explicitApproval: explicitApproval,
        scanMode: scanMode,
        rateProfile: rateProfile,
        targetCidr: targetCidr,
        explicitExternalTarget: explicitExternalTarget,
        highRiskConfirmed: highRiskConfirmed,
        cancelToken: cancelToken,
      );
      if (_scanCancelToken == cancelToken) {
        _scanCancelToken = null;
      }
      ScanProgress? finalProgress = job.progress;
      if (ref.mounted && job.progress != null) {
        state = state.copyWith(scanProgress: job.progress);
      }

      // Single 300ms progress polling loop: if cancelled mid-run, keep waiting
      // until the engine reports !prog.active (capped at 10s after cancel request).
      var scanWasCancelled = _scanCancelRequested;
      DateTime? cancelWaitDeadline;
      if (job.status == ScanJobStatus.running) {
        while (!_stopping && ref.mounted) {
          if (_scanCancelRequested) {
            scanWasCancelled = true;
            cancelWaitDeadline ??=
                DateTime.now().add(const Duration(seconds: 10));
            if (DateTime.now().isAfter(cancelWaitDeadline)) {
              break;
            }
          }
          await Future<void>.delayed(const Duration(milliseconds: 300));
          if (_stopping || !ref.mounted) break;
          final prog = await client.getScanProgress();
          finalProgress = prog;
          if (!_stopping && ref.mounted) {
            state = state.copyWith(scanProgress: prog);
          }
          if (!prog.active) {
            if (prog.cancelled) {
              scanWasCancelled = true;
            }
            break;
          }
        }
      }

      final health = await client.getHealth();
      final snapshot = await client.listDevicesSnapshot();
      final networks = await client.listNetworks();
      final audit = await client.getCameraAudit();
      final delta = await _refreshEventsDelta(client);
      if (ref.mounted) {
        final safeSnapshotSeq = delta.latestSeq >= snapshot.snapshotSeq
            ? snapshot.snapshotSeq
            : state.snapshotSeq;
        state = state.copyWith(
          health: health,
          devices: snapshot.devices,
          networks: networks,
          cameraAudit: audit,
          events: delta.events,
          lastEventSeq: delta.latestSeq > state.lastEventSeq
              ? delta.latestSeq
              : state.lastEventSeq,
          snapshotSeq: safeSnapshotSeq > state.snapshotSeq
              ? safeSnapshotSeq
              : state.snapshotSeq,
          scanNote: _isolationNote(finalProgress),
          clearScanNote: _isolationNote(finalProgress) == null,
        );
      }
      if (scanWasCancelled) {
        throw const ScanCancelledException();
      }
    } on ScanApprovalRequiredException catch (err) {
      if (ref.mounted) state = state.copyWith(lastError: err);
      rethrow;
    } on ScanHighRiskConfirmationRequiredException catch (err) {
      if (ref.mounted) state = state.copyWith(lastError: err);
      rethrow;
    } on ExternalTargetApprovalRequiredException catch (err) {
      if (ref.mounted) state = state.copyWith(lastError: err);
      rethrow;
    } on ScanInvalidCidrException catch (err) {
      if (ref.mounted) state = state.copyWith(lastError: err);
      rethrow;
    } on ScanCancelledException catch (err) {
      if (ref.mounted) state = state.copyWith(lastError: err);
      rethrow;
    } catch (err) {
      if (ref.mounted) state = state.copyWith(lastError: err);
      rethrow;
    } finally {
      if (_scanCancelToken == cancelToken) {
        _scanCancelToken = null;
      }
      _scanCancelRequested = false;
      if (!_stopping && ref.mounted) {
        state = state.copyWith(isScanning: false);
      }
    }
  }

  /// Honest note when a finished active scan saw 0 or 1 responder (gateway only).
  static String? _isolationNote(ScanProgress? p) {
    if (p == null || p.cancelled || p.hostsProcessed <= 0) return null;
    if (p.hostsFound > 1) return null;
    return 'Tarama tamamlandı; yalnızca ağ geçidi (veya 0 ek cihaz) yanıt verdi. '
        'Bağlı olduğunuz ağda istemci izolasyonu açık olabilir (ek cihaz yok ≠ ağ boş).';
  }

  /// Partially updates mutable device metadata and refreshes inventory + camera audit.
  Future<Device> updateDevice({
    required String deviceId,
    String? customName,
    TrustState? trustState,
    bool? alertsMuted,
    bool? proxyArpLabel,
  }) async {
    final client = _requireClient();
    final updated = await client.updateDevice(
      deviceId: deviceId,
      customName: customName,
      trustState: trustState,
      alertsMuted: alertsMuted,
      proxyArpLabel: proxyArpLabel,
    );
    final snapshot = await client.listDevicesSnapshot();
    final audit = await client.getCameraAudit();
    final delta = await _refreshEventsDelta(client);
    if (ref.mounted) {
      final safeSnapshotSeq = delta.latestSeq >= snapshot.snapshotSeq
          ? snapshot.snapshotSeq
          : state.snapshotSeq;
      state = state.copyWith(
        devices: snapshot.devices,
        cameraAudit: audit,
        events: delta.events,
        lastEventSeq: delta.latestSeq > state.lastEventSeq
            ? delta.latestSeq
            : state.lastEventSeq,
        snapshotSeq: safeSnapshotSeq > state.snapshotSeq
            ? safeSnapshotSeq
            : state.snapshotSeq,
        clearError: true,
      );
    }
    return updated;
  }

  Future<NetworkProfile> approveGatewayBaseline({
    required String networkId,
    required String approvedGatewayMac,
  }) async {
    final client = _requireClient();
    final updated = await client.approveGatewayBaseline(
      networkId: networkId,
      approvedGatewayMac: approvedGatewayMac,
    );
    final networks = await client.listNetworks();
    if (ref.mounted) {
      state = state.copyWith(networks: networks, clearError: true);
    }
    return updated;
  }

  Future<String> exportStorage() async {
    return _requireClient().exportStorageRaw();
  }

  Future<PurgePreview> previewPurgeStorage({
    int? standardDays,
    int? randomMacDays,
  }) {
    return _requireClient().previewPurgeStorage(
      standardDays: standardDays,
      randomMacDays: randomMacDays,
    );
  }

  /// Purges expired records (confirm=true required) and triggers full snapshot/event resync.
  Future<PurgeReport> purgeStorage({
    required bool confirm,
    bool deleteBackups = false,
    int? standardDays,
    int? randomMacDays,
  }) async {
    if (!confirm) {
      throw const PurgeNotConfirmedException();
    }
    final client = _requireClient();
    final report = await client.purgeStorage(
      confirm: confirm,
      deleteBackups: deleteBackups,
      standardDays: standardDays,
      randomMacDays: randomMacDays,
    );
    _seenSeqs.clear();
    if (ref.mounted) {
      state = state.copyWith(events: const [], clearError: true);
    }
    await _performSnapshotAndOpenStream(isResync: true);
    return report;
  }

  /// Removes unknown unnamed stale/offline devices (never touches known/custom-named) and resyncs.
  Future<CleanupStaleDevicesReport> cleanupStaleDevices({
    required bool confirm,
  }) async {
    if (!confirm) {
      throw const PurgeNotConfirmedException();
    }
    final report = await _requireClient().cleanupStaleDevices(confirm: confirm);
    await _performSnapshotAndOpenStream(isResync: true);
    return report;
  }

  /// Deletes a single non-known device and resyncs the inventory snapshot.
  Future<DeleteDeviceResponse> deleteDevice(String deviceId) async {
    final res = await _requireClient().deleteDevice(deviceId);
    await _performSnapshotAndOpenStream(isResync: true);
    return res;
  }

  /// Deletes a network profile and all associated history, then resyncs state.
  Future<DeleteNetworkReport> deleteNetworkProfile(
    String networkId, {
    bool allowActive = false,
  }) async {
    final rep = await _requireClient().deleteNetworkProfile(
      networkId,
      allowActive: allowActive,
    );
    _seenSeqs.clear();
    if (ref.mounted) {
      state = state.copyWith(events: const [], clearError: true);
    }
    await _performSnapshotAndOpenStream(isResync: true);
    return rep;
  }

  /// Erases all scan data (and optional backup/export files) and resyncs against empty DB.
  Future<ResetStorageReport> resetStorage({
    required bool confirm,
    bool deleteBackups = false,
    bool deleteExports = false,
  }) async {
    if (!confirm) {
      throw const PurgeNotConfirmedException();
    }
    final report = await _requireClient().resetStorage(
      confirm: confirm,
      deleteBackups: deleteBackups,
      deleteExports: deleteExports,
    );
    _seenSeqs.clear();
    if (ref.mounted) {
      state = state.copyWith(
        networks: const [],
        devices: const [],
        events: const [],
        snapshotSeq: 0,
        lastEventSeq: 0,
        clearError: true,
        clearScanNote: true,
      );
    }
    await _performSnapshotAndOpenStream(isResync: true);
    return report;
  }

  /// Reads the live progress snapshot for the active diagnostic tool or camera audit.
  Future<ActivityProgress> getActivityProgress({CancelToken? cancelToken}) {
    return _requireClient().getActivityProgress(cancelToken: cancelToken);
  }

  /// Requests graceful cancellation of the active diagnostic tool or camera audit.
  Future<void> cancelActivity() async {
    final client = _client;
    if (client == null) return;
    await client.cancelActivity().catchError(
          (_) => const ActivityProgress(
            active: false,
            kind: ActivityKind.none,
            stage: 'idle',
            completed: 0,
            total: 0,
            found: 0,
            elapsedMs: 0,
            estimatedMinMs: 0,
            estimatedMaxMs: 0,
            liveItems: [],
            cancelled: false,
            message: null,
          ),
        );
  }

  Future<CameraAuditReport> runCameraAudit({
    String? networkId,
    bool explicitApproval = false,
    ScanRateProfile? rateProfile,
    List<CameraAuditLayer>? layers,
    List<String>? targetIps,
    CancelToken? cancelToken,
  }) async {
    final client = _requireClient();
    final rep = await client.runCameraAudit(
      networkId: networkId,
      explicitApproval: explicitApproval,
      rateProfile: rateProfile,
      layers: layers,
      targetIps: targetIps,
      cancelToken: cancelToken,
    );
    final delta = await _refreshEventsDelta(client);
    if (ref.mounted) {
      final safeSnapshotSeq = delta.latestSeq >= rep.snapshotSeq
          ? rep.snapshotSeq
          : state.snapshotSeq;
      state = state.copyWith(
        cameraAudit: rep,
        events: delta.events,
        lastEventSeq: delta.latestSeq > state.lastEventSeq
            ? delta.latestSeq
            : state.lastEventSeq,
        snapshotSeq: safeSnapshotSeq > state.snapshotSeq
            ? safeSnapshotSeq
            : state.snapshotSeq,
        clearError: true,
      );
    }
    return rep;
  }

  Future<PingToolReport> runPing({
    required String target,
    int count = 4,
    int timeoutMs = 1000,
    int? intervalMs,
    int? scopeId,
    CancelToken? cancelToken,
  }) {
    return _requireClient().runPing(
      target: target,
      count: count,
      timeoutMs: timeoutMs,
      intervalMs: intervalMs,
      scopeId: scopeId,
      cancelToken: cancelToken,
    );
  }

  Future<TracerouteToolReport> runTraceroute({
    required String target,
    int maxHops = 20,
    int timeoutMs = 700,
    CancelToken? cancelToken,
  }) {
    return _requireClient().runTraceroute(
      target: target,
      maxHops: maxHops,
      timeoutMs: timeoutMs,
      cancelToken: cancelToken,
    );
  }

  Future<DnsToolReport> runDnsCheck({
    required String domain,
    required List<String> resolvers,
    DnsRecordType? recordType,
    int timeoutMs = 2000,
    bool checkDnssec = false,
    String? dnssecValidDomain,
    String? dnssecBogusDomain,
    CancelToken? cancelToken,
  }) {
    return _requireClient().runDnsCheck(
      domain: domain,
      resolvers: resolvers,
      recordType: recordType,
      timeoutMs: timeoutMs,
      checkDnssec: checkDnssec,
      dnssecValidDomain: dnssecValidDomain,
      dnssecBogusDomain: dnssecBogusDomain,
      cancelToken: cancelToken,
    );
  }

  Future<PortScanToolReport> runPortScan({
    required String target,
    required List<int> ports,
    bool explicitExternalTarget = false,
    bool highRiskConfirmed = false,
    ScanRateProfile? rateProfile,
    int concurrency = 16,
    int timeoutMs = 350,
    CancelToken? cancelToken,
  }) {
    return _requireClient().runPortScan(
      target: target,
      ports: ports,
      explicitExternalTarget: explicitExternalTarget,
      highRiskConfirmed: highRiskConfirmed,
      rateProfile: rateProfile,
      concurrency: concurrency,
      timeoutMs: timeoutMs,
      cancelToken: cancelToken,
    );
  }

  Future<WolToolReport> sendWol({
    required String targetMac,
    required String interfacePrefix,
    int port = 9,
    CancelToken? cancelToken,
  }) {
    return _requireClient().sendWol(
      targetMac: targetMac,
      interfacePrefix: interfacePrefix,
      port: port,
      cancelToken: cancelToken,
    );
  }

  EngineClient _requireClient() {
    final client = _client;
    if (client == null) {
      throw const EngineApiException('Motor bağlı değil.');
    }
    return client;
  }

  void cancelScan() {
    _scanCancelRequested = true;
    _scanCancelToken?.cancel('Cancelled by user');
    final client = _client;
    if (client != null) {
      unawaited(client.cancelScan().then((_) {}, onError: (_) {}));
    }
  }

  /// Merges [sourceDeviceId] into [targetDeviceId] and refreshes the inventory snapshot.
  Future<Device> mergeDevices({
    required String sourceDeviceId,
    required String targetDeviceId,
  }) async {
    final client = _requireClient();
    final surviving = await client.mergeDevices(
      sourceDeviceId: sourceDeviceId,
      targetDeviceId: targetDeviceId,
    );
    final snapshot = await client.listDevicesSnapshot();
    final delta = await _refreshEventsDelta(client);
    if (ref.mounted) {
      final safeSnapshotSeq = delta.latestSeq >= snapshot.snapshotSeq
          ? snapshot.snapshotSeq
          : state.snapshotSeq;
      state = state.copyWith(
        devices: snapshot.devices,
        events: delta.events,
        lastEventSeq: delta.latestSeq > state.lastEventSeq
            ? delta.latestSeq
            : state.lastEventSeq,
        snapshotSeq: safeSnapshotSeq > state.snapshotSeq
            ? safeSnapshotSeq
            : state.snapshotSeq,
        clearError: true,
      );
    }
    return surviving;
  }

  Future<int> _cleanupResources() async {
    _stopping = true;
    _scanCancelRequested = false;
    _scanCancelToken?.cancel('Engine stopping');
    _scanCancelToken = null;

    await _sseSub?.cancel();
    _sseSub = null;

    _client?.dispose();
    _client = null;

    final mgr = _sidecar;
    _sidecar = null;
    final exitCode = mgr != null ? await mgr.stop() : 0;

    _seenSeqs.clear();
    _consecutiveResyncs = 0;
    return exitCode;
  }

  /// Cleanly stops SSE subscription, cancels active scans, closes HTTP client,
  /// and terminates the Go sidecar process.
  Future<int> stop() async {
    final exitCode = await _cleanupResources();
    if (ref.mounted) {
      state = const EngineState(
        connectionState: EngineConnectionState.disconnected,
      );
    }
    return exitCode;
  }
}
