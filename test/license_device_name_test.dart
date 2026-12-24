import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LicenseDevice.nameFromId', () {
    test('old Android ids keep brand and model', () {
      expect(
        LicenseDevice.nameFromId('android_TP1A.220624.014_samsung_SM-A515F'),
        'samsung SM-A515F',
      );
    });
    test('new Android ids', () {
      expect(LicenseDevice.nameFromId('android_3f2a9c1d0b7e4a55'),
          'Android phone');
    });
    test('other platforms', () {
      expect(LicenseDevice.nameFromId('ios_ABC'), 'iPhone or iPad');
      expect(LicenseDevice.nameFromId('web_123'), 'Web browser');
      expect(LicenseDevice.nameFromId('windows_SHOP-PC'), 'SHOP-PC');
      expect(LicenseDevice.nameFromId('local_1'), 'Device');
    });
  });
}
