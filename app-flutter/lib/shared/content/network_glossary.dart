import 'package:netpulse_app/shared/widgets/section_guide.dart';

/// Single centralized source of truth for all SectionGuide panels and the
/// searchable Network Terms Glossary in Settings (`docs/UX_PRINCIPLES.md`).
const SectionGuideContent kGuideOverview = SectionGuideContent(
  id: 'overview',
  title: 'Genel Bakış',
  whatItDoes:
      'Yerel motorun çalışma durumunu, bağlı ağ özetini, cihaz/olay/kamera sayılarını ve manuel tarama başlatma kontrollerini tek yerde gösterir.',
  whyItMatters:
      'Ağa ilk bağlandığınızda hızlıca hangi ağda olduğunuzu, izinlerin durumunu ve kayıtların güncel olup olmadığını görmenizi sağlar.',
  terms: [
    GlossaryTerm(
      category: 'Genel / Ağlar',
      term: 'Alt ağ (Subnet /24, /22, /20)',
      definition:
          'Aynı yerel ağdaki IP adres bloğunun büyüklüğüdür. /24 yaklaşık 254, /22 yaklaşık 1.022, /20 yaklaşık 4.094 cihaz kapasitelidir.',
    ),
    GlossaryTerm(
      category: 'Genel / Ağlar',
      term: 'Aktif vs. Kayıtlı Ağ',
      definition:
          'Aktif ağ şu an bağlı olup daha önce taranmış profildir. Farklı bir ağa geçip henüz tarama yapmadıysanız geçmiş veriler uyarı şeridiyle gösterilir.',
    ),
    GlossaryTerm(
      category: 'Genel / Ağlar',
      term: 'Kimlik Güveni (high / medium / low)',
      definition:
          'Ağın benzersiz olarak ayırt edilme gücüdür. SSID erişilemediğinde aynı alt ağdaki farklı modemler çakışabileceği için güven düşük işaretlenir.',
    ),
  ],
  limitations:
      'Uygulama açılışında kendiliğinden ağ taraması başlatmaz. /24 üstü ağlarda açık yetki onayı, /20+ veya hızlı tam taramalarda ek risk onayı istenir.',
);

const SectionGuideContent kGuideNetworks = SectionGuideContent(
  id: 'networks',
  title: 'Ağ Profilleri',
  whatItDoes:
      'Taranmış yerel ağları (ev, ofis, hotspot, kampüs vb.) ve her ağın ağ geçidi (gateway) temel bilgilerini listeler.',
  whyItMatters:
      'Modem veya ağ geçidi MAC adresi değiştiğinde bunun yeni bir ağ mı yoksa donanım/güvenlik değişikliği mi olduğunu takip etmenizi sağlar.',
  terms: [
    GlossaryTerm(
      category: 'Genel / Ağlar',
      term: 'Gateway (Ağ Geçidi) IPv4/IPv6',
      definition:
          'Cihazınızın internete ve diğer ağlara çıkmasını sağlayan yönlendiricinin (modem/router) yerel adresidir.',
    ),
    GlossaryTerm(
      category: 'Genel / Ağlar',
      term: 'Gateway MAC Baseline',
      definition:
          'Kullanıcının onayladığı referans modem MAC adresidir. Değişirse olay merkezinde uyarı üretilir.',
    ),
    GlossaryTerm(
      category: 'Genel / Ağlar',
      term: 'SSID & SSID HMAC',
      definition:
          'Wi-Fi ağ adı düz metin yerine tek yönlü şifreli özet (HMAC) olarak saklanır; böylece ham ağ adınız veritabanında açık tutulmaz.',
    ),
    GlossaryTerm(
      category: 'Genel / Ağlar',
      term: 'Wi-Fi SSID Erişimi (Konum İzni)',
      definition:
          'Windows 11 24H2+ işletim sistemi Wi-Fi adını okumak için konum izni ister; NetPulse konum koordinatı toplamaz veya saklamaz.',
    ),
    GlossaryTerm(
      category: 'Genel / Ağlar',
      term: 'İstemci İzolasyonu',
      definition:
          'Misafir Wi-Fi veya otel ağlarında cihazların birbirini görmesini engelleyen modem/AP ayarıdır.',
    ),
  ],
  limitations:
      'SSID/BSSID veya gateway MAC değişimi tek başına saldırı (Evil Twin) kanıtı değildir. Konum izni kapalıyken LAN keşfi sürer ancak güven düşük kalır.',
);

