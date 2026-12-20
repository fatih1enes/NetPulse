# Third-Party Notices & Lisans Kayıtları

NetPulse bağımlılık ve referans lisans kayıtları. Kapalı kaynak / çift lisans ihtimaline (§9 A2) karşı copyleft bileşenler açıkça ayrılır.

## Yasaklı / Referans Dışı Bırakılanlar
- **NETworkManager (`GPL-3.0`)**: Kod veya mimari kopyalama yasaktır.
- **Nmap (`NPSL`)**: Dağıtım ve ticari kısıtlamalar nedeniyle gömülmez.
- **Npcap**: v2.0 Pro opsiyonel fazına kadar bağımlılık değildir; yeniden dağıtım lisansı ayrıca değerlendirilecektir.

## Geliştirme / CI Araçları (Ürün İkilisine Bağlanmaz)
- **`golangci-lint/v2` (`v2.16.0`) — `GPL-3.0`**: Yalnızca CI / yerel statik analiz CLI aracıdır; üretilen binary'ye veya uygulamaya link edilmez.
- **Go (`1.27.5`) — `BSD-3-Clause`**
- **WinLibs MinGW-w64 x86_64 (`16.2.0-14.0.0-r3`) — Çoklu lisans (GCC Runtime Library Exception)**: Yalnızca `CGO_ENABLED=1 -race` testleri içindir; üretim derlemeleri `CGO_ENABLED=0` ile alınır ve `debug/pe` testiyle MinGW DLL import edilmediği doğrulanır.
- **Flutter (`3.50.3`) / Dart (`3.14.3`) — `BSD-3-Clause`**
- **Android SDK / AGP `9.x` — Apache-2.0 / Android SDK Lisansı**
- **Python (`3.13.14`) — PSF-2.0**

## Planlanan & Doğrulanan Paket Lisansları (Özet)
Sabitlenmiş tam sürüm listesi için [`engine-go/go.mod`](engine-go/go.mod), [`app-flutter/pubspec.yaml`](app-flutter/pubspec.yaml) ve [`scripts/requirements.txt`](scripts/requirements.txt) dosyalarına bakın. Doğrulanan tüm ürün çalışma zamanı adayları permissive lisanslıdır (`MIT`, `BSD-2-Clause`, `BSD-3-Clause`, `Apache-2.0`, `ISC`).

- Go adayları: `golang.org/x/sys` (BSD-3-Clause), `golang.org/x/net` (BSD-3-Clause), `golang.org/x/vuln` (BSD-3-Clause, CLI), `modernc.org/sqlite` (BSD-3-Clause), `github.com/oapi-codegen/oapi-codegen/v2` (Apache-2.0, codegen CLI), `github.com/coder/websocket` (ISC), `github.com/brutella/dnssd` (MIT), `github.com/huin/goupnp` (BSD-2-Clause), `github.com/miekg/dns` (BSD-3-Clause).
- Dart/Flutter adayları: `dio` (MIT), `swagger_parser` (MIT, dev codegen), `flutter_riverpod` (MIT), `drift` (MIT), `sqlite3` (MIT), `pigeon` (BSD-3-Clause, dev codegen), `fl_chart` (MIT), `flutter_secure_storage` (BSD-3-Clause), `go_router` (BSD-3-Clause).
- Python araç bağımlılıkları (`scripts/requirements.txt`): `PyYAML` (MIT), `jsonschema` (MIT), `openapi-spec-validator` (Apache-2.0).
