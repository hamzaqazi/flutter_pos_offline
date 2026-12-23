import 'dart:io';

import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

/// The PIN must never sit in storage as typed: it is kept as a salted hash,
/// and a plain-text PIN left by an older version is converted on start-up.
void main() {
  late Directory dir;
  late Box box;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('pin_storage_test');
    Hive.init(dir.path);
    box = await Hive.openBox('settings');
  });

  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  setUp(() async => box.clear());

  test('stores a hash, not the PIN', () async {
    await LicenseService.setPin('4821');

    expect(box.get('license_pin'), isNull);
    final stored = box.get('license_pinHash') as String;
    expect(stored, startsWith(r'v1$'));
    expect(stored.contains('4821'), isFalse);
    expect(LicenseService.isPinEnabled, isTrue);
  });

  test('accepts the right PIN and rejects others', () async {
    await LicenseService.setPin('4821');

    expect(LicenseService.verifyPin('4821'), isTrue);
    expect(LicenseService.verifyPin('4822'), isFalse);
    expect(LicenseService.verifyPin(''), isFalse);
  });

  test('the same PIN gets a different salt each time', () async {
    await LicenseService.setPin('1111');
    final first = box.get('license_pinHash');
    await LicenseService.setPin('1111');

    expect(box.get('license_pinHash'), isNot(first));
    expect(LicenseService.verifyPin('1111'), isTrue);
  });

  test('converts a plain-text PIN from an older version', () async {
    await box.put('license_pin', '2580');
    await box.put('license_pinEnabled', true);

    // Still works before the conversion runs.
    expect(LicenseService.verifyPin('2580'), isTrue);

    await LicenseService.migratePinStorage();

    expect(box.get('license_pin'), isNull);
    expect(box.get('license_pinHash'), isNotNull);
    expect(LicenseService.verifyPin('2580'), isTrue);
    expect(LicenseService.verifyPin('0000'), isFalse);
  });

  test('removing the PIN clears it', () async {
    await LicenseService.setPin('4821');
    await LicenseService.setPin('');

    expect(box.get('license_pinHash'), isNull);
    expect(LicenseService.isPinEnabled, isFalse);
    expect(LicenseService.verifyPin('4821'), isFalse);
  });

  test('checking a PIN is quick enough for the keypad', () async {
    await LicenseService.setPin('4821');
    final watch = Stopwatch()..start();
    LicenseService.verifyPin('4821');

    expect(watch.elapsedMilliseconds, lessThan(500));
  });
}