const SectionGuideContent kGuideDevices = SectionGuideContent(
  id: 'devices',
  title: 'Cihaz Envanteri',
  whatItDoes:
      'Yerel ağda keşfedilen cihazları arama, durum ve güven filtresiyle listeler; detay sayfasında adlandırma, güven işaretleme ve birleştirme sunar.',
  whyItMatters:
      'Ağınızdaki cihazları tanımanızı, bilinmeyenleri işaretlemenizi ve aynı cihazın farklı kayıtlarını tekilleştirmenizi sağlar.',
  terms: [
    GlossaryTerm(
      category: 'Cihazlar',
      term: 'MAC Adresi',
      definition:
          'Ağ kartının yerel ağ kimliğidir. IP adresi değişse bile çoğu cihazda MAC aynı kalabilir.',
    ),
    GlossaryTerm(
      category: 'Cihazlar',
      term: 'Rastgele / LAA MAC',
      definition:
          'Telefon ve bilgisayarların gizlilik için ürettiği yerel yönetimli geçici MAC adresidir. Gerçek üretici bilgisini (OUI) taşımaz.',
    ),
    GlossaryTerm(
      category: 'Cihazlar',
      term: 'IEEE OUI / Üretici Öneki',
      definition:
          'Global MAC adresinin ilk 24/28/36 bitinin üreticiye atanmış bölümüdür. Eşleşme kesin model bilindiği anlamına gelmez.',
    ),
    GlossaryTerm(
      category: 'Cihazlar',
      term: 'Hostname',
      definition:
          'Cihazın yerel ağda kendini tanıttığı isimdir (her cihaz paylaşmaz).',
    ),
    GlossaryTerm(
      category: 'Cihazlar',
      term: 'mDNS / SSDP / ONVIF',
      definition:
          'Cihazların yerel ağda sunduğu servisleri duyurduğu keşif protokolleridir (ör. yazıcı, medya oynatıcı, IP kamera).',
    ),
    GlossaryTerm(
      category: 'Cihazlar',
      term: 'online / stale / offline',
      definition:
          'Cihazın son gözlem tazeliğini gösterir. Hemen tek turda çevrimdışı sayılmaz; 3 ardışık doğrulamasız tur sonrası offline olur.',
    ),
    GlossaryTerm(
      category: 'Cihazlar',
      term: 'known / unknown / ignored',
      definition:
          'Kullanıcının cihaz için seçtiği güven durumudur. known cihazlarda yeni-cihaz/kamera uyarıları üretilmez.',
    ),
    GlossaryTerm(
      category: 'Cihazlar',
      term: 'Birleştirilmiş kayıt (Merge/Split)',
      definition:
          'Aynı fiziksel cihaza ait iki kaydı tek kök kimlik altında birleştirme (tombstone) işlemidir. Şu an Merge geri alınamaz.',
    ),
  ],
  limitations:
      '0 cihaz bulundu ≠ ağ boş. Rastgele MAC kullanan telefonlar zamanla yeni kayıt açabilir; üretici adı yalnızca global unicast MAC adreslerinde aranır.',
);

