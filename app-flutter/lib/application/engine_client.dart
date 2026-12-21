import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:netpulse_app/application/engine_errors.dart';
import 'package:netpulse_app/core/event_stream_codec.dart';
import 'package:netpulse_app/core/loopback_http_client.dart';
import 'package:netpulse_app/generated/default_client/api_client.dart';
import 'package:netpulse_app/generated/default_client/models/activity_progress.dart';
import 'package:netpulse_app/generated/default_client/models/approve_gateway_baseline_request.dart';
import 'package:netpulse_app/generated/default_client/models/camera_audit_layer.dart';
import 'package:netpulse_app/generated/default_client/models/camera_audit_report.dart';
import 'package:netpulse_app/generated/default_client/models/capabilities.dart';
import 'package:netpulse_app/generated/default_client/models/cleanup_stale_devices_report.dart';
import 'package:netpulse_app/generated/default_client/models/cleanup_stale_devices_request.dart';
import 'package:netpulse_app/generated/default_client/models/delete_device_response.dart';
import 'package:netpulse_app/generated/default_client/models/delete_network_report.dart';
import 'package:netpulse_app/generated/default_client/models/device.dart';
import 'package:netpulse_app/generated/default_client/models/device_snapshot.dart';
import 'package:netpulse_app/generated/default_client/models/device_status.dart';
import 'package:netpulse_app/generated/default_client/models/dns_record_type.dart';
import 'package:netpulse_app/generated/default_client/models/dns_tool_report.dart';
import 'package:netpulse_app/generated/default_client/models/dns_tool_request.dart';
import 'package:netpulse_app/generated/default_client/models/error_response.dart';
import 'package:netpulse_app/generated/default_client/models/event_envelope.dart';
import 'package:netpulse_app/generated/default_client/models/events_page.dart';
import 'package:netpulse_app/generated/default_client/models/health_status.dart';
import 'package:netpulse_app/generated/default_client/models/merge_devices_request.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile.dart';
import 'package:netpulse_app/generated/default_client/models/ping_tool_report.dart';
import 'package:netpulse_app/generated/default_client/models/ping_tool_request.dart';
import 'package:netpulse_app/generated/default_client/models/port_scan_tool_report.dart';
import 'package:netpulse_app/generated/default_client/models/port_scan_tool_request.dart';
import 'package:netpulse_app/generated/default_client/models/purge_preview.dart';
import 'package:netpulse_app/generated/default_client/models/purge_report.dart';
import 'package:netpulse_app/generated/default_client/models/purge_storage_request.dart';
import 'package:netpulse_app/generated/default_client/models/purge_storage_request_confirm.dart';
import 'package:netpulse_app/generated/default_client/models/reset_storage_report.dart';
import 'package:netpulse_app/generated/default_client/models/reset_storage_request.dart';
import 'package:netpulse_app/generated/default_client/models/run_camera_audit_request.dart';
import 'package:netpulse_app/generated/default_client/models/scan_job.dart';
import 'package:netpulse_app/generated/default_client/models/scan_mode_strategy.dart';
import 'package:netpulse_app/generated/default_client/models/scan_progress.dart';
import 'package:netpulse_app/generated/default_client/models/scan_rate_profile.dart';
import 'package:netpulse_app/generated/default_client/models/start_scan_request.dart';
import 'package:netpulse_app/generated/default_client/models/start_scan_request_mode.dart';
import 'package:netpulse_app/generated/default_client/models/traceroute_tool_report.dart';
import 'package:netpulse_app/generated/default_client/models/traceroute_tool_request.dart';
import 'package:netpulse_app/generated/default_client/models/trust_state.dart';
import 'package:netpulse_app/generated/default_client/models/update_device_request.dart';
import 'package:netpulse_app/generated/default_client/models/wol_tool_report.dart';
import 'package:netpulse_app/generated/default_client/models/wol_tool_request.dart';

