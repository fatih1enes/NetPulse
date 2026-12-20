import 'package:netpulse_app/generated/default_client/models/device.dart';

int? _ipv4ToInt(String ip) {
  final octets = ip.trim().split('.');
  if (octets.length != 4) return null;
  var out = 0;
  for (final o in octets) {
    final n = int.tryParse(o);
    if (n == null || n < 0 || n > 255) return null;
    out = (out << 8) | n;
  }
  return out;
}

/// True when [ip] (IPv4 text) lies inside IPv4 [cidr] such as `10.20.0.0/22`.
bool ipv4InCidr(String ip, String cidr) {
  final parts = cidr.trim().split('/');
  if (parts.length != 2) return false;
  final bits = int.tryParse(parts[1]);
  final net = _ipv4ToInt(parts[0]);
  final addr = _ipv4ToInt(ip);
  if (bits == null || bits < 0 || bits > 32 || net == null || addr == null) {
    return false;
  }
  final mask = bits == 0 ? 0 : (0xFFFFFFFF << (32 - bits)) & 0xFFFFFFFF;
  return (addr & mask) == (net & mask);
}

/// A device belongs to the active network when at least one of its IPv4
/// addresses is inside the active network's subnet. Devices that only carry
/// IPv6 or foreign-subnet addresses are treated as "past network" records.
bool deviceInSubnet(Device device, String subnet) {
  for (final a in device.addresses) {
    if (ipv4InCidr(a.ip, subnet)) return true;
  }
  return false;
}
