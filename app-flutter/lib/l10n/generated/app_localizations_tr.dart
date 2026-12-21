// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Turkish (`tr`).
class AppLocalizationsTr extends AppLocalizations {
  AppLocalizationsTr([String locale = 'tr']) : super(locale);

  @override
  String get appTitle => 'NetPulse';

  @override
  String get navOverview => 'Genel Bakış';

  @override
  String get navNetworks => 'Ağlar';

  @override
  String get navDevices => 'Cihazlar';

  @override
  String get navEvents => 'Olaylar';

  @override
  String get navCameraAudit => 'Kamera';

  @override
  String get navDiagnostics => 'Teşhis';

  @override
  String get navSettings => 'Ayarlar';

  @override
  String get connDisconnected => 'Bağlı değil';

  @override
  String get connStarting => 'Başlatılıyor';

  @override
  String get connConnected => 'Bağlı (Olay akışı)';

  @override
  String get connResyncing => 'Yeniden eşitleniyor';

  @override
  String get connError => 'Hata';

  @override
  String statusBarEngine(String status) {
    return 'Yerel motor: $status';
  }

  @override
  String statusBarEventsCount(int count) {
    return '$count olay';
  }

  @override
  String statusBarResyncCount(int count) {
    return 'Yeniden eşitleme: $count';
  }

  @override
  String get themeTooltip => 'Tema';

  @override
  String get themeSystem => 'Sistem';

  @override
  String get themeLight => 'Açık';

  @override
  String get themeDark => 'Koyu';

  @override
  String get languageTooltip => 'Dil';

  @override
  String get langSystem => 'Sistem';

  @override
  String get langTurkish => 'Türkçe';

  @override
  String get langEnglish => 'English';

  @override
  String get overviewTitle => 'Genel Bakış';

  @override
  String get overviewEngineControls => 'Motor ve Tarama Kontrolü';

  @override
  String get overviewStartEngine => 'Motoru Başlat';

  @override
  String get overviewRestartEngine => 'Motoru Yeniden Başlat';

  @override
  String get overviewStopEngine => 'Motoru Durdur';

  @override
  String get overviewQuickScan => 'Manuel Tarama Başlat';

  @override
  String get overviewAdvancedScan => 'Gelişmiş Tarama Seçenekleri';

  @override
  String get overviewCancelScan => 'Taramayı Durdur';

  @override
  String get overviewEngineStarting => 'Yerel motor başlatılıyor...';

  @override
  String get overviewEngineMissingTitle => 'Motor ikilisi bulunamadı';

  @override
  String get overviewHistoricalOnlyBanner =>
      'Önceki kayıtlı ağ verisi gösteriliyor (aktif ağ henüz taranmadı).';

  @override
  String get overviewMetricActiveThisNet => 'Aktif Cihaz (bu ağ)';

  @override
  String get overviewMetricActiveAllNets => 'Aktif Cihaz (tüm ağlar)';

  @override
  String get overviewMetricNetworks => 'Ağ Profili';

  @override
  String get overviewMetricEvents => 'Olay Sayısı';

  @override
  String get overviewMetricCameraFindings => 'Kamera Bulgusu';

  @override
  String get overviewMetricIdentityConfidence => 'Kimlik Güveni';

  @override
  String overviewLastStatus(String msg) {
    return 'Son durum: $msg';
  }

  @override
  String get devicesTitle => 'Cihaz Envanteri';

  @override
  String get devicesSearchHint => 'Ad, IP, MAC, hostname veya üretici ara';

  @override
  String get devicesShowTombstones => 'Birleştirilmiş kayıtları göster';

  @override
  String get devicesFilterActiveNet => 'Aktif ağ';

  @override
  String get devicesFilterAllNets => 'Tüm ağlar';

  @override
  String devicesFilterStatusPrefix(String value) {
    return 'Durum: $value';
  }

  @override
  String devicesFilterTrustPrefix(String value) {
    return 'Güven: $value';
  }

  @override
  String get devicesEmptyNotice =>
      '0 cihaz bulundu ≠ ağ boş.\nİstemci izolasyonu, güvenlik duvarı veya filtreler görünürlüğü sınırlayabilir.';

  @override
  String get devicesOnActiveNet => 'Bu ağda';

  @override
  String get devicesHistoricalNet => 'Geçmiş ağ';

  @override
  String get devicesMergedBadge => 'Birleştirilmiş';