const SectionGuideContent kGuideEvents = SectionGuideContent(
  id: 'events',
  title: 'Olay Merkezi',
  whatItDoes:
      'Ağdaki önemli değişimleri (yeni cihaz, IP değişimi, gateway MAC değişimi, kamera bulgusu) geçmişten ve canlı akıştan kronolojik gösterir.',
  whyItMatters:
      'Ağınızda ne zaman hangi değişikliğin yaşandığını kaçırmadan takip etmenize yardımcı olur.',
  terms: [
    GlossaryTerm(
      category: 'Olaylar',
      term: 'Canlı Akış (SSE)',
      definition:
          'Sunucudan arayüze yeni olayların anlık olarak iletilmesini sağlayan yerel bağlantı kanalıdır.',
    ),
    GlossaryTerm(
      category: 'Olaylar',
      term: 'Sıra Numarası (seq)',
      definition:
          'Her olaya verilen artan tekil numaradır; yeniden bağlanmada eksik veya çift olay olmamasını sağlar.',
    ),
    GlossaryTerm(
      category: 'Olaylar',
      term: 'Yeni cihaz / Gateway MAC / Kamera olayları',
      definition:
          'Sırasıyla bilinmeyen cihaz görünümünü, modem MAC değişimini ve Katman 1 kamera risk bulgusunu bildirir.',
    ),
    GlossaryTerm(
      category: 'Olaylar',
      term: 'Yerel saat damgası',
      definition:
          'Veritabanında UTC saklanan zaman bilgisinin bilgisayarınızın yerel saat dilimine çevrilmiş gösterimidir.',
    ),
  ],
  limitations:
      'Düşük kimlik güvenli ağlarda gateway MAC değişimi tek başına kritik saldırı kanıtı değildir. Süresi dolan eski olaylar temizlenirse akış otomatik yeniden eşitlenir.',
);

const SectionGuideContent kGuideCamera = SectionGuideContent(
  id: 'camera',
  title: 'Kamera & Ortam Güvenliği',
  whatItDoes:
      'İzinli yerel ağdaki (ev, ofis, otel odası) açık kamera/NVR protokol ipuçlarını (RTSP, ONVIF, mDNS/SSDP, başlıklar) tarayıp risk sınıflandırır.',
  whyItMatters:
      'Aynı yerel ağa bağlı olabilecek ağ kameralarını veya kayıt cihazlarını parola denemeden fark etmenizi sağlar.',
  terms: [
    GlossaryTerm(
      category: 'Kamera',
      term: 'Katman 1 (LAN) taraması',
      definition:
          'Yalnızca bulunduğunuz yerel ağdaki cihazların yanıtlarını ve protokol duyurularını kontrol eder.',
    ),
    GlossaryTerm(
      category: 'Kamera',
      term: 'RTSP',
      definition:
          'Video akışı için kullanılan standart ağ protokolüdür (genelde 554/8554 portları). Medya sunucuları ve TV kutuları da RTSP kullanabilir.',
    ),
    GlossaryTerm(
      category: 'Kamera',
      term: 'ONVIF',
      definition:
          'IP kamera ve NVR cihazlarının yerel ağda keşfedilmesini sağlayan standart protokoldür.',
    ),
    GlossaryTerm(
      category: 'Kamera',
      term: 'Varsayılan kimlik doğrulama uyarısı',
      definition:
          'NetPulse parola veya giriş denemesi (brute-force) kesinlikle yapmaz; yalnızca cihazın herkese açık yanıt başlıklarına bakar.',
    ),
    GlossaryTerm(
      category: 'Kamera',
      term: 'Neden % kesinlik verilmez?',
      definition:
          'Gerçek etiketli kamera ve negatif cihaz veri setiyle kalibrasyon tamamlanana kadar güven yüzdesi uydurulmaz; yalnızca sezgisel puan gösterilir.',
    ),
  ],
  limitations:
      'Çevrimdışı SD kartlı, SIM/4G bağlantılı, ayrı VLAN/alt ağdaki veya istemci izolasyonu arkasındaki kameralar bu taramayla görülemez. RTSP yanıtı ≠ kamera doğrulandı.',
);

/// Glossary entry for the diagnostics hub. Tabbed DiagnosticsScreen omits the
/// duplicate top-level SectionGuide button because each tab renders its own.
const SectionGuideContent kGuideDiagnostics = SectionGuideContent(
  id: 'diagnostics',
  title: 'Teşhis Merkezi',
  whatItDoes:
      'Bağlantı, yönlendirme, DNS, TCP port ve Wake-on-LAN kontrollerini tek yerde çalıştırmanızı sağlar.',
  whyItMatters:
      'İnternet yavaşlığı, isim çözümleme sorunu, erişilemeyen servis veya uyandırılamayan cihaz gibi problemleri adım adım ayırmaya yarar.',
  terms: [
    GlossaryTerm(
      category: 'Teşhis',
      term: 'Hız profili (gentle / balanced / fast_lan)',
      definition:
          'İstek eşzamanlılığını ve paketler arası bekleme süresini belirler; hassas veya kurumsal ağlarda gentle önerilir.',
    ),
  ],
  limitations:
      'Her alt sekmenin kendi rehberi ve güvenlik sınırı vardır. Tüm araçlar iptal edilebilir ve oran-limitlidir.',
);

