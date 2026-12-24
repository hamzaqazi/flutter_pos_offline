import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

/// A license signed by the Codynest admin panel.
///
/// The admin panel signs each license's terms (key, shop, plan, expiry, device
/// limit) with a private Ed25519 key that only the seller has. The app carries
/// the matching public key, so it can check a license offline, and nobody can
/// make or change one: editing the phone's storage or the database breaks the
/// signature.
///
/// Format: `<payload>.<signature>`, both base64url without padding. The
/// payload is UTF-8 JSON: `{"v":1,"key","shop","plan","exp","max","iat"}`,
/// with `exp` and `iat` in milliseconds since the epoch (`exp` null for a
/// lifetime license). The signature covers the payload's raw bytes.
class LicenseCertificate {
  const LicenseCertificate({
    required this.raw,
    required this.key,
    required this.shopName,
    required this.plan,
    required this.expiresAt,
    required this.maxDevices,
    required this.issuedAt,
  });

  /// Public half of the signing key (raw 32 bytes, base64). The private half
  /// is kept off this repo, on the seller's computer.
  static const _publicKeyBase64 =
      '6cO82K6GxilVUJjBKaXxBYYUHk87bf9ry4C2b0lF+Tk=';

  /// Lets tests sign with their own key.
  @visibleForTesting
  static List<int>? publicKeyOverride;

  final String raw;
  final String key;
  final String shopName;
  final String plan;
  final DateTime? expiresAt;
  final int maxDevices;
  final DateTime issuedAt;

  static const _plans = {'monthly', '6month', 'yearly', 'lifetime'};

  /// Returns the certificate if [raw] is well formed and signed by the
  /// seller's key, otherwise null.
  static Future<LicenseCertificate?> verify(Object? raw) async {
    if (raw is! String) return null;
    final parts = raw.trim().split('.');
    if (parts.length != 2) return null;
    try {
      final payload = _decode(parts[0]);
      final signature = _decode(parts[1]);
      final ok = await Ed25519().verify(
        payload,
        signature: Signature(
          signature,
          publicKey: SimplePublicKey(
            publicKeyOverride ?? base64.decode(_publicKeyBase64),
            type: KeyPairType.ed25519,
          ),
        ),
      );
      if (!ok) return null;

      final json = jsonDecode(utf8.decode(payload));
      if (json is! Map || json['v'] != 1) return null;
      final key = json['key'];
      final plan = json['plan'];
      final max = json['max'];
      final iat = json['iat'];
      final exp = json['exp'];
      if (key is! String || key.isEmpty) return null;
      if (plan is! String || !_plans.contains(plan)) return null;
      if (max is! int || max < 1) return null;
      if (iat is! int) return null;
      if (exp != null && exp is! int) return null;
      if (plan != 'lifetime' && exp == null) return null;

      return LicenseCertificate(
        raw: raw.trim(),
        key: key.toUpperCase(),
        shopName: (json['shop'] as String?)?.trim() ?? '',
        plan: plan,
        expiresAt: exp == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(exp as int),
        maxDevices: max,
        issuedAt: DateTime.fromMillisecondsSinceEpoch(iat),
      );
    } catch (e) {
      debugPrint('License certificate unreadable: $e');
      return null;
    }
  }

  static List<int> _decode(String part) =>
      base64Url.decode(base64Url.normalize(part));
}