  @override
  String get devicesLaaBadge => 'Rastgele / LAA MAC';

  @override
  String get devicesExportCsv => 'CSV Dışa Aktar';

  @override
  String get devicesExportCsvDialogTitle => 'Cihaz Listesini Dışa Aktar (CSV)';

  @override
  String get devicesExportPrivacyWarning =>
      'Uyarı: CSV dosyaları hassas yerel IP ve MAC adresleri içerir. Paylaşmadan önce kontrol edin.';

  @override
  String get devicesCopyCsv => 'CSV Kopyala';

  @override
  String get devicesSaveCsv => 'exports/ altına kaydet';

  @override
  String get devicesCsvCopied => 'CSV panoya kopyalandı.';

  @override
  String devicesCsvSaved(String path) {
    return 'CSV kaydedildi: $path';
  }

  @override
  String get deviceDetailTitle => 'Cihaz Detayı';

  @override
  String deviceDetailNotFound(String id) {
    return 'Cihaz bulunamadı: $id';
  }

  @override
  String get deviceDetailBackToInventory => 'Envantere Dön';

  @override
  String get deviceDetailQuickActions => 'Hızlı Teşhis İşlemleri';

  @override
  String get actionPing => 'Ping';

  @override
  String get actionPortScan => 'Port Tara';

  @override
  String get actionTraceroute => 'Traceroute';

  @override
  String get actionCameraAudit => 'Kamera Denetle';

  @override
  String get actionWol => 'Wake-on-LAN';

  @override
  String get deviceDetailEditTitle => 'Cihaz Bilgilerini Düzenle';

  @override
  String get deviceDetailCustomNameLabel => 'Özel ad';

  @override
  String get deviceDetailTrustLabel => 'Güven durumu:';

  @override
  String get deviceDetailMuteAlerts => 'Uyarıları sustur';

  @override
  String get deviceDetailProxyArp => 'Proxy ARP / Extender etiketi';

  @override
  String get deviceDetailSave => 'Kaydet';

  @override
  String get deviceDetailSaving => 'Kaydediliyor...';

  @override
  String get deviceDetailSaved => 'Cihaz bilgileri güncellendi.';

  @override
  String get deviceDetailAddresses => 'Adresler';

  @override
  String get deviceDetailNoAddresses => 'Kayıtlı adres yok.';

  @override
  String get deviceDetailMergeTitle => 'Cihaz Birleştir';

  @override
  String get deviceDetailMergeWarning => 'Bu işlem geri alınamaz.';

  @override
  String get deviceDetailMergeButton => 'Hedefe Birleştir';

  @override
  String get deviceDetailMergeNoTargets =>
      'Birleştirilecek başka aktif cihaz yok.';

  @override
  String get networksTitle => 'Ağ Profilleri';

  @override
  String get networksEmpty =>
      'Kayıtlı ağ profili yok. Manuel tarama başlatabilirsiniz.';

  @override
  String get networksActive => 'Şu an aktif';

  @override
  String get networksPast => 'Kayıtlı (geçmiş ağ)';

  @override
  String get networksConfidenceHigh => 'Güven: yüksek';

  @override
  String get networksConfidenceLow => 'Güven: düşük';

  @override
  String get eventsTitle => 'Olay Merkezi';

  @override
  String get eventsEmpty => 'Henüz olay alınmadı.';

  @override
  String get eventsResyncing => 'Olay akışı yeniden eşitleniyor...';

  @override
  String get cameraTitle => 'Kamera & Ortam Güvenliği (Katman 1 — LAN)';

  @override
  String get cameraRunButton => 'Kamera Denetimini Çalıştır';

  @override
  String get cameraRunning => 'Çalışıyor...';

  @override
  String get cameraEmpty =>
      'Katman 1 (LAN) kamera bulgusu yok.\n0 cihaz bulundu ≠ ağ boş.';

  @override
  String cameraActiveLayerSuffix(String layer) {
    return '$layer (v1.0 aktif)';
  }

  @override
  String get settingsTitle => 'Kabiliyetler & Ayarlar';

  @override
  String get settingsAppearanceTitle => 'Görünüm ve Dil';

  @override
  String get settingsThemeLabel => 'Tema';

  @override
  String get settingsLanguageLabel => 'Dil';

  @override
  String get settingsGlossaryButton => 'Ağ Terimleri Sözlüğü';

  @override
  String get settingsSafetyTitle => 'Zorunlu UI Güvenlik Dili';