const SectionGuideContent kGuidePing = SectionGuideContent(
  id: 'ping',
  title: 'Ping',
  whatItDoes:
      'Seçili hedefe sınırlı sayıda ICMP yankı paketi gönderip gecikme, kayıp ve dalgalanma (jitter) istatistiklerini ölçer.',
  whyItMatters:
      'Ağ geçidine veya yerel cihaza bağlantının stabil olup olmadığını ve gecikme sıçramalarını görmek için yapılır.',
  terms: [
    GlossaryTerm(
      category: 'Ping',
      term: 'ICMP Echo',
      definition:
          'Hedefe kısa bir kontrol paketi gönderip yanıt bekleyen standart erişilebilirlik yoklamasıdır.',
    ),
    GlossaryTerm(
      category: 'Ping',
      term: 'Paket kaybı',
      definition: 'Gönderilen paketlerin yüzde kaçına yanıt alınamadığıdır.',
    ),
    GlossaryTerm(
      category: 'Ping',
      term: 'RTT (min / avg / max)',
      definition: 'Bir paketin gidip dönmesi için geçen en düşük, ortalama ve en yüksek süredir (ms).',
    ),
    GlossaryTerm(
      category: 'Ping',
      term: 'p50 / p95',
      definition: 'Yanıt sürelerinin yarısının (p50) ve %95’inin (p95) altında kaldığı gecikme eşikleridir.',
    ),
    GlossaryTerm(
      category: 'Ping',
      term: 'Jitter (jitter_formula)',
      definition: 'Ardışık başarılı yanıtlar arasındaki ortalama süre farkıdır; sesli/görüntülü aramalardaki dalgalanmayı gösterir.',
    ),
  ],
  limitations:
      'Ping yanıtı yok ≠ cihaz kapalı. Güvenlik duvarı veya işletim sistemi ICMP yanıtlarını kapatmış olabilir.',
);

const SectionGuideContent kGuideTraceroute = SectionGuideContent(
  id: 'traceroute',
  title: 'Traceroute',
  whatItDoes:
      'Hedefe giden yoldaki yönlendirici (hop) noktalarını artan TTL değerleriyle sıralar.',
  whyItMatters:
      'Gecikmenin veya erişim kesintisinin yerel modemde mi yoksa dış ağdaki bir ara noktada mı başladığını görmenizi sağlar.',
  terms: [
    GlossaryTerm(
      category: 'Traceroute',
      term: 'Hop',
      definition: 'Paketin hedefe giderken geçtiği her bir yönlendirici adımıdır.',
    ),
    GlossaryTerm(
      category: 'Traceroute',
      term: 'TTL (icmp_ttl)',
      definition: 'Paketin ağda kaç adım ilerleyebileceğini sınırlayan sayaçtır; her adımda yanıt alınır.',
    ),
    GlossaryTerm(
      category: 'Traceroute',
      term: 'Kontrol düzlemi ICMP hız sınırlaması',
      definition:
          'Yönlendiriciler kendi işlemcilerini korumak için ICMP yanıtlarını kısıtlayabilir; bu yüzden ara satırlarda * (zaman aşımı) görmek normal olabilir.',
    ),
  ],
  limitations:
      'Ara bir hopta * görünmesi bağlantı kopuk olduğu anlamına gelmez; sonraki adımlar yanıt veriyorsa trafik geçiyor demektir.',
);

