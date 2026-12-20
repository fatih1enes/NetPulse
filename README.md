# NetPulse

[![CI Tier 1 - Fast PR Gate](https://github.com/fatih1enes/NetPulse/actions/workflows/ci-fast-pr.yml/badge.svg)](https://github.com/fatih1enes/NetPulse/actions/workflows/ci-fast-pr.yml)
[![CI Tier 2 - Windows Gate](https://github.com/fatih1enes/NetPulse/actions/workflows/ci-windows-gate.yml/badge.svg)](https://github.com/fatih1enes/NetPulse/actions/workflows/ci-windows-gate.yml)

Yerel öncelikli (local-first) LAN cihaz keşfi, ağ teşhisi ve Katman 1 kamera/ortam güvenliği denetim aracı. Tüm veriler yalnızca kullanıcının kendi cihazında tutulur; bulut hesabı veya telemetri yoktur.

> `ci-android-gate.yml` (Android derleme kapısı) sonraki Android geliştirme aşaması, `oui-refresh.yml` (IEEE OUI veritabanı güncellemesi) ise haftalık / elle tetiklenen bakım akışı kapsamındadır.

## Ne Yapar?
- **Kademeli ve güvenli LAN keşfi:** IPv4/IPv6 komşu tablosu (`GetIpNetTable2` / `SendARP`), ICMP/TCP yoklamaları ve IEEE 36/28/24-bit OUI eşleştirmesi ile cihaz envanteri oluşturur. `/24` üstü ağlarda açık onay, `/20+` veya `fast_lan` taramalarında ikinci risk onayı ister; `passive_only`, `own_24`, `sample`, `full` (üst sınır `/16`) ve `custom_cidr` modları ile hız profilleri (`gentle`, `balanced`, `fast_lan`) sunar.
- **Ağ teşhis merkezi:** Canlı ilerleme ve iptal destekli Ping, Traceroute (`icmp_ttl`), DNS & DNSSEC (`DO=1` + negatif `SERVFAIL` testi), aktif yerel arayüz önekleriyle sınırlı TCP port tarama ve yalnızca alt ağ yönlendirilmiş yayın kullanan Wake-on-LAN araçları.
- **Katman 1 (LAN) kamera denetimi (`v1.0.0` kapsamı):** `v1.0.0` masaüstü sidecar sürümünde aktif olarak yalnızca **`http_rtsp_banner`** (HTTP/RTSP yanıt başlıkları — gövde okunmaz, parola denenmez) katmanı ve IEEE OUI / kural motoru değerlendirmesi çalıştırılır; `mdns`, `ssdp`, `onvif` ve `port_probe` katmanlarının sidecar kamera denetimine bağlanması `v1.1` kapsamındadır.
- **Yerel olay akışı ve gizlilik araçları:** Monoton `seq` + `snapshot_seq` destekli SSE olay akışı, saklama süresi önizlemesi, tek çağrılık JSON dışa aktarma ve WAL truncate temizleme.

## Ne Yapmaz / Bilinen Sınırlar
- **Harici RF/SDR donanımı yoktur:** ESP32, nRF24, CC1101, HackRF veya harici dongle kullanılmaz.
- **Parola / kimlik doğrulama denemesi yapılmaz:** Brute-force, varsayılan parola denemesi veya yetkisiz erişim girişimi kapsam dışıdır.
- **Çevrimdışı / SD kartlı kameraları tespit edemez:** Ağa bağlı olmayan cihazlar LAN veya protokol taramasıyla görülemez.
- **Kalibrasyonsuz güven yüzdesi üretilmez:** Gerçek etiketli cihaz değerlendirme seti tamamlanana kadar `calibrated_confidence` alanı `null` kalır; sezgisel skorlar olasılık/yüzde değildir.
- **İstemci izolasyonu sınırı:** Misafir Wi-Fi, AP isolation veya ayrı VLAN bulunan ağlarda diğer cihazlar görünmeyebilir (`0 cihaz bulundu ≠ ağ boş`).
- **Ağ güvenliği kırmızı çizgileri:** `255.255.255.255` sınırlı WoL yayını ve `ff02::1` / IPv6 `/64` kör süpürme yasaktır. Yalnızca sahibi olduğunuz veya tarama izniniz bulunan ağlarda kullanın.

## Mimari Özet
- **Go Yerel Motoru (`engine-go/`):** `CGO_ENABLED=0` ile derlenen tekil masaüstü sidecar ikilisi (`127.0.0.1:0` loopback, `stdin` üzerinden oturumluk Bearer token, `Origin`/`Sec-Fetch-*` ve query-string token reddi, tekil örnek kilidi ve ebeveyn kapandığında **`stdin` EOF** ile temiz kapanış).
- **Tek Kaynak Sözleşme (`contracts/openapi.yaml`):** OpenAPI 3.1 (gömülü şemalar, `type: ["...", "null"]`), `oapi-codegen` (Go) ve `swagger_parser` (Dart/Dio) ile deterministik kod üretimi.
- **Flutter Masaüstü Arayüzü (`app-flutter/`):** `flutter_riverpod` durum yönetimi, `go_router` gezinmesi, bölüm başına kapalı tekil `SectionGuide` ve canlı araç ilerleme kartı (`LiveActivityCard`).
- **SQLite Depolama:** `modernc.org/sqlite` üzerinde tek yazıcı + `query_only` okuyucu havuzu, WAL modu, `DELETE` modunda Online Backup API yedekleri ve kurulum başına rastgele 32 bayt `ssid_hmac` anahtarı.

## Kurulum, Paketleme ve Geliştirme

### Gereksinimler (Windows Masaüstü)
- **İşletim sistemi:** Windows 10 22H2+ (x64) (Windows 11 tam destekli).
- **Çalışma zamanı kütüphanesi:** `netpulse_app.exe` ikilisi `MSVCP140.dll`, `VCRUNTIME140.dll` ve `VCRUNTIME140_1.dll` kütüphanelerini kullanır. Çoğu Windows sisteminde kurulu gelir; eksik DLL uyarısı alırsanız Microsoft'un resmi **Microsoft Visual C++ 2015–2022 Redistributable (x64)** paketini kurun.
- **İmza ve SmartScreen durumu:** Taşınabilir paket şu an **imzasızdır** ve henüz açık kaynak lisans dosyası (`LICENSE`) eklenmemiştir. İndirilen `.zip` dosyasını açmadan önce sağ tıklayıp **Özellikler → Engellemeyi kaldır (Unblock)** seçeneğini işaretleyebilir veya ilk açılışta Windows SmartScreen ekranında **Ek bilgi → Yine de çalıştır** adımını kullanabilirsiniz.

### İndirme ve Taşınabilir Paketi Çalıştırma
1. Yayınlandığında taşınabilir `.zip` ve `.sha256` dosyalarını [GitHub Releases](https://github.com/fatih1enes/NetPulse/releases) sayfasından indirin (veya aşağıda anlatıldığı gibi kaynaktan üretin).
2. Dosya bütünlüğünü doğrulayın:

```powershell
# Windows PowerShell doğrulaması
$expected = (Get-Content .\NetPulse-v1.0.0-windows-x64.zip.sha256).Split(' ')[0].Trim().ToLowerInvariant()
$actual = (Get-FileHash .\NetPulse-v1.0.0-windows-x64.zip -Algorithm SHA256).Hash.ToLowerInvariant()
if ($actual -eq $expected) { "SHA256 OK" } else { throw "SHA256 UYUŞMADI" }
```

```bash
# Linux / macOS / Git Bash (POSIX) doğrulaması
sha256sum -c NetPulse-v1.0.0-windows-x64.zip.sha256
```

3. `.zip` arşivini açın, **oluşan `NetPulse-v1.0.0-windows-x64\` klasörünün içine girin** ve `netpulse_app.exe` dosyasını çalıştırın (`netpulse-engine.exe` ve `ieee_prefixes.db` aynı klasörde durmalıdır).

### Yerel Veri Konumu ve Kaldırma
- Uygulama yerel SQLite veritabanını ve migrasyon yedeklerini **`%LOCALAPPDATA%\NetPulse\`** (`netpulse.db` ve `backups\`) altında saklar (uygulama klasörüne yazmaz).
- Kaldırmak için: açık NetPulse penceresini kapatın, taşınabilir `NetPulse-v1.0.0-windows-x64\` klasörünü silin ve yerel geçmişi de temizlemek istiyorsanız PowerShell'de şu komutu çalıştırın:

```powershell
Remove-Item -Path "$env:LOCALAPPDATA\NetPulse" -Recurse -Force
```

### Kaynaktan Taşınabilir Release Paketi (`.zip`) Oluşturma
Canlı `data\ieee_prefixes.db` dosyası depo boyutunu korumak için git'te tutulmaz. Paketleme betiğini çalıştırmadan önce resmi IEEE CSV kayıtlarından OUI veritabanını üretin:

```powershell
python scripts\build_oui_db.py --fetch-live --output data\ieee_prefixes.db
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\package_windows_release.ps1
```

Çıktı olarak `dist\NetPulse-v1.0.0-windows-x64.zip` ve LF satır sonlu `dist\NetPulse-v1.0.0-windows-x64.zip.sha256` üretilir; betik ayrıca paketi Türkçe karakter ve boşluk içeren geçici bir yola açarak `--sidecar` + `ieee_live` OUI duman testini çalıştırır.

### Geliştirici Hızlı Başlatma (`Debug\`)
Depo kökündeki başlatıcı `Debug\` ikilileri mevcutsa doğrudan ayrık başlatır; eksikse veya `--rebuild` verilirse derleyip çalıştırır:

```powershell
.\Launch-NetPulse.cmd
# veya yeniden derlemek için:
.\Launch-NetPulse.cmd --rebuild
```

Go motorunu tek başına derleyip `Debug\` dizinine güncellemek için:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\run_desktop_dev.ps1
```

### Temel Doğrulama Komutları

```powershell
# Sözleşme ve altın veri seti doğrulama
python scripts\validate_openapi.py
python scripts\validate_golden.py

# Go motoru (release derlemesinde CGO_ENABLED=0, -race testlerinde 64-bit MinGW + CGO_ENABLED=1)
cd engine-go
go vet -unsafeptr ./...
$env:CGO_ENABLED="1"; go test -race -count=1 ./...

# Flutter analiz ve test
cd ..\app-flutter
flutter analyze
flutter test

# Bilinen bir /24 ağda duman testi (isteğe bağlı saha doğrulaması)
cd ..
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\smoke_test.ps1
```

> **Not:** Gerçek etiketli kamera değerlendirme seti (`fixtures/labeled_devices/`) tamamlanana kadar `calibrated_confidence` değeri her zaman `null` kalır ve yüzde (`%`) kesinlik skoru gösterilmez.

## Dokümantasyon
- [Ürün ve UX İlkeleri](docs/UX_PRINCIPLES.md)
- [Yol Haritası](docs/ROADMAP.md)
- [Teknik Doğrulama Raporları (`docs/spikes/`)](docs/spikes/README.md)
- [Üçüncü Taraf Lisans Bildirimleri](THIRD_PARTY_NOTICES.md)
