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

/// Maps any engine/network error into a clear, actionable Turkish message
/// without leaking raw Dart class names or raw Dio English text (`RequestOptions.receiveTimeout`).
String formatUserFriendlyEngineError(Object error) {
  if (error is SidecarAlreadyRunningException) {
    return error.message;
  }
  if (error is ScanApprovalRequiredException) {
    return 'Bu ağ /24 sınırından büyük olduğu için tarama öncesi açık onay gerekiyor. Tarama ayarlarından mod ve hız profili seçip onaylayarak tekrar deneyin.';
  }
  if (error is ScanHighRiskConfirmationRequiredException) {
    return 'Seçtiğiniz tarama çok geniş (/20+) veya yüksek hızlı olduğu için ikinci risk onayı gerekiyor. Nazik hız profili seçebilir veya ek onay kutusunu işaretleyebilirsiniz.';
  }
  if (error is ExternalTargetApprovalRequiredException) {
    return 'Seçtiğiniz hedef yerel ağ dışında (veya özel IP aralığı dışında). Devam etmek için dış hedef sorumluluk anahtarını açıkça açmalısınız.';
  }
  if (error is ScanInvalidCidrException) {
    return 'Girilen IPv4 CIDR aralığı geçersiz veya güvenlik sınırı dışında (yalnızca geçerli IPv4 /16–/32; loopback, multicast ve IPv6 /64 yasaktır).';
  }
  if (error is ScanCancelledException) {
    return 'Tarama durduruldu. O ana kadar bulunan cihazlar kaydedildi.';
  }
  if (error is PurgeNotConfirmedException) {
    return 'Veri temizleme işlemi için açık onay gereklidir.';
  }
  if (error is WolBroadcastRejectedException) {
    return 'Wake-on-LAN isteği reddedildi. Geçerli bir unicast MAC ve yerel arayüz IP/önek adresi girin (255.255.255.255 yasaktır).';
  }
  if (error is EngineCursorGapException) {
    return 'Olay geçmişi yeniden eşitleniyor; lütfen birkaç saniye bekleyin.';
  }
  if (error is EngineApiException) {
    if (error.statusCode == 409) {
      return 'Şu an zaten devam eden bir tarama var. Bitmesini bekleyin veya durdurun.';
    }
    if (error.statusCode == 404) {
      return 'İstenen kayıt bulunamadı.';
    }
    final reason = error.errorResponse?.details?['reason'];
    if (reason == 'no_on_link_scope' ||
        error.message.contains('no_on_link_scope') ||
        error.message.contains('on-link IPv4 interface scope')) {
      return 'Aktif yerel ağ (IPv4) arayüzü bulunamadı. Wi-Fi veya Ethernet bağlantınızı kontrol edip tekrar deneyin.';
    }
    if (reason == 'unsupported_layers' ||
        error.message.contains('unsupported_layers')) {
      return 'v1.0 masaüstü sürümünde kamera denetimi yalnızca http_rtsp_banner katmanını destekler.';
    }
    final msg = error.message;
    if (msg.contains('RequestOptions.receiveTimeout') || msg.contains('took longer than')) {
      return 'Motor zamanında yanıt vermedi. İşlem arka planda sürüyor olabilir; kısa süre bekleyip durumu yenileyin veya taramayı durdurun.';
    }
    return msg;
  }
  final raw = error.toString();
  if (raw.contains('RequestOptions.receiveTimeout') || raw.contains('took longer than')) {
    return 'Motor zamanında yanıt vermedi. İşlem arka planda sürüyor olabilir; kısa süre bekleyip durumu yenileyin veya taramayı durdurun.';
  }
  final colonIdx = raw.indexOf(':');
  if (raw.contains('Exception') && colonIdx > 0 && colonIdx < 48) {
    return raw.substring(colonIdx + 1).trim();
  }
  return raw;
}
