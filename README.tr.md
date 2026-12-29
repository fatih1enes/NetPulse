# NetPulse

[English](README.md) | **Türkçe**

[![CI Tier 1 - Fast PR Gate](https://github.com/fatih1enes/NetPulse/actions/workflows/ci-fast-pr.yml/badge.svg)](https://github.com/fatih1enes/NetPulse/actions/workflows/ci-fast-pr.yml)
[![CI Tier 2 - Windows Gate](https://github.com/fatih1enes/NetPulse/actions/workflows/ci-windows-gate.yml/badge.svg)](https://github.com/fatih1enes/NetPulse/actions/workflows/ci-windows-gate.yml)
[![License: Apache-2.0](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](LICENSE)

**Ağında hangi cihazlar var, bunlar ne ve olağandışı bir şey var mı, gör.**

NetPulse ücretsiz ve açık kaynaklı bir Windows uygulamasıdır. Taramayı başlatırsın; ağında bulduğu telefon, bilgisayar, televizyon, kamera ve diğer cihazları listeler. Her şey kendi bilgisayarında kalır: hesap, bulut, telemetri veya ek sürücü yoktur.

**[⬇ Windows için indir](https://github.com/fatih1enes/NetPulse/releases/latest)** · arşivi aç ve `netpulse_app.exe` dosyasını çalıştır ([ayrıntılar](#kurulum-paketleme-ve-geliştirme))

### Neler yapabilirsin?
- **Cihazlarını gör:** ad, IP adresi, üretici ve yaygın açık portlar. Cihazlara kendi adını ver, tanıdıklarını işaretle.
- **Taramalar arasındaki değişiklikleri fark et:** yeni bilinmeyen cihazlar, ayrılan cihazlar ve adres çakışmaları olay listesinde görünür.
- **Ağdaki kameraları ara:** bağlı cihazlarda kamera belirtisi arar ve her sonucun kanıtını gösterir. Ağına bağlı olmayan kameraları bulamaz.
- **Sorun gider:** ping, traceroute, DNS, port tarama ve Wake-on-LAN tek yerde.
- **Kendine göre kullan:** Türkçe ve İngilizce, açık ve koyu tema, CSV ve JSON dışa aktarma.

> Yalnızca sahibi olduğun veya tarama iznin bulunan ağları tara.
>
> Uygulama henüz dijital olarak imzalı değil; ilk çalıştırmada Windows SmartScreen uyarı gösterebilir.

---

## Ekran Görüntüleri

| Genel Bakış | Cihaz Envanteri |
| :---: | :---: |
| ![NetPulse Genel Bakış](docs/images/overview.png) | ![NetPulse Cihaz Envanteri](docs/images/devices.png) |

| Teşhis Merkezi (Ping) | Kamera & Ortam Güvenliği (Canlı) |
| :---: | :---: |
| ![NetPulse Teşhis Merkezi Ping](docs/images/diagnostics.png) | ![NetPulse Kamera Denetimi](docs/images/camera-audit.png) |

<sub>*Cihaz Envanteri ekran görüntüsündeki kişisel hostname ve kısa MAC değerleri gizlilik amacıyla maskelenmiştir.*</sub>

---

## Ne Yapmaz / Bilinen Sınırlar
- **Harici RF/SDR donanımı yoktur:** ESP32, nRF24, CC1101, HackRF veya harici dongle kullanılmaz.
- **Parola / kimlik doğrulama denemesi yapılmaz:** Brute-force, varsayılan parola denemesi veya yetkisiz erişim girişimi kapsam dışıdır.
- **Çevrimdışı / SD kartlı kameraları tespit edemez:** Ağa bağlı olmayan cihazlar LAN veya protokol taramasıyla görülemez.
- **Kalibrasyonsuz güven yüzdesi üretilmez:** Gerçek etiketli cihaz değerlendirme seti (`>= 3` kamera/NVR üreticisi ve `>= 5` negatif cihaz sınıfı) tamamlanana kadar `calibrated_confidence` alanı `null` kalır; sezgisel skorlar `%` kesinlik olarak sunulmaz.
- **Manyetometre ile sahte "gizli kamera" vaadi yoktur:** Pusula/manyetometre sensörü kamera veya RF dedektörü olarak sunulmaz.
- **İstemci izolasyonu sınırı:** Misafir Wi-Fi, AP isolation veya ayrı VLAN bulunan ağlarda diğer cihazlar görünmeyebilir (`0 cihaz bulundu ≠ ağ boş`).
- **Ağ güvenliği kırmızı çizgileri:** `255.255.255.255` sınırlı WoL yayını ve `ff02::1` / IPv6 `/64` kör süpürme yasaktır. Yalnızca sahibi olduğunuz veya tarama izniniz bulunan ağlarda kullanın.

---

## Teknik Özellikler
- **Kademeli ve güvenli LAN keşfi:** IPv4/IPv6 komşu tablosu (`GetIpNetTable2` / sınırlı `SendARP`), ICMP/TCP yoklamaları, yerel 36/28/24-bit IEEE OUI SQLite veritabanı (`MA-L`/`MA-M`/`MA-S`) ve sınırlı süreli paralel zenginleştirme (`rDNS` PTR, saf Go `NBNS` UDP 137, `mDNS`, `SSDP` + SSRF-güvenli UPnP XML, `ONVIF WS-Discovery`) ile cihaz adları, servisler, açık portlar ve deterministik kategoriler çıkarır. `/24` üstü ağlarda açık onay, `/20+`, `full` + `fast_lan` veya yerel-dışı `custom_cidr` taramalarında ikinci risk onayı ister (`passive_only`, `own_24`, `sample`, `/16` üst sınırlı `full`, `custom_cidr`; `gentle`/`balanced`/`fast_lan` profilleri).
- **Ağ teşhis merkezi:** Canlı ilerleme ve anında iptal destekli **Ping** (P50/P95/jitter), **Traceroute** (`icmp_ttl`), çoklu çözümleyicili **DNS & DNSSEC** (`DO=1` + negatif `SERVFAIL` testi), aktif yerel arayüz önekleriyle sınırlı **TCP Port Tarama** ve yalnızca alt ağ yönlendirilmiş yayın kullanan **Wake-on-LAN** araçları — cihaz detay ekranından tek tıkla hedef IP/MAC dolu olarak açılır.
- **Kanıt tabanlı Katman 1 kamera denetimi:** 5 Katman 1 (LAN) katmanının tamamı aktiftir (`mdns`, `ssdp`, `onvif`, `37777`/`34567` dahil `port_probe` ve `http_rtsp_banner` — HTTP/RTSP `Server` ve `WWW-Authenticate` başlıkları; yanıt gövdesi okunmaz, parola denenmez) ve IEEE OUI / kural motoru (`data/fingerprint_rules.json`) ile değerlendirilir.
- **Masaüstü cilası ve gizlilik araçları:** Material 3 **Açık / Koyu / Sistem** teması, **İngilizce / Türkçe (`l10n`)** dil desteği, sayısal IPv4 sıralama, kategori ikon/filtreleri, formül-güvenli RFC 4180 **CSV dışa aktarım**, monoton `seq` + `snapshot_seq` destekli olay akışı (`410 Gone` / `resync_required` kurtarma), saklama süresi önizlemesi, tek tık JSON dışa aktarma ve WAL truncate temizleme.

---

## Desteklenen Platformlar

| Platform | Durum |
|---|---|
| **Windows 11 (x64)** | Destekleniyor |
| **Windows 10 22H2 (x64)** | Elden geldiğince |
| **Android, Linux** | Şu an planlanmıyor |
| **macOS, iOS** | Kapsam dışı |

Depoda Android ve Linux için erken aşama altyapı kodu duruyor, ancak ikisi de çalışan bir uygulama değil.

---

## Mimari Özet
- **Go Yerel Motoru (`engine-go/`):** `CGO_ENABLED=0` ile derlenen tekil masaüstü sidecar ikilisi (`127.0.0.1:0` loopback, `stdin` üzerinden 256-bit oturumluk Bearer token, `Origin`/`Sec-Fetch-*` ve query-string token reddi, tekil örnek kilidi, ebeveyn kapandığında `stdin` EOF ile temiz kapanış, `debug/pe` ile doğrulanmış 0 MinGW DLL bağımlılığı).
- **Tek Kaynak Sözleşme (`contracts/openapi.yaml`):** OpenAPI 3.1 (gömülü şemalar, `type: ["string", "null"]`, `nullable: true` yok), `oapi-codegen` (Go) ve `swagger_parser` (Dart/Dio) ile deterministik kod üretimi, Node.js olmadan Python doğrulaması.
- **Flutter Masaüstü Arayüzü (`app-flutter/`):** `flutter_riverpod` durum yönetimi, `go_router` gezinmesi, açılışta otomatik sidecar başlatma, Material 3 Açık/Koyu/Sistem teması, EN/TR `flutter_localizations`, bölüm başına kapalı tekil `SectionGuide`, aranabilir sözlük ve canlı iptal edilebilir araç kartı (`LiveActivityCard`).
- **SQLite Depolama:** `modernc.org/sqlite` üzerinde tek yazıcı + `query_only` okuyucu havuzu, WAL modu, migrasyon öncesi `DELETE` modunda yerel Online Backup API yedekleri ve kurulum başına rastgele 32 bayt `ssid_hmac` anahtarı (ham SSID saklanmaz).

---

## Kurulum, Paketleme ve Geliştirme

### Gereksinimler (Windows Masaüstü)
- **İşletim sistemi:** Windows 11 (x64, tam destek) veya Windows 10 22H2+ (x64, best-effort).
- **Çalışma zamanı kütüphanesi:** `netpulse_app.exe` ikilisi `MSVCP140.dll`, `VCRUNTIME140.dll` ve `VCRUNTIME140_1.dll` kütüphanelerini kullanır. Çoğu Windows sisteminde kurulu gelir; eksik DLL uyarısı alırsanız Microsoft'un resmi **Microsoft Visual C++ 2015–2022 Redistributable (x64)** paketini kurun.
- **İmza ve SmartScreen durumu:** Taşınabilir v1.0 paketi şu an **imzasızdır** (SignPath Foundation açık kaynak kod imzalama başvurusu v1.0 sonrası planlanmaktadır). İndirilen `.zip` dosyasını açmadan önce sağ tıklayıp **Özellikler → Engellemeyi kaldır (Unblock)** seçeneğini işaretleyebilir veya ilk açılışta Windows SmartScreen ekranında **Ek bilgi → Yine de çalıştır** adımını kullanabilirsiniz.

### İndirme ve Taşınabilir Paketi Çalıştırma
1. Taşınabilir `.zip` ve `.sha256` dosyalarını [GitHub Releases](https://github.com/fatih1enes/NetPulse/releases) sayfasından indirin (veya aşağıda anlatıldığı gibi kaynaktan üretin).
2. Dosya bütünlüğünü doğrulayın:

```powershell
# Windows PowerShell doğrulaması
$expected = (Get-Content .\NetPulse-v1.0.1-windows-x64.zip.sha256).Split(' ')[0].Trim().ToLowerInvariant()
$actual = (Get-FileHash .\NetPulse-v1.0.1-windows-x64.zip -Algorithm SHA256).Hash.ToLowerInvariant()
if ($actual -eq $expected) { "SHA256 OK" } else { throw "SHA256 UYUŞMADI" }
```

```bash
# Linux / macOS / Git Bash (POSIX) doğrulaması
sha256sum -c NetPulse-v1.0.1-windows-x64.zip.sha256
```

3. `.zip` arşivini açın, **oluşan `NetPulse-v1.0.1-windows-x64\` klasörünün içine girin** ve `netpulse_app.exe` dosyasını çalıştırın (`netpulse-engine.exe` ve `ieee_prefixes.db` aynı klasörde durmalıdır).

### Yerel Veri Konumu ve Kaldırma
- Uygulama yerel SQLite veritabanını, tema/dil tercihlerini ve migrasyon yedeklerini **`%LOCALAPPDATA%\NetPulse\`** (`netpulse.db`, `preferences.json` ve `backups\`) altında saklar (uygulama klasörüne yazmaz).
- Her açılışta 30 günden eski geçmişi ve 7 gündür görülmeyen, bilinmeyen, adsız rastgele MAC cihazlarını siler. Saklamak istiyorsanız önce dışa aktarın; yedeklere dokunulmaz.
- Kaldırmak için: açık NetPulse penceresini kapatın, taşınabilir `NetPulse-v1.0.1-windows-x64\` klasörünü silin ve yerel geçmişi de temizlemek istiyorsanız PowerShell'de şu komutu çalıştırın:

```powershell
Remove-Item -Path "$env:LOCALAPPDATA\NetPulse" -Recurse -Force
```

### Kaynaktan Taşınabilir Release Paketi (`.zip`) Oluşturma
Canlı `data\ieee_prefixes.db` dosyası depo boyutunu korumak için git'te tutulmaz. Paketleme betiğini çalıştırmadan önce resmi IEEE CSV kayıtlarından OUI veritabanını üretin:

```powershell
python -m pip install -r scripts\requirements.txt
python scripts\build_oui_db.py --fetch-live --output data\ieee_prefixes.db
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\package_windows_release.ps1
```

Çıktı olarak `dist\NetPulse-v1.0.1-windows-x64.zip` ve LF satır sonlu `dist\NetPulse-v1.0.1-windows-x64.zip.sha256` üretilir; betik ayrıca paketi Türkçe karakter ve boşluk içeren geçici bir yola açarak `--sidecar` + `ieee_live` OUI duman testini çalıştırır.

### Geliştirici Hızlı Başlatma (`Debug\`)
`scripts\launch_dev.cmd` başlatıcısı `Debug\` ikilileri mevcutsa doğrudan ayrık başlatır; eksikse veya `--rebuild` verilirse derleyip çalıştırır:

```powershell
.\scripts\launch_dev.cmd
# veya yeniden derlemek için:
.\scripts\launch_dev.cmd --rebuild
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
python -m unittest discover -s scripts -p "test_oui_db.py" -v

# Go motoru (release derlemesinde CGO_ENABLED=0, -race testlerinde 64-bit MinGW + CGO_ENABLED=1)
cd engine-go
go vet -unsafeptr ./...
$env:CGO_ENABLED="0"; go test -count=1 ./...
$env:CGO_ENABLED="1"; go test -race -count=1 ./...

# Flutter analiz ve test
cd ..\app-flutter
flutter analyze
flutter test --timeout 30s

# Bilinen bir /24 ağda duman testi (isteğe bağlı saha doğrulaması)
cd ..
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\smoke_test.ps1
```

---

## Lisans ve Üçüncü Taraf Bildirimleri

NetPulse **[Apache License 2.0](LICENSE)** ile lisanslanmıştır.

Üçüncü taraf kütüphane lisansları ve IEEE Registration Authority OUI (`MA-L`/`MA-M`/`MA-S`) ham CSV yeniden dağıtım/atıf bilgileri **[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)** dosyasında yer alır.

## Dokümantasyon
- [English README (`README.md`)](README.md)
- [Güvenlik Politikası (`SECURITY.md`)](SECURITY.md)
- [Katkı Rehberi (`CONTRIBUTING.md`)](CONTRIBUTING.md)
- [Değişiklik Günlüğü (`CHANGELOG.md`)](CHANGELOG.md)
- [Yol Haritası (`docs/ROADMAP.md`)](docs/ROADMAP.md)
- [Ürün ve UX İlkeleri (`docs/UX_PRINCIPLES.md`)](docs/UX_PRINCIPLES.md)
- [Teknik Doğrulama Raporları (`docs/spikes/`)](docs/spikes/README.md)
- [Üçüncü Taraf Lisans Bildirimleri (`THIRD_PARTY_NOTICES.md`)](THIRD_PARTY_NOTICES.md)
