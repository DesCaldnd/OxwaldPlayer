import 'dart:io';

/// RFC 1918 private IPv4 (10/8, 172.16/12, 192.168/16).
bool isPrivateIPv4(String ip) {
  final p = ip.split('.');
  if (p.length != 4) return false;
  final n = p.map(int.tryParse).toList();
  if (n.any((e) => e == null || e < 0 || e > 255)) return false;
  return n[0] == 10 || (n[0] == 172 && n[1]! >= 16 && n[1]! <= 31) || (n[0] == 192 && n[1] == 168);
}

/// Loopback or private: a peer we accept on the LAN server.
bool isLanPeer(InternetAddress a) =>
    a.isLoopback || (a.type == InternetAddressType.IPv4 && isPrivateIPv4(a.address));

typedef InterfaceLister = Future<List<NetworkInterface>> Function();

/// Private IPv4 addresses of this device (Wi-Fi / hotspot), first of each interface.
Future<List<String>> privateIPv4Addresses({InterfaceLister? lister}) async {
  final ifaces = await (lister ?? () => NetworkInterface.list(type: InternetAddressType.IPv4))();
  final out = <String>[];
  for (final i in ifaces) {
    for (final a in i.addresses) {
      if (a.type == InternetAddressType.IPv4 && !a.isLoopback && isPrivateIPv4(a.address) && !out.contains(a.address)) {
        out.add(a.address);
      }
    }
  }
  return out;
}