  @override
  String get settingsCapabilitiesTitle => 'Platform Kabiliyetleri';

  @override
  String get settingsNoCapsYet => 'Motor kabiliyet verisi henüz yüklenmedi.';

  @override
  String get responsibleUseNotice =>
      'Yalnızca sahibi olduğunuz veya tarama izniniz bulunan ağlarda kullanın.';

  @override
  String get locationPrivacyNote =>
      'Uygulama konum koordinatı toplamaz veya saklamaz.';

  @override
  String get offlineCameraNotice =>
      'Ağa bağlı olmayan (çevrimdışı / SD kartlı) kameralar ağ veya radyo taramasıyla tespit edilemez. Parola denemesi yapılmaz.';

  @override
  String get safetyOpenPort => 'Açık port ≠ güvenlik açığı';

  @override
  String get safetyRtsp => 'RTSP yanıtı ≠ kamera doğrulandı';

  @override
  String get safetyEvilTwin => 'SSID/BSSID değişti ≠ Evil Twin doğrulandı';

  @override
  String get safetyBleRssi => 'BLE RSSI yüksek ≠ cihaz kesin yakında';

  @override
  String get safetyOuiMatch => 'OUI eşleşti ≠ model tanındı';

  @override
  String get safetyNoPing => 'Ping yanıtı yok ≠ cihaz kapalı';

  @override
  String get safetyZeroDevices => '0 cihaz bulundu ≠ ağ boş';

  @override
  String get statusOnline => 'Çevrimiçi';

  @override
  String get statusStale => 'Bayat';

  @override
  String get statusOffline => 'Çevrimdışı';

  @override
  String get statusUnknown => 'Bilinmiyor';

  @override
  String get trustUnknown => 'Bilinmiyor';

  @override
  String get trustKnown => 'Bilinen';

  @override
  String get trustIgnored => 'Yoksayıldı';

  @override
  String get rateGentle => 'Nazik';

  @override
  String get rateBalanced => 'Dengeli';

  @override
  String get rateFastLan => 'Hızlı LAN';

  @override
  String get riskLow => 'Düşük';

  @override
  String get riskMedium => 'Orta';

  @override
  String get riskHigh => 'Yüksek';

  @override
  String get catCamera => 'Kamera / NVR';

  @override
  String get catRouter => 'Router / Ağ Geçidi';

  @override
  String get catMedia => 'Medya / TV';

  @override
  String get catIot => 'IoT Cihazı';

  @override
  String get catComputer => 'Bilgisayar';

  @override
  String get catPhone => 'Telefon / Tablet';

  @override
  String get catUnknown => 'Bilinmiyor';

  @override
  String get close => 'Kapat';

  @override
  String get cancel => 'Vazgeç';

  @override
  String get save => 'Kaydet';

  @override
  String get yes => 'Evet';

  @override
  String get no => 'Hayır';

  @override
  String get uncalibrated => 'Kalibre edilmedi';

  @override
  String get calibratedConfidenceLabel => 'Kalibre edilmiş güven';

  @override
  String get themeToggleToLight => 'Açık temaya geç';

  @override
  String get themeToggleToDark => 'Koyu temaya geç';

  @override
  String get devicesQuickFilterAll => 'Tümü';

  @override
  String get devicesQuickFilterOnline => 'Çevrimiçi';

  @override
  String get devicesQuickFilterKnown => 'Bilinen (Benim)';

  @override
  String get devicesQuickFilterUnknown => 'Bilinmeyen';

  @override
  String get devicesQuickFilterStaleOffline => 'Durgun / Çevrimdışı';

  @override
  String get devicesSortLabel => 'Sırala';

  @override
  String get devicesSortIp => 'IP (sayısal)';

  @override
  String get devicesSortLastSeen => 'Son görülme (en yeni)';

  @override
  String get devicesSortStatus => 'Durum (çevrimiçi önce)';

  @override
  String get devicesPinKnown => 'Bilinenler üstte';

  @override
  String get devicesMacRandom => 'Rastgele MAC';

  @override
  String get devicesMacFactory => 'Fabrika MAC';

  @override
  String get devicesGatewayBadge => 'Ağ Geçidi';

  @override
  String get devicesMarkKnown => 'Bilinen olarak işaretle';

  @override
  String get devicesUnmarkKnown => 'Bilinmeyen yap';

  @override
  String get devicesRenameTooltip => 'Yeniden adlandır';