const SectionGuideContent kGuideDns = SectionGuideContent(
  id: 'dns',
  title: 'DNS & DNSSEC',
  whatItDoes:
      'Bir alan adını birden fazla DNS sunucusuna sorarak hız, yanıt tutarlılığı ve ayrı DNSSEC doğrulama testini çalıştırır.',
  whyItMatters:
      'Site açılmama sorunlarını, farklı çözücülerin farklı IP döndürmesini veya şeffaf DNS yönlendirmesini tespit etmek için kullanılır.',
  terms: [
    GlossaryTerm(
      category: 'DNS & DNSSEC',
      term: 'Resolver (1.1.1.1, 8.8.8.8)',
      definition: 'Alan adlarını IP adresine veya diğer kayıtlara çeviren DNS sunucusudur.',
    ),
    GlossaryTerm(
      category: 'DNS & DNSSEC',
      term: 'Kayıt tipleri (A, AAAA, CNAME, MX, TXT, NS)',
      definition: 'A: IPv4, AAAA: IPv6, CNAME: takma ad, MX: e-posta sunucusu, TXT: doğrulama metni, NS: yetkili ad sunucusu.',
    ),
    GlossaryTerm(
      category: 'DNS & DNSSEC',
      term: 'Tutarlılık',
      definition: 'Sorgulanan tüm DNS sunucularının aynı yanıt kümesini döndürüp döndürmediğidir.',
    ),
    GlossaryTerm(
      category: 'DNS & DNSSEC',
      term: 'DNSSEC',
      definition: 'DNS yanıtlarının sahte olmadığını kriptografik imzayla doğrulayan güvenlik uzantısıdır.',
    ),
    GlossaryTerm(
      category: 'DNS & DNSSEC',
      term: 'DO ve AD bitleri',
      definition: 'DO sorguda DNSSEC verisi istendiğini, AD yanıtta imzanın çözücü tarafından doğrulandığını belirtir.',
    ),
    GlossaryTerm(
      category: 'DNS & DNSSEC',
      term: 'NOERROR / SERVFAIL',
      definition:
          'Bilerek bozuk imzalı test alanında (dnssec-failed.org) doğrulayan sunucu SERVFAIL döner. NOERROR dönerse şeffaf UDP/53 yönlendirmesi veya doğrulamayan ara çözücü olasıdır.',
    ),
  ],
  limitations:
      'AD=true tek başına yeterli değildir; negatif testte NOERROR geldiğinde sonuç dürüstçe non_validating olarak raporlanır.',
);

const SectionGuideContent kGuidePortScan = SectionGuideContent(
  id: 'portscan',
  title: 'TCP Port Tarama',
  whatItDoes:
      'Seçili hedefte belirttiğiniz TCP portlarının açık, kapalı veya filtrelenmiş olup olmadığını oran-limitli kontrol eder.',
  whyItMatters:
      'Bir cihazın hangi ağ servislerini (web, SSH, RTSP vb.) dinlediğini doğrulamak için kullanılır.',
  terms: [
    GlossaryTerm(
      category: 'TCP Port Tarama',
      term: 'Port nedir?',
      definition: 'Aynı IP üzerindeki farklı servisleri ayıran numaradır (ör. 80/443 web, 22 SSH, 554 RTSP).',
    ),
    GlossaryTerm(
      category: 'TCP Port Tarama',
      term: 'open / closed / closed_or_filtered',
      definition:
          'open: bağlantı kabul edildi; closed: cihaz reddetti; closed_or_filtered: zaman aşımı/güvenlik duvarı nedeniyle yanıt alınamadı.',
    ),
  ],
  limitations:
      'Açık port ≠ güvenlik açığı. Dış hedefler için explicit_external_target, 64 port üstünde ek risk onayı gerekir. Geniş taramalar IDS/güvenlik duvarı uyarısı tetikleyebilir.',
);

