# Protocol Simulators (Loopback / Offline CI)

Deterministic protocol fixtures used by `engine-go/internal/discovery/simulators_test.go` on both Linux CI and Windows without requiring multicast or Defender Firewall rules:

- `ssdp_device_valid.xml` — benign UPnP root device description
- `ssdp_device_xxe.xml` — malicious DTD/ENTITY negative fixture (must be rejected)
- `onvif_probematch.xml` — WS-Discovery `ProbeMatch` camera fixture
- `mdns_entry.json` — minimal mDNS browse entry fixture (`_rtsp._tcp.local.`)
- `rtsp_options_401.txt` — minimal RTSP `OPTIONS` response (base for Faz 3)
