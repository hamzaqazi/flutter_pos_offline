import 'dart:convert';

import 'package:ad_shop_pos/data/services/license_certificate.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

String _b64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

Future<String> _sign(SimpleKeyPair pair, Map<String, Object?> payload) async {
  final bytes = utf8.encode(jsonEncode(payload));
  final sig = await Ed25519().sign(bytes, keyPair: pair);
  return '${_b64(bytes)}.${_b64(sig.bytes)}';
}

Map<String, Object?> _terms({
  String plan = 'yearly',
  Object? exp = 1798761600000,
  Object? max = 3,
}) => {
  'v': 1,
  'key': 'CNPO-AAAA-BBBB-CCCC',
  'shop': 'Ahmed Store',
  'plan': plan,
  'exp': exp,
  'max': max,
  'iat': 1766620800000,
};

void main() {
  late SimpleKeyPair seller;

  setUpAll(() async {
    seller = await Ed25519().newKeyPair();
    LicenseCertificate.publicKeyOverride =
        (await seller.extractPublicKey()).bytes;
  });

  tearDownAll(() => LicenseCertificate.publicKeyOverride = null);

  test('reads a certificate signed by the seller', () async {
    final cert = await LicenseCertificate.verify(await _sign(seller, _terms()));
    expect(cert, isNotNull);
    expect(cert!.key, 'CNPO-AAAA-BBBB-CCCC');
    expect(cert.shopName, 'Ahmed Store');
    expect(cert.plan, 'yearly');
    expect(cert.maxDevices, 3);
    expect(cert.expiresAt, DateTime.fromMillisecondsSinceEpoch(1798761600000));
  });

  test('lifetime licenses have no expiry', () async {
    final cert = await LicenseCertificate.verify(
      await _sign(seller, _terms(plan: 'lifetime', exp: null)),
    );
    expect(cert, isNotNull);
    expect(cert!.expiresAt, isNull);
  });

  test('rejects edited terms', () async {
    final raw = await _sign(seller, _terms());
    final parts = raw.split('.');
    final edited = Map<String, Object?>.from(_terms(plan: 'lifetime', exp: null));
    final forged = '${_b64(utf8.encode(jsonEncode(edited)))}.${parts[1]}';
    expect(await LicenseCertificate.verify(forged), isNull);
  });

  test('rejects a certificate signed with another key', () async {
    final other = await Ed25519().newKeyPair();
    expect(await LicenseCertificate.verify(await _sign(other, _terms())), isNull);
  });

  test('rejects malformed input', () async {
    expect(await LicenseCertificate.verify(null), isNull);
    expect(await LicenseCertificate.verify(''), isNull);
    expect(await LicenseCertificate.verify('abc'), isNull);
    expect(await LicenseCertificate.verify('a.b.c'), isNull);
    expect(await LicenseCertificate.verify(42), isNull);
  });

  test('rejects bad terms even when signed', () async {
    for (final bad in [
      _terms(plan: 'free'),
      _terms(max: 0),
      _terms(exp: null), // a paid plan must expire
      {..._terms(), 'v': 2},
    ]) {
      expect(await LicenseCertificate.verify(await _sign(seller, bad)), isNull);
    }
  });
}
