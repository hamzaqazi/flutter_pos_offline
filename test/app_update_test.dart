import 'package:ad_shop_pos/data/services/app_update_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PlatformRelease.levelFor', () {
    const release = PlatformRelease(latestBuild: 8, minBuild: 6);

    test('below the minimum must update', () {
      expect(release.levelFor(5), UpdateLevel.required);
    });

    test('at or above the minimum but behind the latest may update', () {
      expect(release.levelFor(6), UpdateLevel.available);
      expect(release.levelFor(7), UpdateLevel.available);
    });

    test('on the latest is up to date', () {
      expect(release.levelFor(8), UpdateLevel.none);
      expect(release.levelFor(9), UpdateLevel.none);
    });

    test('Google Play knowing of an update is enough', () {
      expect(release.levelFor(8, storeHasUpdate: true), UpdateLevel.available);
    });

    test('nothing set never asks', () {
      expect(const PlatformRelease().levelFor(6), UpdateLevel.none);
    });

    test('an unknown build never asks', () {
      expect(release.levelFor(0), UpdateLevel.none);
    });
  });

  group('PlatformRelease.fromMap', () {
    test('reads numbers stored as ints, doubles or text', () {
      final r = PlatformRelease.fromMap({
        'latestBuild': 9.0,
        'minBuild': '7',
        'version': ' 1.0.2 ',
        'storeUrl': 'https://apps.apple.com/app/id1',
      });
      expect(r.latestBuild, 9);
      expect(r.minBuild, 7);
      expect(r.version, '1.0.2');
      expect(r.storeUrl, 'https://apps.apple.com/app/id1');
    });

    test('missing or malformed means nothing set', () {
      final r = PlatformRelease.fromMap(null);
      expect(r.latestBuild, 0);
      expect(r.minBuild, 0);
      expect(PlatformRelease.fromMap({'minBuild': 'x'}).minBuild, 0);
    });

    test('round trips through toMap', () {
      const r = PlatformRelease(latestBuild: 7, minBuild: 6, version: '1.0.1');
      final back = PlatformRelease.fromMap(r.toMap());
      expect(back.latestBuild, 7);
      expect(back.minBuild, 6);
      expect(back.version, '1.0.1');
    });
  });
}
