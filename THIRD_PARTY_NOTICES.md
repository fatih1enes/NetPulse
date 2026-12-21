# Third-Party Notices & Lisans Kayıtları

NetPulse projesi **[Apache License 2.0](LICENSE)** ile lisanslanmıştır.

Bu dosya NetPulse `v1.0.0` (Windows Sidecar) derlemelerinde kullanılan gerçek Go, Flutter/Dart, Python ve veri kaynaklarının lisans kayıtlarını içerir. Liste doğrudan `engine-go/go.mod`, `go list -m all`, `app-flutter/pubspec.lock` ve `scripts/requirements.txt` dosyalarından doğrulanmıştır.

## Yasaklı / Kapsam Dışı Bileşenler
- **NETworkManager (`GPL-3.0`)**: Kod veya mimari kopyalama yapılmaz.
- **Nmap (`NPSL`)**: Gömülmez ve çağrılmaz.
- **Npcap**: `v1.0.0` kapsamında bağımlılık değildir.

## Veri Kaynakları

### IEEE Registration Authority (OUI / MA-L, MA-M, MA-S)
- **Kaynaklar:**
  - MA-L (24-bit): `https://standards-oui.ieee.org/oui/oui.csv`
  - MA-M (28-bit): `https://standards-oui.ieee.org/oui28/mam.csv`
  - MA-S (36-bit): `https://standards-oui.ieee.org/oui36/oui36.csv`
- **Kullanım:** `scripts/build_oui_db.py --fetch-live` ile yerel salt-okunur `ieee_prefixes.db` SQLite veritabanı üretilir ve MAC üretici (OUI) eşleştirmesinde kullanılır.
- **Doğrulanan çekim tarihi:** `2026-12-20` (canlı `data/ieee_prefixes.db` git deposuna dahil edilmez; paketleme veya kullanıcı kurulumu sırasında resmi IEEE CSV dosyalarından üretilir).
- **Telif / Atıf ve Yeniden Dağıtım Notu:** OUI/MA-L/MA-M/MA-S kayıt verileri IEEE Standards Association Registration Authority tarafından kamuya açık olarak yayınlanır. Ham IEEE CSV dosyaları bu git deposunda yeniden dağıtılmaz; canlı `ieee_prefixes.db` derleme veya kullanıcı kurulumu sırasında doğrudan resmi IEEE uçlarından çekilip yerel olarak üretilir.

## Go Motoru Bağımlılıkları (`engine-go/go.mod`)

### Doğrudan Bağımlılıklar (İkiliye Derlenen)
| Modül | Sürüm | Tür | Lisans |
|---|---|---|---|
| `github.com/brutella/dnssd` | `v1.2.14` | Doğrudan | `MIT` |
| `github.com/google/uuid` | `v1.6.0` | Doğrudan | `BSD-3-Clause` |
| `github.com/miekg/dns` | `v1.1.74` | Doğrudan | `BSD-3-Clause` |
| `github.com/oapi-codegen/runtime` | `v1.10.0` | Doğrudan | `Apache-2.0` |
| `golang.org/x/net` | `v0.65.0` | Doğrudan | `BSD-3-Clause` |
| `golang.org/x/sys` | `v0.51.0` | Doğrudan | `BSD-3-Clause` |
| `modernc.org/sqlite` | `v1.64.0` | Doğrudan | `BSD-3-Clause` |

### Dolaylı (Transitive) Bağımlılıklar (`engine-go/go.mod`)
| Modül | Sürüm | Kapsam | Lisans |
|---|---|---|---|
| `github.com/apapsch/go-jsonmerge/v2` | `v2.0.0` | Çalışma zamanı | `MIT` |
| `github.com/dustin/go-humanize` | `v1.1.0` | Çalışma zamanı | `MIT` |
| `github.com/mattn/go-isatty` | `v0.0.24` | Çalışma zamanı | `MIT` |
| `github.com/ncruces/go-strftime` | `v1.1.0` | Çalışma zamanı | `MIT` |
| `github.com/remyoudompheng/bigfft` | `v0.0.0-20230129092748-24d4a6f8daec` | Çalışma zamanı | `BSD-3-Clause` |
| `github.com/vishvananda/netlink` | `v1.2.1-beta.2` | Linux derleme grafiği | `Apache-2.0` |
| `github.com/vishvananda/netns` | `v0.0.0-20200728191858-db3c7e526aae` | Linux derleme grafiği | `Apache-2.0` |
| `modernc.org/libc` | `v1.80.1` | Çalışma zamanı | `BSD-3-Clause` |
| `modernc.org/mathutil` | `v1.7.1` | Çalışma zamanı | `BSD-3-Clause` |
| `modernc.org/memory` | `v1.12.1` | Çalışma zamanı | `BSD-3-Clause` |

> **Not:** `go list -m all` modül grafiğinde yer alan ek test/araç modülleri (`modernc.org/cc/v4`, `modernc.org/ccgo/v4`, `modernc.org/fileutil`, `modernc.org/gc/v2`, `modernc.org/gc/v3`, `modernc.org/goabi0`, `modernc.org/opt`, `modernc.org/sortutil`, `modernc.org/strutil`, `modernc.org/token` — `BSD-3-Clause`; `github.com/oapi-codegen/nullable`, `go.yaml.in/yaml/v3` — `Apache-2.0`; `github.com/stretchr/testify` — `MIT`) `netpulse-engine.exe` ikilisine derlenmez (`go list -deps ./cmd/netpulse-engine` ile doğrulanmıştır).