const SectionGuideContent kGuideWol = SectionGuideContent(
  id: 'wol',
  title: 'Wake-on-LAN',
  whatItDoes:
      'Uyku/kapalı durumdaki uyumlu bir cihaza alt ağ yönlendirilmiş yayın adresi üzerinden 102 baytlık uyandırma paketi gönderir.',
  whyItMatters:
      'Fiziksel olarak yanına gitmeden aynı yerel ağdaki masaüstü bilgisayarınızı veya NAS cihazınızı açmanızı sağlar.',
  terms: [
    GlossaryTerm(
      category: 'Wake-on-LAN',
      term: 'Magic Packet',
      definition: '6 bayt 0xFF ve ardından 16 kez tekrarlanan hedef MAC adresinden oluşan 102 baytlık uyandırma paketidir.',
    ),
    GlossaryTerm(
      category: 'Wake-on-LAN',
      term: 'Unicast MAC',
      definition: 'Tek bir cihaza ait geçerli donanım adresidir; broadcast/multicast MAC kabul edilmez.',
    ),
    GlossaryTerm(
      category: 'Wake-on-LAN',
      term: 'Subnet Directed Broadcast',
      definition:
          'Sadece seçili yerel alt ağın yayın adresidir (ör. 192.168.1.255). Tüm ağları etkileyen 255.255.255.255 kesinlikle kullanılmaz.',
    ),
    GlossaryTerm(
      category: 'Wake-on-LAN',
      term: 'UDP Port 7 / 9',
      definition: 'Wake-on-LAN için yaygın kullanılan standart hedef portlardır (varsayılan 9).',
    ),
  ],
  limitations:
      'Hedef cihazın BIOS/UEFI ve ağ kartı ayarlarında Wake-on-LAN açık olmalıdır; çoğu kablosuz bağlantıda veya derin kapanmada çalışmaz.',
);

const SectionGuideContent kGuideCapabilities = SectionGuideContent(
  id: 'capabilities',
  title: 'Kabiliyetler & Ayarlar',
  whatItDoes:
      'Yerel motorun platform yeteneklerini, zorunlu güvenlik dili kurallarını, Ağ Terimleri Sözlüğünü ve KVKK veri dışa aktarma/temizleme işlemlerini sunar.',
  whyItMatters:
      'Programın hangi bilgilere erişebildiğini ve bilgisayarınızda tutulan kayıtları şeffaf biçimde yönetmenizi sağlar.',
  terms: [
    GlossaryTerm(
      category: 'Ayarlar & Gizlilik',
      term: 'Sidecar motoru',
      definition: 'Arayüzün arkasında yalnızca 127.0.0.1 üzerinden oturumluk token ile çalışan yerel Go keşif motorudur.',
    ),
    GlossaryTerm(
      category: 'Ayarlar & Gizlilik',
      term: 'raw_arp / passive_arp_monitor / neighbor_table_monitor',
      definition:
          'İşletim sisteminin ARP/komşu tablosunu veya ham paket izleme yeteneklerini gösterir; Windows v1.0’da sürücüsüz neighbor_table_monitor kullanılır.',
    ),
    GlossaryTerm(
      category: 'Ayarlar & Gizlilik',
      term: 'local_network_access',
      definition: 'Platformun yerel ağa erişim izni durumudur (Windows/Linux’ta not_required).',
    ),
    GlossaryTerm(
      category: 'Ayarlar & Gizlilik',
      term: 'KVKK saklama süresi & Purge',
      definition:
          'Varsayılan olarak 30 günden eski olay/gözlem/tarama/kamera kayıtları ve 7 günden eski bilinmeyen rastgele MAC cihazları temizlenir; bilinen cihazlar ve ağ profilleri korunur.',
    ),
    GlossaryTerm(
      category: 'Ayarlar & Gizlilik',
      term: 'Yedekleme & Dışa Aktarma',
      definition:
          'Dışa aktarma tüm veritabanını JSON olarak verir; şema güncellemelerinden önce otomatik güvenli yedek alınır.',
    ),
  ],
  limitations:
      'Dışa aktarılan JSON dosyaları hassas ağ bilgisi içerir. Süresi dolanları temizleme işlemi geri alınamaz; silmeden önce önizleme sayılarını kontrol edin.',
);

const List<SectionGuideContent> kAllSectionGuides = <SectionGuideContent>[
  kGuideOverview,
  kGuideNetworks,
  kGuideDevices,
  kGuideEvents,
  kGuideCamera,
  kGuideDiagnostics,
  kGuidePing,
  kGuideTraceroute,
  kGuideDns,
  kGuidePortScan,
  kGuideWol,
  kGuideCapabilities,
];

/// Flat deduplicated list of all glossary terms for search & category filtering.
List<GlossaryTerm> get kAllGlossaryTerms {
  final seen = <String>{};
  final out = <GlossaryTerm>[];
  for (final g in kAllSectionGuides) {
    for (final t in g.terms) {
      if (seen.add(t.term)) {
        out.add(t);
      }
    }
  }
  return out;
}