/// Thin desktop repository wrapping the generated Dio [ApiClient] and a
/// proxy-bypassing SSE client sharing the exact same [LoopbackHttpClientFactory].
class EngineClient {
  EngineClient({
    required this.port,
    required this.bearerToken,
    LoopbackHttpClientFactory? clientFactory,
    EventStreamCodec? codec,
    this.scheme = 'http',
  })  : _factory = clientFactory ?? LoopbackHttpClientFactory(),
        _codec = codec ?? const EventStreamCodec() {
    _dio = _factory.createDio(
      port: port,
      bearerToken: bearerToken,
      scheme: scheme,
    );
    _api = ApiClient(_dio);
  }

  final int port;
  final String bearerToken;
  final String scheme;
  final LoopbackHttpClientFactory _factory;
  final EventStreamCodec _codec;
  late final Dio _dio;
  late final ApiClient _api;

  Future<HealthStatus> getHealth({CancelToken? cancelToken}) async {
    try {
      return await _api.getHealth(cancelToken: cancelToken);
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  Future<Capabilities> getCapabilities({CancelToken? cancelToken}) async {
    try {
      return await _api.getCapabilities(cancelToken: cancelToken);
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  Future<List<NetworkProfile>> listNetworks({CancelToken? cancelToken}) async {
    try {
      return await _api.listNetworks(cancelToken: cancelToken);
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  Future<DeviceSnapshot> listDevicesSnapshot({
    String? networkId,
    DeviceStatus? status,
    CancelToken? cancelToken,
  }) async {
    try {
      return await _api.listDevicesSnapshot(
        networkId: networkId,
        status: status,
        cancelToken: cancelToken,
      );
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  Future<Device> getDevice(String deviceId, {CancelToken? cancelToken}) async {
    try {
      return await _api.getDevice(deviceId: deviceId, cancelToken: cancelToken);
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  Future<Device> mergeDevices({
    required String sourceDeviceId,
    required String targetDeviceId,
    CancelToken? cancelToken,
  }) async {
    try {
      return await _api.mergeDevices(
        body: MergeDevicesRequest(
          sourceDeviceId: sourceDeviceId,
          targetDeviceId: targetDeviceId,
        ),
        cancelToken: cancelToken,
      );
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  Future<Device> updateDevice({
    required String deviceId,
    String? customName,
    TrustState? trustState,
    bool? alertsMuted,
    bool? proxyArpLabel,
    CancelToken? cancelToken,
  }) async {
    try {
      return await _api.updateDevice(
        deviceId: deviceId,
        body: UpdateDeviceRequest(
          customName: customName,
          trustState: trustState,
          alertsMuted: alertsMuted,
          proxyArpLabel: proxyArpLabel,
        ),
        cancelToken: cancelToken,
      );
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  Future<NetworkProfile> approveGatewayBaseline({
    required String networkId,
    required String approvedGatewayMac,
    CancelToken? cancelToken,
  }) async {
    try {
      return await _api.approveGatewayBaseline(
        networkId: networkId,
        body: ApproveGatewayBaselineRequest(
          approvedGatewayMac: approvedGatewayMac,
        ),
        cancelToken: cancelToken,
      );
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  static const Duration _scanStartTimeout = Duration(seconds: 30);
  static const Duration _cameraAuditTimeout = Duration(seconds: 180);
  static const Duration _pingTimeout = Duration(seconds: 120);
  static const Duration _tracerouteTimeout = Duration(seconds: 180);
  static const Duration _dnsTimeout = Duration(seconds: 45);
  static const Duration _portScanTimeout = Duration(seconds: 180);
  static const Duration _storageTimeout = Duration(seconds: 60);

  /// Fetches the full direct JSON export (preserving extra tables like camera_findings).
  Future<String> exportStorageRaw({CancelToken? cancelToken}) async {
    try {
      final resp = await _dio.request<String>(
        '/storage/export',
        data: '{}',
        options: Options(
          method: 'POST',
          responseType: ResponseType.plain,
          contentType: 'application/json',
          receiveTimeout: _storageTimeout,
          validateStatus: (s) => s == 200,
        ),
        cancelToken: cancelToken,
      );
      return resp.data ?? '{}';
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  Future<PurgePreview> previewPurgeStorage({
    int? standardDays,
    int? randomMacDays,
    CancelToken? cancelToken,
  }) async {
    try {
      return await _api.previewPurgeStorage(
        standardDays: standardDays,
        randomMacDays: randomMacDays,
        cancelToken: cancelToken,
      );
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  Future<PurgeReport> purgeStorage({
    required bool confirm,
    bool deleteBackups = false,
    int? standardDays,
    int? randomMacDays,
    CancelToken? cancelToken,
  }) async {
    if (!confirm) {
      throw const PurgeNotConfirmedException();
    }
    try {
      return await _api.purgeStorage(
        body: PurgeStorageRequest(
          confirm: PurgeStorageRequestConfirm.true2,
          deleteBackups: deleteBackups,
          standardDays: standardDays,
          randomMacDays: randomMacDays,
        ),
        options: Options(receiveTimeout: _storageTimeout),
        cancelToken: cancelToken,
      );
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  Future<ScanJob> startScan({
    required StartScanRequestMode mode,
    String? networkId,
    bool explicitApproval = false,
    ScanModeStrategy? scanMode,
    ScanRateProfile? rateProfile,
    String? targetCidr,
    bool explicitExternalTarget = false,
    bool highRiskConfirmed = false,
    CancelToken? cancelToken,
  }) async {
    try {
      return await _api.startScan(
        body: StartScanRequest(
          mode: mode,
          networkId: networkId,
          explicitApproval: explicitApproval,
          scanMode: scanMode,
          rateProfile: rateProfile,
          targetCidr: targetCidr,
          explicitExternalTarget: explicitExternalTarget,
          highRiskConfirmed: highRiskConfirmed,
        ),
        options: Options(receiveTimeout: _scanStartTimeout),
        cancelToken: cancelToken,
      );
    } on DioException catch (err) {
      if (err.type == DioExceptionType.cancel) {
        throw const ScanCancelledException();
      }
      final mapped = _mapDioError(err);
      if (mapped is EngineApiException && mapped.statusCode == 400) {
        final reason = mapped.errorResponse?.details?['reason'];
        final rawScanId = mapped.errorResponse?.details?['scan_id'];
        final scanId = rawScanId is String ? rawScanId : null;
        if (reason == 'explicit_approval_required') {
          throw ScanApprovalRequiredException(mapped.message, scanId: scanId);
        }
        if (reason == 'high_risk_confirmation_required') {
          throw ScanHighRiskConfirmationRequiredException(
            mapped.message,
            scanId: scanId,
          );
        }
        if (reason == 'external_target_approval_required') {
          throw ExternalTargetApprovalRequiredException(mapped.message);
        }
        if (reason == 'invalid_target_cidr') {
          throw ScanInvalidCidrException(mapped.message);
        }
      }
      throw mapped;
    }
  }

  Future<DeleteDeviceResponse> deleteDevice(
    String deviceId, {
    CancelToken? cancelToken,
  }) async {
    try {
      return await _api.deleteDevice(
        deviceId: deviceId,
        cancelToken: cancelToken,
      );
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  Future<DeleteNetworkReport> deleteNetworkProfile(
    String networkId, {
    bool allowActive = false,
    CancelToken? cancelToken,
  }) async {
    try {
      return await _api.deleteNetworkProfile(
        networkId: networkId,
        allowActive: allowActive,
        cancelToken: cancelToken,
      );
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  Future<CleanupStaleDevicesReport> cleanupStaleDevices({
    required bool confirm,
    CancelToken? cancelToken,
  }) async {
    try {
      return await _api.cleanupStaleDevices(
        body: CleanupStaleDevicesRequest(confirm: confirm),
        cancelToken: cancelToken,
      );
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  Future<ResetStorageReport> resetStorage({
    required bool confirm,
    bool deleteBackups = false,
    bool deleteExports = false,
    CancelToken? cancelToken,
  }) async {
    try {
      return await _api.resetStorage(
        body: ResetStorageRequest(
          confirm: confirm,
          deleteBackups: deleteBackups,
          deleteExports: deleteExports,
        ),
        cancelToken: cancelToken,
      );
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  Future<ScanProgress> getScanProgress({CancelToken? cancelToken}) async {
    try {
      return await _api.getScanProgress(cancelToken: cancelToken);
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  Future<ScanProgress> cancelScan({CancelToken? cancelToken}) async {
    try {
      return await _api.cancelScan(cancelToken: cancelToken);
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  Future<ActivityProgress> getActivityProgress({CancelToken? cancelToken}) async {
    try {
      return await _api.getActivityProgress(cancelToken: cancelToken);
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  Future<ActivityProgress> cancelActivity({CancelToken? cancelToken}) async {
    try {
      return await _api.cancelActivity(cancelToken: cancelToken);
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  Future<CameraAuditReport> runCameraAudit({
    String? networkId,
    bool explicitApproval = false,
    ScanRateProfile? rateProfile,
    List<CameraAuditLayer>? layers,
    List<String>? targetIps,
    CancelToken? cancelToken,
  }) async {
    try {
      return await _api.runCameraAudit(
        body: RunCameraAuditRequest(
          networkId: networkId,
          explicitApproval: explicitApproval,
          rateProfile: rateProfile,
          layers: layers,
          targetIps: targetIps,
        ),
        options: Options(receiveTimeout: _cameraAuditTimeout),
        cancelToken: cancelToken,
      );
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  Future<PingToolReport> runPing({
    required String target,
    int count = 4,
    int timeoutMs = 1000,
    int? intervalMs,
    int? scopeId,
    CancelToken? cancelToken,
  }) async {
    try {
      return await _api.runPingTool(
        body: PingToolRequest(
          target: target,
          count: count,
          timeoutMs: timeoutMs,
          intervalMs: intervalMs,
          scopeId: scopeId,
        ),
        options: Options(receiveTimeout: _pingTimeout),
        cancelToken: cancelToken,
      );
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  Future<TracerouteToolReport> runTraceroute({
    required String target,
    int maxHops = 20,
    int timeoutMs = 700,
    CancelToken? cancelToken,
  }) async {
    try {
      return await _api.runTracerouteTool(
        body: TracerouteToolRequest(
          target: target,
          maxHops: maxHops,
          timeoutMs: timeoutMs,
        ),
        options: Options(receiveTimeout: _tracerouteTimeout),
        cancelToken: cancelToken,
      );
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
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
  }) async {
    try {
      return await _api.runDnsTool(
        body: DnsToolRequest(
          domain: domain,
          resolvers: resolvers,
          recordType: recordType,
          timeoutMs: timeoutMs,
          checkDnssec: checkDnssec,
          dnssecValidDomain: dnssecValidDomain,
          dnssecBogusDomain: dnssecBogusDomain,
        ),
        options: Options(receiveTimeout: _dnsTimeout),
        cancelToken: cancelToken,
      );
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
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
  }) async {
    try {
      return await _api.runPortScanTool(
        body: PortScanToolRequest(
          target: target,
          ports: ports,
          explicitExternalTarget: explicitExternalTarget,
          highRiskConfirmed: highRiskConfirmed,
          rateProfile: rateProfile,
          concurrency: concurrency,
          timeoutMs: timeoutMs,
        ),
        options: Options(receiveTimeout: _portScanTimeout),
        cancelToken: cancelToken,
      );
    } on DioException catch (err) {
      final mapped = _mapDioError(err);
      if (mapped is EngineApiException && mapped.statusCode == 400) {
        final reason = mapped.errorResponse?.details?['reason'];
        if (reason == 'explicit_external_target_required') {
          throw ExternalTargetApprovalRequiredException(mapped.message);
        }
        if (reason == 'high_risk_confirmation_required') {
          throw ScanHighRiskConfirmationRequiredException(mapped.message);
        }
      }
      throw mapped;
    }
  }

  Future<WolToolReport> sendWol({
    required String targetMac,
    required String interfacePrefix,
    int port = 9,
    CancelToken? cancelToken,
  }) async {
    if (interfacePrefix.trim().startsWith('255.255.255.255')) {
      throw const WolBroadcastRejectedException(
        '255.255.255.255 sınırlı yayın adresi yasaktır; alt ağ yönlendirilmiş yayını kullanın.',
      );
    }
    try {
      return await _api.runWolTool(
        body: WolToolRequest(
          targetMac: targetMac,
          interfacePrefix: interfacePrefix,
          port: port,
        ),
        cancelToken: cancelToken,
      );
    } on DioException catch (err) {
      final mapped = _mapDioError(err);
      if (mapped is EngineApiException && mapped.statusCode == 400) {
        throw WolBroadcastRejectedException(mapped.message);
      }
      throw mapped;
    }
  }

  Future<CameraAuditReport> getCameraAudit({
    String? networkId,
    CancelToken? cancelToken,
  }) async {
    try {
      return await _api.getCameraAudit(
        networkId: networkId,
        cancelToken: cancelToken,
      );
    } on DioException catch (err) {
      throw _mapDioError(err);
    }
  }

  Future<EventsPage> listEvents({
    int? afterSeq,
    int? limit,
    String? lastEventId,
    CancelToken? cancelToken,
  }) async {
    try {
      return await _api.listEvents(
        afterSeq: afterSeq,
        limit: limit,
        lastEventId: lastEventId,
        cancelToken: cancelToken,
      );
    } on DioException catch (err) {
      if (err.response?.statusCode == 410) {
        final parsed = _tryParseErrorResponse(err.response?.data);
        final det = parsed?.details;
        throw EngineCursorGapException(
          parsed?.message ?? 'Event cursor expired (410 Gone)',
          oldestSeq: _asInt(det?['oldest_seq']),
          latestSeq: _asInt(det?['latest_seq']),
          requestedAfterSeq: _asInt(det?['requested_after_seq']),
        );
      }
      throw _mapDioError(err);
    }
  }

  /// Opens a live SSE stream over the shared proxy-bypassing [HttpClient].
  /// Security invariants:
  /// - Bearer token sent strictly in `Authorization` header (never query string).
  /// - No `Origin` or `Sec-Fetch-*` headers emitted.
  /// - `Last-Event-ID` header carries [afterSeq].
  /// - HTTP 410 Gone throws [EngineCursorGapException].
  Stream<EventEnvelope> openEventStream({required int afterSeq}) {
    late final StreamController<EventEnvelope> controller;
    HttpClient? httpClient;
    StreamSubscription<String>? lineSub;
    var cancelled = false;

    Future<void> cleanup() async {
      cancelled = true;
      await lineSub?.cancel();
      lineSub = null;
      httpClient?.close(force: true);
      httpClient = null;
    }

    controller = StreamController<EventEnvelope>(
      onListen: () async {
        try {
          httpClient = _factory.createHttpClient();
          final uri = Uri.parse('$scheme://127.0.0.1:$port/events');
          final req = await httpClient!.getUrl(uri);
          req.headers.set('Authorization', 'Bearer $bearerToken');
          req.headers.set('Accept', 'text/event-stream');
          req.headers.set('Last-Event-ID', '$afterSeq');
          req.headers.removeAll('Origin');

          final resp = await req.close();
          if (cancelled) {
            await resp.drain<void>();
            return;
          }
          if (resp.statusCode == 410) {
            final body = await resp.transform(utf8.decoder).join();
            final action = _codec.handleHistoryStatus(resp.statusCode, body: body);
            if (action == StreamSyncAction.resyncRequired) {
              final parsed = _tryParseErrorResponse(body);
              final det = parsed?.details;
              controller.addError(
                EngineCursorGapException(
                  parsed?.message ?? 'Event cursor expired (410 Gone)',
                  oldestSeq: _asInt(det?['oldest_seq']),
                  latestSeq: _asInt(det?['latest_seq']),
                  requestedAfterSeq: _asInt(det?['requested_after_seq']),
                ),
              );
            }
            await controller.close();
            return;
          }
          if (resp.statusCode < 200 || resp.statusCode >= 300) {
            final body = await resp.transform(utf8.decoder).join();
            controller.addError(
              EngineApiException(
                'Unexpected SSE HTTP status ${resp.statusCode}: $body',
                statusCode: resp.statusCode,
                errorResponse: _tryParseErrorResponse(body),
              ),
            );
            await controller.close();
            return;
          }

          final frameLines = <String>[];
          lineSub = resp
              .transform(utf8.decoder)
              .transform(const LineSplitter())
              .listen(
            (line) {
              if (cancelled) {
                return;
              }
              if (line.startsWith(':')) {
                return;
              }
              if (line.isEmpty) {
                if (frameLines.isNotEmpty) {
                  final rawFrame = '${frameLines.join('\n')}\n\n';
                  frameLines.clear();
                  try {
                    final parsed = _codec.parseSseStream(rawFrame);
                    for (final env in parsed) {
                      if (!controller.isClosed) {
                        controller.add(env);
                      }
                    }
                  } catch (err) {
                    if (!controller.isClosed) {
                      controller.addError(err);
                    }
                  }
                }
                return;
              }
              frameLines.add(line);
            },
            onError: (Object err, StackTrace st) {
              if (!cancelled && !controller.isClosed) {
                controller.addError(err, st);
              }
            },
            onDone: () {
              if (!controller.isClosed) {
                unawaited(controller.close());
              }
            },
          );
        } catch (err, st) {
          if (!cancelled && !controller.isClosed) {
            controller.addError(err, st);
            await controller.close();
          }
        }
      },
      onCancel: cleanup,
    );

    return controller.stream;
  }

  void dispose() {
    _dio.close(force: true);
  }

  EngineException _mapDioError(DioException err) {
    if (err.type == DioExceptionType.cancel) {
      return const ScanCancelledException();
    }
    if (err.type == DioExceptionType.receiveTimeout) {
      final secs = err.requestOptions.receiveTimeout?.inSeconds ?? 15;
      return EngineApiException(
        'Motor $secs saniye içinde yanıt vermedi. İşlem arka planda sürüyor olabilir; kısa süre bekleyip durumu yenileyin veya taramayı durdurun.',
      );
    }
    if (err.type == DioExceptionType.connectionTimeout) {
      return const EngineApiException(
        'Yerel motora zamanında bağlanılamadı. Motorun çalıştığından emin olup tekrar deneyin.',
      );
    }
    if (err.type == DioExceptionType.sendTimeout) {
      return const EngineApiException(
        'İstek yerel motora zamanında gönderilemedi. Lütfen tekrar deneyin.',
      );
    }
    if (err.type == DioExceptionType.connectionError) {
      return const EngineApiException(
        'Yerel motor bağlantısı kurulamadı veya kapandı. Motoru yeniden başlatın.',
      );
    }
    final status = err.response?.statusCode;
    final parsed = _tryParseErrorResponse(err.response?.data);
    final msg = parsed?.message ?? err.message ?? 'Yerel motor isteği başarısız oldu.';
    return EngineApiException(
      msg,
      statusCode: status,
      errorResponse: parsed,
    );
  }

  ErrorResponse? _tryParseErrorResponse(Object? raw) {
    try {
      if (raw is Map<String, Object?>) {
        return ErrorResponse.fromJson(raw);
      }
      if (raw is Map) {
        return ErrorResponse.fromJson(raw.cast<String, Object?>());
      }
      if (raw is String && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, Object?>) {
          return ErrorResponse.fromJson(decoded);
        }
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  int? _asInt(Object? v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return null;
  }
}
