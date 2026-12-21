import 'package:netpulse_app/core/sidecar_manager.dart';
import 'package:netpulse_app/generated/default_client/models/error_response.dart';

/// Base error for typed NetPulse loopback engine failures.
sealed class EngineException implements Exception {
  const EngineException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Returned when POST /scans refuses a subnet larger than /24 without explicit approval.
class ScanApprovalRequiredException extends EngineException {
  const ScanApprovalRequiredException(super.message, {this.scanId});

  final String? scanId;
}

/// Returned when /20+, full+fast_lan, or external custom_cidr lacks high_risk_confirmed=true.
class ScanHighRiskConfirmationRequiredException extends EngineException {
  const ScanHighRiskConfirmationRequiredException(super.message, {this.scanId});

  final String? scanId;
}

/// Returned when custom_cidr is malformed, IPv6, loopback, multicast, unspecified, or < /16.
class ScanInvalidCidrException extends EngineException {
  const ScanInvalidCidrException(super.message);
}

/// Returned when a scan request is cancelled by the user via CancelToken.
class ScanCancelledException extends EngineException {
  const ScanCancelledException([super.message = 'Tarama kullanıcı tarafından durduruldu.']);
}

/// Returned when GET /events encounters HTTP 410 Gone (cursor older than retained seq).
class EngineCursorGapException extends EngineException {
  const EngineCursorGapException(
    super.message, {
    this.oldestSeq,
    this.latestSeq,
    this.requestedAfterSeq,
  });

  final int? oldestSeq;
  final int? latestSeq;
  final int? requestedAfterSeq;
}

/// Returned when an off-link or non-RFC1918 target lacks explicit_external_target=true.
class ExternalTargetApprovalRequiredException extends EngineException {
  const ExternalTargetApprovalRequiredException(super.message);
}

/// Returned when POST /storage/purge is attempted without explicit confirm=true.
class PurgeNotConfirmedException extends EngineException {
  const PurgeNotConfirmedException([
    super.message = 'Veri temizleme için açık onay (confirm=true) gereklidir.',
  ]);
}

/// Returned when POST /tools/wol rejects 255.255.255.255, invalid MAC, or invalid prefix.
class WolBroadcastRejectedException extends EngineException {
  const WolBroadcastRejectedException(super.message);
}

/// General HTTP/API failure wrapping the engine's structured ErrorResponse when available.
class EngineApiException extends EngineException {
  const EngineApiException(
    super.message, {
    this.statusCode,
    this.errorResponse,
  });

