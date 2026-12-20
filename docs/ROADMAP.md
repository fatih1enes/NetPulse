# Yol Haritası

| Aşama | Durum | Kapsam |
|---|---|---|
| **v1.0 — PC Çekirdek (Windows / Linux)** | Kod tamamlandı; saha doğrulamaları sürüyor | `CGO_ENABLED=0` Go sidecar, OpenAPI 3.1 sözleşme ve Go/Dart deterministik kod üretimi, kademeli LAN keşfi, SQLite WAL + Online Backup API, canlı SSE olay akışı, teşhis araçları (Ping, Traceroute, DNS/DNSSEC, Port Tarama, WoL), Katman 1 kamera denetimi ve canlı ilerleme/iptal arayüzü. |
| **v1.0 — Açık Saha Adımları** | Devam ediyor | Canlı IEEE OUI veritabanı üretimi (`scripts/build_oui_db.py --fetch-live` / `oui-refresh.yml`), çok cihazlı `/24` ağda `scripts/smoke_test.ps1` doğrulaması, çoklu arayüz/Firewall doğrulaması (`S-05`) ve en az 3 kamera/NVR üreticisi + 5 negatif sınıftan oluşan gerçek etiketli değerlendirme seti (`fixtures/labeled_devices/`). |
| **v1.0 — Android Mod A** | Planlandı | Kotlin adaptörü (`Pigeon`), kullanıcı tetiklemeli yerel LAN taraması, Katman 1 kamera denetimi, sistem ping / TCP fallback teşhis araçları ve temel AGP 9 eklenti uyumluluk doğrulaması (`S-02` tekrarı). |
| **v1.1a — Windows Service ve Eşleştirilmiş Mobil** | Planlandı | `%ProgramData%\NetPulse\` servis kurulumu, SDDL DACL izolasyonu, TLS/mTLS yerel eşleştirme ve çapraz oturum kilit doğrulaması (`S-03` Session 0 testi). |
| **v1.1b+ — İleri İzleme** | Planlandı | Uzun süreli değişim izleme, opsiyonel DoH karşılaştırması ve kural motoru kalibrasyon iyileştirmeleri (yalnızca gerçek etiketli set eşiği sağlandıktan sonra). |
| **v2.0 — Gelişmiş Modüller** | Ertelendi | Opsiyonel paket yakalama / genişletilmiş protokol analizleri (lisans ve dağıtım değerlendirmesine tabi). |