## Flutter / Dart Bağımlılıkları (`app-flutter/pubspec.lock`)

### Doğrudan Bağımlılıklar
| Paket | Sürüm | Tür | Lisans |
|---|---|---|---|
| `flutter` | SDK (`3.50.3`) | Doğrudan (main) | `BSD-3-Clause` |
| `flutter_localizations` | SDK (`3.50.3`) | Doğrudan (main) | `BSD-3-Clause` |
| `intl` | `0.20.3` | Doğrudan (main) | `BSD-3-Clause` |
| `dio` | `5.11.1` | Doğrudan (main) | `MIT` |
| `flutter_riverpod` | `3.5.0` | Doğrudan (main) | `MIT` |
| `go_router` | `18.2.1` | Doğrudan (main) | `BSD-3-Clause` |
| `material_ui` | `1.14.0` | Doğrudan (main) | `BSD-3-Clause` |
| `flutter_lints` | `6.0.0` | Doğrudan (dev) | `BSD-3-Clause` |
| `flutter_test` | SDK (`3.50.3`) | Doğrudan (dev) | `BSD-3-Clause` |
| `swagger_parser` | `2.5.0` | Doğrudan (dev/codegen) | `MIT` |

### Dolaylı (Transitive) Paketler (`app-flutter/pubspec.lock`)
- **`BSD-3-Clause`:** `_fe_analyzer_shared` (`112.0.0`), `analyzer` (`14.8.0`), `args` (`2.7.0`), `async` (`2.13.1`), `boolean_selector` (`2.1.2`), `built_collection` (`6.0.0`), `built_value` (`8.13.1`), `characters` (`1.4.1`), `code_builder` (`4.13.0`), `collection` (`1.19.1`), `convert` (`3.1.2`), `crypto` (`3.0.8`), `cupertino_ui` (`1.1.8`), `dart_style` (`3.1.14`), `file` (`7.0.1`), `fixnum` (`1.1.1`), `flutter_web_plugins` (SDK), `glob` (`2.2.0`), `http_parser` (`4.1.3`), `leak_tracker` (`11.0.2`), `leak_tracker_flutter_testing` (`3.0.10`), `leak_tracker_testing` (`3.0.2`), `lints` (`6.1.0`), `listen` (`1.0.1`), `logging` (`1.3.0`), `matcher` (`0.12.20`), `meta` (`1.19.0`), `mime` (`2.1.0`), `package_config` (`3.0.0`), `path` (`1.9.1`), `pub_semver` (`2.2.1`), `sky_engine` (SDK), `source_span` (`1.10.2`), `stack_trace` (`1.12.2`), `stream_channel` (`2.1.4`), `string_scanner` (`1.4.1`), `term_glyph` (`1.2.2`), `test_api` (`0.7.14`), `typed_data` (`1.4.0`), `vector_math` (`2.4.3`), `vm_service` (`15.4.0`), `watcher` (`1.2.1`), `web` (`1.1.2`).
- **`MIT`:** `dio_web_adapter` (`2.2.2`), `riverpod` (`3.5.0`), `state_notifier` (`1.0.0`), `swagger_parser_core` (`1.1.0`), `uuid` (`4.7.0`), `yaml` (`3.1.4`).
- **`Apache-2.0`:** `clock` (`1.1.3`), `fake_async` (`1.3.3`), `material_color_utilities` (`0.13.0`).

## Geliştirme, Doğrulama ve CI Araçları (Ürün İkilisine Bağlanmaz)
- **Go (`1.27.5`)** — `BSD-3-Clause`
- **Flutter (`3.50.3`) / Dart (`3.14.3`)** — `BSD-3-Clause`
- **`oapi-codegen/v2` (`v2.9.0`, CLI codegen)** — `Apache-2.0`
- **`github.com/tc-hib/go-winres` (`v0.3.3`, CLI PE sürüm kaynağı üreticisi)** — `MIT` (yalnızca `rsrc_windows_amd64.syso` üretimi için derleme/geliştirme aracıdır; Go modül grafiğine eklenmez)
- **`golangci-lint/v2` (`v2.16.0`, CLI statik analiz)** — `GPL-3.0` (yalnızca CI analiz aracıdır; ürün ikililerine bağlanmaz)
- **`govulncheck` (`v1.11.0`, CLI)** — `BSD-3-Clause`
- **WinLibs MinGW-w64 x86_64** — GCC Runtime Library Exception (yalnızca `CGO_ENABLED=1 -race` testleri içindir; üretim `netpulse-engine.exe` `CGO_ENABLED=0` ile derlenir ve `debug/pe` testiyle MinGW DLL import etmediği doğrulanır)
- **Python (`3.13.x`)** — `PSF-2.0`
- **Python doğrulama bağımlılıkları (`scripts/requirements.txt`):** `PyYAML` (`6.0.5`, `MIT`), `jsonschema` (`4.26.0`, `MIT`), `openapi-spec-validator` (`0.9.0`, `Apache-2.0`)