  final int? statusCode;
  final ErrorResponse? errorResponse;
}

/// Maps any engine/network error into a clear, actionable localized message
/// without leaking raw Dart class names or raw Dio English text (`RequestOptions.receiveTimeout`).
String formatUserFriendlyEngineError(Object error, {bool english = false}) {
  if (error is SidecarAlreadyRunningException) {
    return english
        ? 'NetPulse is already running. Close the other window and try again.'
        : error.message;
  }
  if (error is ScanApprovalRequiredException) {
    return english
        ? 'This network is larger than /24, so explicit approval is required before scanning. Choose a mode and rate profile in Advanced Scan Options to continue.'
        : 'Bu ağ /24 sınırından büyük olduğu için tarama öncesi açık onay gerekiyor. Tarama ayarlarından mod ve hız profili seçip onaylayarak tekrar deneyin.';
  }
  if (error is ScanHighRiskConfirmationRequiredException) {
    return english
        ? 'Your selected scan is very wide (/20+) or high-rate, so a second risk confirmation is required. Choose Gentle or check the risk confirmation box.'
        : 'Seçtiğiniz tarama çok geniş (/20+) veya yüksek hızlı olduğu için ikinci risk onayı gerekiyor. Nazik hız profili seçebilir veya ek onay kutusunu işaretleyebilirsiniz.';
  }
  if (error is ExternalTargetApprovalRequiredException) {
    return english
        ? 'The selected target is outside the local private network. Enable the explicit external target toggle to continue.'
        : 'Seçtiğiniz hedef yerel ağ dışında (veya özel IP aralığı dışında). Devam etmek için dış hedef sorumluluk anahtarını açıkça açmalısınız.';
  }
  if (error is ScanInvalidCidrException) {
    return english
        ? 'Invalid or disallowed IPv4 CIDR range (only IPv4 /16–/32 is allowed; loopback, multicast, and IPv6 /64 are blocked).'
        : 'Girilen IPv4 CIDR aralığı geçersiz veya güvenlik sınırı dışında (yalnızca geçerli IPv4 /16–/32; loopback, multicast ve IPv6 /64 yasaktır).';
  }
  if (error is ScanCancelledException) {
    return english
        ? 'Scan stopped. Devices discovered so far were saved.'
        : 'Tarama durduruldu. O ana kadar bulunan cihazlar kaydedildi.';
  }
  if (error is PurgeNotConfirmedException) {
    return english
        ? 'Explicit confirmation is required to clean up stored data.'
        : 'Veri temizleme işlemi için açık onay gereklidir.';
  }
  if (error is WolBroadcastRejectedException) {
    return english
        ? 'Wake-on-LAN request rejected. Enter a valid unicast MAC and local interface IP/prefix (255.255.255.255 is prohibited).'
        : 'Wake-on-LAN isteği reddedildi. Geçerli bir unicast MAC ve yerel arayüz IP/önek adresi girin (255.255.255.255 yasaktır).';
  }
  if (error is EngineCursorGapException) {
    return english
        ? 'Event history is resyncing; please wait a few seconds.'
        : 'Olay geçmişi yeniden eşitleniyor; lütfen birkaç saniye bekleyin.';
  }
  if (error is EngineApiException) {
    if (error.statusCode == 409) {
      return english
          ? 'A scan or conflicting operation is already in progress. Wait for it to finish or stop it first.'
          : 'Şu an zaten devam eden bir tarama var. Bitmesini bekleyin veya durdurun.';
    }
    if (error.statusCode == 404) {
      return english
          ? 'The requested record was not found.'
          : 'İstenen kayıt bulunamadı.';
    }
    final reason = error.errorResponse?.details?['reason'];
    if (reason == 'no_on_link_scope' ||
        error.message.contains('no_on_link_scope') ||
        error.message.contains('on-link IPv4 interface scope')) {
      return english
          ? 'No active local IPv4 interface found. Check your Wi-Fi or Ethernet connection and try again.'
          : 'Aktif yerel ağ (IPv4) arayüzü bulunamadı. Wi-Fi veya Ethernet bağlantınızı kontrol edip tekrar deneyin.';
    }
    if (reason == 'unsupported_layers' ||
        error.message.contains('unsupported_layers')) {
      return english
          ? 'Only Layer-1 LAN camera layers (mdns, ssdp, onvif, port_probe, http_rtsp_banner) are supported in v1.0.'
          : 'v1.0 masaüstü sürümünde kamera denetimi Katman 1 LAN katmanlarını (mdns, ssdp, onvif, port_probe, http_rtsp_banner) destekler.';
    }
    final msg = error.message;
    if (msg.contains('RequestOptions.receiveTimeout') || msg.contains('took longer than')) {
      return english
          ? 'Engine did not respond in time. The operation may still be running in the background; wait briefly or stop the scan.'
          : 'Motor zamanında yanıt vermedi. İşlem arka planda sürüyor olabilir; kısa süre bekleyip durumu yenileyin veya taramayı durdurun.';
    }
    return localizeEngineMessage(msg, english: english);
  }
  final raw = error.toString();
  if (raw.contains('RequestOptions.receiveTimeout') || raw.contains('took longer than')) {
    return english
        ? 'Engine did not respond in time. The operation may still be running in the background; wait briefly or stop the scan.'
        : 'Motor zamanında yanıt vermedi. İşlem arka planda sürüyor olabilir; kısa süre bekleyip durumu yenileyin veya taramayı durdurun.';
  }
  final colonIdx = raw.indexOf(':');
  final stripped = (raw.contains('Exception') && colonIdx > 0 && colonIdx < 48)
      ? raw.substring(colonIdx + 1).trim()
      : raw;
  return localizeEngineMessage(stripped, english: english);
}

/// Translates known Go-side Turkish runtime messages (`scanNote`, `live_items`,
/// client error fallbacks) when the UI is displayed in English.
String localizeEngineMessage(String raw, {bool english = false}) {
  if (!english) return raw;
  if (raw.contains('yalnızca ağ geçidi') || raw.contains('istemci izolasyonu açık olabilir')) {
    return 'Scan completed; only the gateway (or 0 extra devices) replied. '
        'Client isolation may be active on this network (no extra devices ≠ empty network).';
  }
  if (raw == 'Motor bağlı değil.') return 'Engine is not connected.';
  if (raw == 'Motor zaten çalışıyor.') return 'Engine is already running.';
  if (raw.startsWith('Motor hazır sinyali vermeden kapandı')) {
    return raw
        .replaceFirst('Motor hazır sinyali vermeden kapandı', 'Engine exited before becoming ready')
        .replaceFirst('çıkış kodu:', 'exit code:');
  }
  if (raw.contains('zamanında bağlanılamadı')) {
    return 'Could not connect to the local engine in time. Ensure it is running and try again.';
  }
  if (raw.contains('zamanında gönderilemedi')) {
    return 'Could not send request to the local engine in time. Please try again.';
  }
  if (raw.contains('bağlantısı kurulamadı veya kapandı')) {
    return 'Connection to the local engine failed or closed. Restart the engine.';
  }
  if (raw.contains('yanıt vermedi. İşlem arka planda')) {
    return 'Engine did not respond in time. The operation may still be running in the background.';
  }
  if (raw.contains('sınırlı yayın adresi yasaktır')) {
    return 'Limited broadcast 255.255.255.255 is prohibited; use a subnet directed broadcast.';
  }
  if (raw.contains('Yerel motor ikilisi')) {
    return raw
        .replaceFirst('Yerel motor ikilisi', 'Local engine binary')
        .replaceFirst('bulunamadı. NETPULSE_ENGINE_EXE ortam değişkenini tanımlayın veya', 'not found. Set NETPULSE_ENGINE_EXE or place')
        .replaceFirst('dosyasını uygulama klasörüne yerleştirin.', 'next to the app executable.');
  }
  if (raw.contains(': zaman aşımı')) {
    return raw.replaceFirst(': zaman aşımı', ': timed out');
  }
  if (raw.contains('yanıtladı (')) {
    return raw.replaceFirst('yanıtladı (', 'replied (');
  }
  if (raw.contains('doğrulanıyor (DO=1)')) {
    return raw.replaceFirst('doğrulanıyor (DO=1)', 'verifying (DO=1)');
  }
  final portOpenMatch = RegExp(r'^Port (\d+) açık$').firstMatch(raw);
  if (portOpenMatch != null) {
    return 'Port ${portOpenMatch.group(1)} open';
  }
  return raw;
}
