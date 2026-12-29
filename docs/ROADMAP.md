# Yol Haritası

| Aşama | Durum | Kapsam |
|---|---|---|
| **v1.0 — Windows Sidecar (Taşınabilir Masaüstü)** | Tamamlandı (`scripts/package_windows_release.ps1`) | Windows 10 22H2+ (x64) için `CGO_ENABLED=0` Go sidecar, OpenAPI 3.1 sözleşme ve Go/Dart deterministik kod üretimi, kademeli LAN keşfi, SQLite WAL + Online Backup API, canlı SSE olay akışı, canlı ilerleme/iptalli teşhis araçları, Katman 1 kamera denetimi, canlı IEEE OUI DB ve imzasız taşınabilir `.zip` + `.sha256` paketi. |
| **v1.0 — Açık Saha Doğrulamaları** | Devam ediyor | Bilinen bir `/24` ağda `scripts/smoke_test.ps1` (`ip_accuracy`, `duration_p50_p95_ms`) doğrulaması, çoklu arayüz/Firewall doğrulaması (`S-05`) ve en az 3 kamera/NVR üreticisi + 5 negatif sınıftan oluşan gerçek etiketli değerlendirme seti (`fixtures/labeled_devices/`). |
| **İz B — Android Mod A** | Şu an planlanmıyor | Kotlin adaptörü (`Pigeon`), kullanıcı tetiklemeli yerel LAN taraması, Katman 1 kamera denetimi, sistem ping / TCP fallback teşhis araçları ve AGP 9 eklenti uyumluluk doğrulaması (`S-02` tekrarı). |
| **v1.1a — Windows Service ve Eşleştirilmiş Mobil** | Windows Service planlandı; mobil kısmı şu an planlanmıyor | `%ProgramData%\NetPulse\` servis kurulumu, SDDL DACL izolasyonu, TLS/mTLS yerel eşleştirme ve çapraz oturum kilit doğrulaması (`S-03` Session 0 testi). |
| **v1.1b+ — İleri İzleme** | Planlandı | Uzun süreli değişim izleme, opsiyonel DoH karşılaştırması ve kural motoru kalibrasyon iyileştirmeleri (yalnızca gerçek etiketli set eşiği sağlandıktan sonra). |
| **v2.0 — Gelişmiş Modüller** | Ertelendi | Opsiyonel paket yakalama / genişletilmiş protokol analizleri (lisans ve dağıtım değerlendirmesine tabi). |
