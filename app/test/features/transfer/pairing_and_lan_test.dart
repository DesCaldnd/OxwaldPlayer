import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/features/transfer/logic/lan_addresses.dart';
import 'package:oxwald_app/features/transfer/logic/pairing_payload.dart';
import 'package:oxwald_app/features/transfer/transfer_strings.dart';

class _Addr implements InterfaceAddress {
  _Addr(String ip) : _a = InternetAddress(ip);

  final InternetAddress _a;
  @override
  String get address => _a.address;
  @override
  String get host => _a.host;
  @override
  bool get isLinkLocal => _a.isLinkLocal;
  @override
  bool get isLoopback => _a.isLoopback;
  @override
  bool get isMulticast => _a.isMulticast;
  @override
  Uint8List get rawAddress => _a.rawAddress;
  @override
  InternetAddressType get type => _a.type;
  @override
  Future<InternetAddress> reverse() => _a.reverse();
  @override
  int get prefixLength => 24;
  @override
  InternetAddress? get broadcast => null;
}

class _Iface implements NetworkInterface {
  _Iface(List<String> ips) : addresses = [for (final i in ips) _Addr(i)];

  @override
  final List<InterfaceAddress> addresses;
  @override
  int get index => 0;
  @override
  String get name => 'wlan0';
}

void main() {
  final good = PairingPayload(
    ips: const ['192.168.1.20', '10.0.0.5'],
    port: 43210,
    token: newToken(),
    certSha256: 'ab' * 32,
  );

  group('PairingPayload', () {
    test('encode → decode round trip', () {
      final back = PairingPayload.decode(good.encode());
      expect(back.ips, good.ips);
      expect(back.port, 43210);
      expect(back.token, good.token);
      expect(back.certSha256, good.certSha256);
      expect((jsonDecode(good.encode()) as Map)['v'], 1);
    });

    test('token is 128 random bits as hex', () {
      final a = newToken(), b = newToken();
      expect(a, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(a, isNot(b));
    });

    test('uppercase hex is normalised', () {
      final p = PairingPayload.decode(
        jsonEncode({
          'v': 1,
          'ip': ['10.0.0.1'],
          'port': 1,
          'token': 'A' * 32,
          'certSha256': 'B' * 64,
        }),
      );
      expect(p.token, 'a' * 32);
      expect(p.certSha256, 'b' * 64);
    });

    test('rejects everything that is not a valid payload', () {
      Map<String, Object?> base() => {
        'v': 1,
        'ip': ['10.0.0.1'],
        'port': 80,
        'token': 'a' * 32,
        'certSha256': 'b' * 64,
      };
      final bad = <Object?>[
        'not json',
        '[1,2]',
        jsonEncode({...base(), 'v': 2}),
        jsonEncode({...base(), 'ip': []}),
        jsonEncode({
          ...base(),
          'ip': ['999.1.1.1'],
        }),
        jsonEncode({
          ...base(),
          'ip': ['evil.example.com'],
        }),
        jsonEncode({
          ...base(),
          'ip': [5],
        }),
        jsonEncode({...base(), 'port': 0}),
        jsonEncode({...base(), 'port': 70000}),
        jsonEncode({...base(), 'port': '80'}),
        jsonEncode({...base(), 'token': 'abc'}),
        jsonEncode({...base(), 'token': 'z' * 32}),
        jsonEncode({...base(), 'certSha256': 'b' * 63}),
      ];
      for (final b in bad) {
        expect(() => PairingPayload.decode(b! as String), throwsFormatException, reason: '$b');
      }
    });
  });

  group('LAN addresses', () {
    test('private ranges', () {
      for (final ip in ['10.1.2.3', '172.16.0.1', '172.31.255.255', '192.168.0.9']) {
        expect(isPrivateIPv4(ip), isTrue, reason: ip);
      }
      for (final ip in [
        '8.8.8.8',
        '172.32.0.1',
        '172.15.0.1',
        '192.169.0.1',
        '169.254.1.1',
        '1.2.3',
        'a.b.c.d',
        '300.1.1.1',
      ]) {
        expect(isPrivateIPv4(ip), isFalse, reason: ip);
      }
    });

    test('isLanPeer: loopback and private only', () {
      expect(isLanPeer(InternetAddress('127.0.0.1')), isTrue);
      expect(isLanPeer(InternetAddress('192.168.1.5')), isTrue);
      expect(isLanPeer(InternetAddress('8.8.8.8')), isFalse);
      expect(isLanPeer(InternetAddress('2001:db8::1')), isFalse);
      expect(isLanPeer(InternetAddress('::1')), isTrue);
    });

    test('picks private IPv4 addresses, drops loopback / public / duplicates', () async {
      final ips = await privateIPv4Addresses(
        lister: () async => [
          _Iface(['127.0.0.1', '192.168.1.20']),
          _Iface(['100.64.0.1', '8.8.4.4']),
          _Iface(['10.0.0.7', '192.168.1.20']),
        ],
      );
      expect(ips, ['192.168.1.20', '10.0.0.7']);
    });

    test('the real interface list yields only private addresses', () async {
      final ips = await privateIPv4Addresses();
      expect(ips.every(isPrivateIPv4), isTrue);
    });
  });

  group('strings', () {
    test('Russian plurals', () {
      expect(countEvents(1), '1 событие');
      expect(countEvents(3), '3 события');
      expect(countEvents(11), '11 событий');
      expect(countEvents(21), '21 событие');
      expect(countEvents(18420), '18\u00a0420 событий');
      expect(countBooks(7), '7 книг');
      expect(countBooks(2), '2 книги');
      expect(countTracks(4830), '4\u00a0830 треков');
      expect(countTracks(22), '22 трека');
    });

    test('formatting helpers', () {
      expect(percent(0.456), '46%');
      expect(bytesOf(1500, 3000), '1,5 КБ из 3 КБ');
      expect(folderName('/storage/emulated/0/Music/'), 'Music');
      expect(folderName('/'), '/');
      expect(countNumber(1234), '1\u00a0234');
    });
  });
}
