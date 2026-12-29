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
  String get catUnknown => 'Kategorisiz';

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
  String get devicesQuickFilterKnown => 'Bilinen';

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
  String get dataCleanupAutoNote =>
      'NetPulse her açılışta 30 günden eski olayları, gözlemleri, tarama kayıtlarını ve kamera bulgularını, ayrıca 7 gündür görülmeyen bilinmeyen ve adsız rastgele MAC cihazlarını otomatik olarak siler.';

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

  @override
  String get devicesClearFilters => 'Filtreleri temizle';

  @override
  String get devicesCategoryFilterLabel => 'Kategori';

  @override
  String get devicesCategoryAll => 'Tümü';

  @override
  String get devicesMoreOptions => 'Diğer';

  @override
  String get devicesFilteredEmpty => 'Arama veya filtrelere uyan cihaz yok.';

  @override
  String devicesCategoryOptionCount(String label, int count) {
    return '$label ($count)';
  }

  @override
  String get identityConfidenceHigh => 'Yüksek';

  @override
  String get identityConfidenceLow => 'Düşük';

  @override
  String get sectionGuideButton => 'Bu bölüm nedir?';

  @override
  String get sectionGuideSuffix => 'Rehber';

  @override
  String get sectionGuideWhat => 'Ne işe yarar?';

  @override
  String get sectionGuideWhy => 'Neden yapılır?';

  @override
  String get sectionGuideTerms => 'Terimler';

  @override
  String get sectionGuideLimits => 'Sınırlar / Dikkat';

  @override
  String get heuristicScoreSuffix =>
      'sezgisel puan; olasılık veya yüzde değildir';

  @override
  String get wifiDeniedTitle =>
      'Wi-Fi SSID erişimi reddedildi (wifi_ssid_access: denied)';

  @override
  String get wifiDeniedBody =>
      'Windows 11 24H2+ konum onayı kapalı. LAN/komşu tablosu taraması durmaz; SSID kimliği yerine düşük güvenli profil kullanılır. Ayarlar yolu: ms-settings:privacy-location.';

  @override
  String get glossaryTitle => 'Ağ Terimleri Sözlüğü';

  @override
  String get glossarySearchHint => 'Terim veya açıklama ara...';

  @override
  String get glossaryAll => 'Tümü';

  @override
  String get glossaryEmpty => 'Eşleşen terim bulunamadı.';

  @override
  String get liveStop => 'Durdur';

  @override
  String get liveRunningFallback => 'Çalıştırılıyor...';

  @override
  String get liveElapsedLabel => 'Geçen';

  @override
  String get liveEstimatedLabel => 'Tahmini';

  @override
  String get liveFoundLabel => 'Bulunan';

  @override
  String get stageIdle => 'Hazır';

  @override
  String get stageProbing => 'Paketler gönderiliyor';

  @override
  String get stageTracing => 'Hoplar izleniyor';

  @override
  String get stageResolving => 'DNS çözücüleri sorgulanıyor';

  @override
  String get stageDnssec => 'DNSSEC doğrulaması yapılıyor';

  @override
  String get stageScanning => 'Portlar yoklanıyor';

  @override
  String get stagePreparing => 'Hazırlanıyor';

  @override
  String get stageAuditing => 'Hedefler inceleniyor';

  @override
  String get stageMdns => 'mDNS katmanı inceleniyor';

  @override
  String get stageSsdp => 'SSDP katmanı inceleniyor';

  @override
  String get stageOnvif => 'ONVIF katmanı inceleniyor';

  @override
  String get stagePortProbe => 'Kamera portları kontrol ediliyor';

  @override
  String get stageHttpRtsp => 'HTTP/RTSP başlıkları kontrol ediliyor';

  @override
  String get stageCompleted => 'Tamamlandı';

  @override
  String get stageCancelled => 'Durduruldu';

  @override
  String get stageFailed => 'Başarısız';

  @override
  String estimatedDurationLabel(String value) {
    return 'Tahmini süre: $value';
  }

  @override
  String completedInLabel(String elapsed) {
    return 'Tamamlandı ($elapsed).';
  }

  @override
  String get stoppedByUser => 'Kullanıcı tarafından durduruldu.';

  @override
  String errorPrefix(String msg) {
    return 'Hata: $msg';
  }

  @override
  String get advancedSettings => 'Gelişmiş ayarlar';

  @override
  String get rateProfileLabel => 'Hız profili:';

  @override
  String get cameraStarting => 'Kamera denetimi başlatılıyor...';

  @override
  String get cameraFastLanWarning =>
      'Uyarı: fast_lan yalnızca kendi ağınız içindir; ağ ekipmanına daha fazla yük bindirebilir.';

  @override
  String get cameraLayersLabel => 'Keşif katmanları:';

  @override
  String get cameraLayer1Desc =>
      'Katman 1 (LAN) kapsamında mDNS, SSDP, ONVIF WS-Discovery, kamera portları (37777/34567) ve HTTP/RTSP başlık analizi aktiftir. Parola denemesi yapılmaz; HTTP gövdesi okunmaz.';

  @override
  String get cameraPermissionNote =>
      'İzin verilen ağlarda (ev, ofis, konakladığınız otel odası vb.) kullanın.';

  @override
  String get cameraIsolationLimit =>
      'Sınır: Misafir Wi-Fi, istemci izolasyonu (AP isolation) veya ayrı alt ağ/VLAN kullanılan ortamlarda diğer cihazlar bu taramada görünmeyebilir (0 cihaz bulundu ≠ ağ boş).';

  @override
  String get cameraIsolationDetected =>
      'İstemci izolasyonu tespit edildi. Aynı Wi-Fi ağındaki cihazlar gizlenebilir: 0 cihaz bulundu ≠ ağ boş.';

  @override
  String get cameraMulticastLimited =>
      'Çoklu yayın (mDNS/SSDP) yanıtı sınırlı olabilir; ağda cihazlar görünüyor ancak yayın keşfi kısıtlı olabilir (0 bulgu ≠ ağ boş).';

  @override
  String get cameraLayerLan => 'Katman: Yerel ağ';

  @override
  String cameraFalsePositiveWarning(String note) {
    return 'Yanlış pozitif uyarısı: $note';
  }

  @override
  String get cameraMacSource => 'MAC kaynağı';

  @override
  String get cameraMuteKey => 'Susturma anahtarı';

  @override
  String get cameraHeuristicScoreLabel => 'Sezgisel skor';

  @override
  String get cameraEvidenceLabel => 'Kanıtlar:';

  @override
  String get cameraNoIndicators => 'Kamera göstergesi gözlenmedi';

  @override
  String get diagnosticsTitle => 'Teşhis Merkezi';

  @override
  String get diagnosticsTabPortScan => 'TCP Port Tarama';

  @override
  String get diagnosticsTargetIp => 'Hedef IP';

  @override
  String get diagnosticsTargetIpHint => 'Ör. ağ geçidi IP adresi';

  @override
  String get diagnosticsPacketCount => 'Paket sayısı (1-50)';

  @override
  String get diagnosticsTimeoutMs => 'Zaman aşımı (ms, 100-5000)';

  @override
  String get diagnosticsIntervalMs => 'Paketler arası bekleme (ms, 100-5000)';

  @override
  String get diagnosticsStartPing => 'Ping Başlat';

  @override
  String get diagnosticsSentReceived => 'Gönderilen / Alınan';

  @override
  String get diagnosticsPacketLoss => 'Paket kaybı';

  @override
  String get diagnosticsNoteLabel => 'Not';

  @override
  String get diagnosticsMaxHops => 'Maksimum hop (1-30)';

  @override
  String get diagnosticsHopTimeoutMs => 'Hop zaman aşımı (ms, 100-5000)';

  @override
  String get diagnosticsStartTraceroute => 'Traceroute Başlat';

  @override
  String get diagnosticsControlPlaneNote => 'Kontrol düzlemi notu';

  @override
  String get diagnosticsHopTimedOut => '* (zaman aşımı)';

  @override
  String get diagnosticsDomain => 'Alan adı';

  @override
  String get diagnosticsResolvers => 'Resolver listesi (virgülle)';

  @override
  String get diagnosticsRecordType => 'Kayıt tipi:';

  @override
  String get diagnosticsRunDnssec => 'Ayrı DNSSEC testi çalıştır';

  @override
  String get diagnosticsBogusDomain => 'Hatalı DNSSEC negatif test alanı';

  @override
  String get diagnosticsStartDns => 'DNS Testi Çalıştır';

  @override
  String get diagnosticsConsistency => 'Tutarlılık';

  @override
  String get diagnosticsConsistent => 'Tutarlı';

  @override
  String get diagnosticsInconsistent => 'Tutarsız';

  @override
  String get diagnosticsDnssecStatus => 'DNSSEC durumu';

  @override
  String get diagnosticsAdBogus => 'AD biti / Negatif Rcode';

  @override
  String get diagnosticsDnssecNoErrorNote =>
      'Bilgi: Geçerli alanda AD=true görünse de hatalı imza negatif testinde SERVFAIL yerine NOERROR döndüğü için sonuç non_validating sayılır. Bu durum şeffaf UDP/53 yönlendirmesi, doğrulama yapmayan ara çözücü veya yerel filtre kaynaklı olabilir.';

  @override
  String get diagnosticsPortList =>
      'Port listesi / aralığı (ör. 80,443,8000-8005)';

  @override
  String get diagnosticsPresetsLabel => 'Hazır setler:';

  @override
  String get diagnosticsPresetCommon => 'Yaygın';

  @override
  String get diagnosticsPresetCamera => 'Kamera';

  @override
  String get diagnosticsPresetMgmt => 'Yönetim';

  @override
  String get diagnosticsPortTimeoutMs => 'Zaman aşımı (ms, 50-5000)';

  @override
  String get diagnosticsExternalTarget =>
      'Dış hedefe açık onay (explicit_external_target)';

  @override
  String get diagnosticsDefaultOff => 'Varsayılan kapalıdır.';

  @override
  String diagnosticsHighRiskPorts(int count) {
    return '64 porttan fazla ($count port) taranacak; yüksek yük/IDS riskini kabul ediyorum.';
  }

  @override
  String get diagnosticsStartPortScan => 'Port Taraması Başlat';

  @override
  String get diagnosticsTargetMac => 'Hedef Unicast MAC';

  @override
  String get diagnosticsFillFromDevice => 'Kayıtlı cihazdan doldur:';

  @override
  String get diagnosticsLocalPrefix => 'Yerel Arayüz IP/Önek';

  @override
  String diagnosticsActiveSubnet(String subnet) {
    return 'Aktif alt ağ: $subnet';
  }

  @override
  String get diagnosticsDetectedIface => 'Algılanan arayüz:';

  @override
  String get diagnosticsWolNetAddrWarn =>
      'Uyarı: Ağ adresini (.0 gibi) değil, bu bilgisayarın yerel arayüz IP adresini girin.';

  @override
  String diagnosticsWolPreview(String preview, int port) {
    return 'Hedef subnet directed broadcast: $preview:$port (255.255.255.255 kullanılmaz)';
  }

  @override
  String get diagnosticsWolInvalidPrefix =>
      'Geçerli bir yerel IP/önek girin (255.255.255.255 yayını yasaktır).';

  @override
  String get diagnosticsWolBadMac =>
      'Önce geçerli bir unicast MAC adresi girin.';

  @override
  String get diagnosticsSendWol => 'WoL Magic Packet Gönder';

  @override
  String get diagnosticsSending => 'Gönderiliyor...';

  @override
  String get diagnosticsSentPacket => 'Gönderilen paket';

  @override
  String get scanStageIdle => 'Hazır';

  @override
  String get scanStage1 => 'Aşama 1: Pasif komşu / yerel duyuru';

  @override
  String get scanStage2 => 'Aşama 2: Kendi /24 bloğu';

  @override
  String get scanStage3 => 'Aşama 3: Kalan /24 blokları';

  @override
  String get scanStageCompleted => 'Tamamlandı';

  @override
  String get scanStageCancelled => 'Durduruldu (kısmi sonuç kaydedildi)';

  @override
  String get scanStageFailed => 'Başarısız';

  @override
  String get scanStarting => 'Tarama başlatılıyor...';

  @override
  String get scanCancelledSnack =>
      'Tarama durduruldu. O ana kadar bulunan cihazlar kaydedildi.';

  @override
  String eventsStreamError(String msg) {
    return 'Akış bağlantısı hatası: $msg';
  }

  @override
  String get eventsResyncingBanner =>
      'Olay akışı yeniden eşitleniyor (resync_required / 410 Gone)...';

  @override
  String get eventsGoToFindings => 'Bulgulara Git';

  @override
  String get eventsLowConfGateway =>
      'Düşük kimlik güveni: Yeni ağ mı, modem mi değişti? Tek başına kritik saldırı göstergesi değildir.';

  @override
  String eventsNetworkLabel(String id) {
    return 'ağ: $id';
  }

  @override
  String get eventsUnknownDevice => 'Bilinmeyen cihaz';

  @override
  String get networksApproveBaseline => 'Gateway Baseline Onayla';

  @override
  String get networksBaselineTitle => 'Gateway MAC Baseline Onayı';

  @override
  String get networksBaselineSubtitle => 'Yeni ağ mı, modem mi değişti?';

  @override
  String get networksLowConfidenceWarning =>
      'Uyarı: Bu profilin kimlik güveni DÜŞÜK (identity_confidence: low). SSID erişimi olmadan aynı alt ağdaki farklı modemler çakışabilir.';

  @override
  String get networksApprovedMacLabel => 'Onaylanacak Gateway MAC';

  @override
  String get networksApproveAction => 'Baseline Onayla';

  @override
  String get networksConnectionType => 'Bağlantı tipi';

  @override
  String get networksSsidHmac => 'SSID HMAC durumu';

  @override
  String get networksSsidPresent => 'Mevcut (özet)';

  @override
  String get networksSsidNone => 'Yok (null)';

  @override
  String get networksWifiSsidAccess => 'Wi-Fi SSID erişimi';

  @override
  String get networksSubnet => 'Alt ağ (subnet)';

  @override
  String get networksApprovedMac => 'Onaylı Gateway MAC';

  @override
  String get networksCurrentMac => 'Güncel Gateway MAC';

  @override
  String get settingsExportJson => 'Verileri Dışa Aktar (JSON)';

  @override
  String get settingsCopyClipboard => 'Panoya Kopyala';

  @override
  String get settingsSaveLocal => 'Varsayılan Klasöre Kaydet';

  @override
  String get settingsPurgeRecords => 'Verileri Temizle';

  @override
  String get settingsExportWarning =>
      'Uyarı: Dışa aktarılan dosyalar hassas ağ verisi içerir.';

  @override
  String get settingsJsonCopied => 'JSON panoya kopyalandı.';

  @override
  String settingsSavedLabel(String path) {
    return 'Kaydedildi: $path';
  }

  @override
  String get settingsLastPurgeReport => 'Son Temizleme Raporu';

  @override
  String get settingsPurgeStep1Title =>
      'Süresi Dolan Verileri Temizle (Adım 1/2)';

  @override
  String get settingsPurgeStep2Title => 'Kesin Onay (Adım 2/2 — confirm: true)';

  @override
  String get settingsPurgeContinue => 'Devam Et';

  @override
  String get settingsPurgeConfirm => 'Kalıcı Olarak Temizle';

  @override
  String get settingsPurgeIrreversible =>
      'Bu işlem geri alınamaz. Temizleme sonrası canlı olay akışı ve cihaz anlık görüntüsü yeniden eşitlenir.';

  @override
  String get settingsDeletedEvents => 'Silinen olaylar';

  @override
  String get settingsDeletedObservations => 'Silinen gözlemler';

  @override
  String get settingsDeletedScans => 'Silinen tarama kayıtları';

  @override
  String get settingsDeletedDevices => 'Silinen cihazlar';

  @override
  String get settingsDeletedCameraFindings => 'Silinen kamera bulguları';

  @override
  String get settingsDeletedNetworks => 'Silinen ağlar';

  @override
  String get settingsDeletedBackups => 'Silinen yedekler';

  @override
  String get settingsDeletedExports => 'Silinen dışa aktarımlar';

  @override
  String settingsExportError(String msg) {
    return 'Dışa aktarma hatası: $msg';
  }

  @override
  String settingsSaveError(String msg) {
    return 'Dosya kaydetme hatası: $msg';
  }

  @override
  String settingsPurgeError(String msg) {
    return 'Temizleme hatası: $msg';
  }

  @override
  String settingsExportPreview(int count) {
    return 'Dışa aktarma önizlemesi ($count karakter):';
  }

  @override
  String get settingsDeletedRandomDevices => 'Silinen rastgele MAC cihazları';

  @override
  String get settingsDeletedAddresses => 'Silinen adresler';

  @override
  String get settingsRetainedBackups => 'Korunan yedekler';

  @override
  String get settingsRetentionNote => 'Koruma notu';

  @override
  String get settingsNoneValue => 'Yok';

  @override
  String settingsPurgeBody(int days) {
    return 'Bu işlem tüm veritabanını silmez; yalnızca saklama süresi dolmuş kayıtları temizler:\n• $days günden eski olaylar, cihaz gözlemleri, tarama kayıtları ve kamera bulguları\n• 7 günden eski, referanssız, adsız ve bilinmeyen (unknown) rastgele MAC cihazları\n\nGüncel kayıtlar, known/ignored cihazlar, network_profiles ve aktif merge tombstone kayıtları korunur. Yedek .db dosyaları bu düğmede silinmez (delete_backups: false).';
  }

  @override
  String settingsPurgePreviewBlock(
    int events,
    int obs,
    int scans,
    int camera,
    int random,
  ) {
    return '\n\nTahmini silinecek kayıt sayıları:\n• Olaylar: $events\n• Cihaz gözlemleri: $obs\n• Tarama kayıtları: $scans\n• Kamera bulguları: $camera\n• Bilinmeyen rastgele MAC cihazları: $random';
  }

  @override
  String get overviewEngineNotFoundFallback =>
      'netpulse-engine.exe bulunamadı.';

  @override
  String overviewSearchedPaths(String paths) {
    return 'Aranan yollar: $paths';
  }

  @override
  String overviewProgressLine(
    int blocksDone,
    int blocksTotal,
    int hostsDone,
    int hostsTotal,
    int found,
    String rate,
    String elapsed,
  ) {
    return 'Blok: $blocksDone/$blocksTotal · İşlenen: $hostsDone/$hostsTotal · Bulunan: $found · $rate · Süre: $elapsed';
  }

  @override
  String networksBaselineUpdated(String mac) {
    return 'Gateway baseline güncellendi: $mac';
  }

  @override
  String networksBaselineError(String msg) {
    return 'Baseline onay hatası: $msg';
  }

  @override
  String get diagnosticsControlPlaneNoteBody =>
      'Kontrol düzlemi ICMP hız sınırlaması ara hop yanıtlarını geciktirebilir veya düşürebilir.';

  @override
  String get scanDialogTitle => 'Gelişmiş Tarama Seçenekleri';

  @override
  String scanDialogDetectedSubnet(String subnet, int bits) {
    return 'Algılanan alt ağ: $subnet (/ $bits)';
  }

  @override
  String get scanDialogNoSubnet =>
      'Aktif alt ağ bilgisi henüz alınmadı; varsayılan güvenli profil önerilir.';

  @override
  String get scanDialogModeHeading => 'Tarama Modu';

  @override
  String get scanDialogModePassiveTitle => 'Pasif Keşif (passive_only)';

  @override
  String get scanDialogModePassiveDesc =>
      'Yalnızca komşu tablosu ve yerel duyurular; aktif IP süpürme yok.';

  @override
  String get scanDialogModeOwn24Title => 'Kendi /24 Bloğum (own_24)';

  @override
  String get scanDialogModeOwn24Desc =>
      'Yalnızca bulunduğunuz /24 bloğundaki ~254 IP taranır.';

  @override
  String get scanDialogModeSampleTitle => 'Hafif Örnekleme (sample)';

  @override
  String get scanDialogModeSampleDesc =>
      'Pasif kayıtlar + oran-limitli en fazla 16 komşu hedef.';

  @override
  String get scanDialogModeFullTitle => 'Kademeli Tam Alt Ağ (full)';

  @override
  String get scanDialogModeFullDesc =>
      'Önce pasif → kendi /24 → kalan /24 blokları sıralı taranır.';

  @override
  String get scanDialogModeCustomTitle => 'Özel IPv4 CIDR (custom_cidr)';

  @override
  String get scanDialogModeCustomDesc =>
      'Belirttiğiniz IPv4 aralığı (/16–/32) kademeli /24 bloklarla taranır.';

  @override
  String scanDialogModeSubtitle(String desc, int hosts, String duration) {
    return '$desc (~$hosts host · tahmini $duration)';
  }

  @override
  String get scanDialogCustomCidrLabel =>
      'Özel IPv4 CIDR aralığı (ör. 192.168.10.0/24)';

  @override
  String scanDialogCustomCidrHelper(int hosts, String scope) {
    return 'Tahmini host: $hosts · $scope';
  }

  @override
  String get scanDialogScopeExternal => 'Dış / yerel-dışı aralık';

  @override
  String get scanDialogScopePrivate => 'Yerel özel aralık';

  @override
  String get scanDialogAllowExternalTitle =>
      'Dış / yerel-dışı hedefe izin ver (explicit_external_target)';

  @override
  String get scanDialogAllowExternalSub =>
      'Varsayılan kapalıdır. Yalnızca açık yetkiniz olan ağ bloklarında açın.';

  @override
  String get scanDialogRateHeading => 'Hız / Ağ Yükü Profili';

  @override
  String get scanDialogRateGentleDesc =>
      'Nazik profil: kurumsal, kampüs, otel ve hassas ağlar için önerilen düşük yük ayarı.';

  @override
  String get scanDialogRateBalancedDesc =>
      'Dengeli profil: ev ve küçük ofis ağları için orta hız.';

  @override
  String get scanDialogRateFastDesc =>
      'Hızlı profil: yalnızca kendi ağınızda kullanın; ek onay gerektirir.';

  @override
  String get scanDialogHighRiskTitle => 'Yüksek Yük / Geniş Ağ Uyarısı';

  @override
  String get scanDialogHighRiskBody =>
      'Bu seçim switch/NAC/IDS güvenlik alarmlarını tetikleyebilir, bağlantınızı geçici olarak kısıtlayabilir ve uzun sürebilir. İstemci izolasyonu aktifse yalnızca ağ geçidi veya izinli sunucular yanıt verir. İstediğiniz an \"Taramayı Durdur\" düğmesiyle kesebilirsiniz.';

  @override
  String get scanDialogHighRiskAccept =>
      'Yüksek yük, tahmini süre ve olası NAC/IDS riskini kabul ediyorum.';

  @override
  String get scanDialogLargeAuthTitle => 'Bu ağda tarama yetkim/iznim var.';

  @override
  String get scanDialogLargeAuthSub =>
      '/24 üstü ağlarda bu açık onay zorunludur.';

  @override
  String get scanDialogStartButton => 'Taramayı Başlat';

  @override
  String get scanAuthDialogTitle => 'Ağ Yetkisi Onayı Gerekli';

  @override
  String scanAuthDialogBody(String subnet) {
    return 'Algılanan ağ ($subnet) standart /24 bloğundan büyüktür. Bu ağın sahibi olduğunuzu veya tarama yetkiniz/izniniz bulunduğunu onaylayın.\n\nYalnızca bulunduğunuz /24 bloğu Nazik (gentle) modda taranacaktır.';
  }

  @override
  String get scanAuthDialogBodyGeneric =>
      'Bu ağ standart /24 bloğundan büyüktür. Bu ağın sahibi olduğunuzu veya tarama yetkiniz/izniniz bulunduğunu onaylayın.';

  @override
  String get scanAuthConfirmButton => 'Yetkim Var — Taramayı Başlat';

  @override
  String get scanHighRiskDialogConfirmButton => 'Riski Kabul Ediyorum — Başlat';
}