  @override
  String get devicesRenameDialogTitle => 'Cihazı Yeniden Adlandır';

  @override
  String get devicesLastSeenNow => 'Şimdi';

  @override
  String devicesLastSeenMinutes(int count) {
    return '$count dk önce';
  }

  @override
  String devicesLastSeenHours(int count) {
    return '$count saat önce';
  }

  @override
  String devicesLastSeenDays(int count) {
    return '$count gün önce';
  }

  @override
  String get devicesQuickFilterBranded => 'Markalı';

  @override
  String get devicesQuickFilterPrivateAddr => 'Gizli adresli';

  @override
  String get devicesPrivateAddrTitle => 'Gizli adresli cihaz';

  @override
  String get devicesPrivateAddrTooltip =>
      'Modern telefon ve bilgisayarlar gizlilik için markasını gizler';

  @override
  String get devicesNetworkGearBadge => 'Ağ ekipmanı adayı';

  @override
  String get devicesNetworkGearTooltip =>
      'Yalnızca deterministik üretici eşleşmesidir — kesin model veya rol iddiası değildir';

  @override
  String get devicesPrivateAddrBanner =>
      'Kendi cihazınız marka olarak çıkmıyorsa, Wi-Fi ayarlarındaki IP veya MAC\'in son 4 karakterini aramaya yazın.';

  @override
  String devicesChipWithCount(String label, int count) {
    return '$label ($count)';
  }

  @override
  String overviewSimpleSummary(
    int total,
    int online,
    int known,
    int privateCount,
  ) {
    return '$total cihaz · $online çevrimiçi · $known bilinen · $privateCount gizli adresli';
  }

  @override
  String get devicesDeleteButton => 'Cihazı Sil';

  @override
  String get devicesDeleteConfirmTitle => 'Cihazı Sil';

  @override
  String get devicesDeleteConfirmBody =>
      'Bu cihaz kaydı ve yerel gözlemleri silinsin mi? Bilinen cihazlar korumalıdır.';

  @override
  String get devicesDeletedToast => 'Cihaz silindi.';

  @override
  String get networksDeleteButton => 'Ağı Sil';

  @override
  String get networksDeleteConfirmTitle => 'Ağ Profilini Sil';

  @override
  String get networksDeleteConfirmBody =>
      'Bu ağ profili ve içindeki cihazlar, tarama geçmişi, olaylar ve kamera bulguları kalıcı olarak silinecek. Devam edilsin mi?';

  @override
  String get networksDeleteActiveWarning =>
      'Uyarı: Bu şu an aktif olan ağ profilinizdir.';

  @override
  String get networksDeletedToast => 'Ağ profili silindi.';

  @override
  String get dataCleanupTitle => 'Veri ve Gizlilik Temizliği';

  @override
  String get dataCleanupPurge7d => '7 günden eskileri temizle';

  @override
  String get dataCleanupPurge30d => '30 günden eskileri temizle';

  @override
  String get dataCleanupStaleButton =>
      'Durgun/çevrimdışı bilinmeyenleri temizle';

  @override
  String get dataCleanupStaleTitle =>
      'Durgun / Çevrimdışı Bilinmeyen Cihazları Temizle';

  @override
  String get dataCleanupStaleBody =>
      'Yalnızca bilinmeyen (unknown), özel adı olmayan ve durgun/çevrimdışı cihazlar silinir. Bilinen ve özel adlı cihazlar her zaman korunur.';

  @override
  String get dataCleanupResetButton => 'Sıfırdan Başla (Tüm Verileri Sıfırla)';

  @override
  String get dataCleanupResetTitle => 'Tüm Tarama Verilerini Sıfırla';

  @override
  String get dataCleanupResetBody =>
      'Tüm ağlar, cihazlar, tarama geçmişi, olaylar ve kamera bulguları yerel depodan kalıcı olarak silinecek. Bu işlem geri alınamaz.';

  @override
  String get dataCleanupDeleteBackups => 'Yerel yedek (.db) dosyalarını da sil';

  @override
  String get dataCleanupDeleteExports =>
      'Yerel dışa aktarım (.json / .csv) dosyalarını da sil';

  @override
  String get dataCleanupConfirmReset => 'Tümünü Sil';

  @override
  String get dataCleanupConfirmAction => 'Temizle';

  @override
  String get dataCleanupWarningsLabel => 'Uyarılar';
}
