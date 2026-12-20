# NetPulse Ürün ve UX İlkeleri (`docs/UX_PRINCIPLES.md`)

Bu ilkeler **hem v1.0 İz A (Windows/Linux Masaüstü) hem İz B (Android Mod A) hem de gelecekteki tüm sürümler** için bağlayıcıdır.

## 1. Göz Yormayan Tekil Rehber ve Sözlük Standardı
- Her ana ekranda ve her alt sekmede **tam olarak bir adet**, varsayılanı **kapalı**, tek tıkla açılan **"Bu bölüm nedir? · Terimler"** bileşeni (`SectionGuide`) bulunur. Sekme-gruplu ana kapsayıcılarda (ör. `Teşhis Merkezi`) her sekmenin kendi rehberi varken üst başlık altında mükerrer genel rehber gösterilmez.
- Butonların, kart satırlarının, tablo hücrelerinin veya form alanlarının etrafına uzun açıklamalar ve terim tanımları serpiştirilmez. Kritik güvenlik, yetki, sorumluluk ve geri alınamaz işlem onayları ise doğrudan görünür kalır.
- Her `SectionGuide` metni konuya uzak kullanıcıların da rahatça anlayabileceği sade Türkçeyle tam olarak **4 başlığı** içerir:
  1. **Ne işe yarar?**
  2. **Neden yapılır?**
  3. **Terimler** (o bölüme özel terim–tanım çiftleri)
  4. **Sınırlar / Dikkat**
- Tüm terimler tek merkezde (`network_glossary.dart`) tutulur ve **Ayarlar** ekranından arama + kategori filtrelemeli **Ağ Terimleri Sözlüğü** olarak açılabilir.
- UI metinlerinde ham kod sınıfı adları (`ScanApprovalRequiredException:` vb.) asla gösterilmez; her hata eyleme dönük sade Türkçe mesaja çevrilir.

## 2. Tüm Araçlarda Esneklik + Güvenli Varsayılanlar + Risk Uyarıları
- Mevcut ve gelecekteki her keşif, teşhis ve denetim aracında (İz B Android dahil) önce **güvenli ve düşük yüklü varsayılan** sunulur; kullanıcı isterse isteğe bağlı **"Gelişmiş ayarlar"** panelinden hız profili, zaman aşımı, aralık, kayıt tipi, port seti/aralığı, UDP port veya katman seçimi gibi parametreleri özelleştirebilir.
- Büyük veya hassas ağlarda kullanıcıyı tek bir katı yola sıkıştırmak yerine **kademeli uyarı ve açık onay** kullanılır:
  - `/24` üstü ağ taramalarında yetki onay kutusu (`explicit_approval: true`).
  - `/20` (4.094+ host) ve üstü bloklarda, `full` + `fast_lan` kombinasyonunda, çok geniş port taramasında veya dış/yerel-dışı hedeflerde açık yük/süre/NAC/IDS uyarısı + ikinci onay (`high_risk_confirmed: true`).
  - Her uzun işlem anında durdurulabilir (`CancelToken` / `ctx.Err()`); durdurulduğunda o ana kadar bulunan veriler tutarlı biçimde kaydedilir ve kilit temiz bırakılır.
- **Değişmez Kırmızı Çizgiler:**
  - Frensiz flood / sınırsız eşzamanlılık yasaktır.
  - Parola / kimlik doğrulama denemesi (brute-force) yasaktır.
  - `255.255.255.255` sınırlı WoL yayını ve `ff02::1` / IPv6 `/64` kör süpürme yasaktır.
  - Etiketli gerçek değerlendirme seti tamamlanana kadar `calibrated_confidence: null` kalır; kamera ekranında `%` kesinlik gösterilmez.
  - Manyetometre gizli kamera / RF dedektörü olarak sunulmaz.

## 3. Geriye Uyumluluk ve Sözleşme Disiplini
- Yeni araç esneklik seçenekleri `contracts/openapi.yaml` (OpenAPI 3.1) üzerinde yalnızca gerçekten motor desteği gerektiğinde **opsiyonel ve geriye uyumlu** alan olarak eklenir.
- Yeni alan eklendiğinde `scripts/validate_openapi.py`, `scripts/validate_golden.py` ve ardışık 2 üretim deterministik `oapi-codegen` / `swagger_parser --check` kontrolleri geçirilir.
- `nullable: true` ve dış `$ref` yasaktır; `type: ["...", "null"]` ve `oneOf` + `null` kullanılır.
