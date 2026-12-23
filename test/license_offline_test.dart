import 'dart:io';

import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

/// An activated license must be confirmed online every few days, and moving
/// the phone's clock back must not stretch a trial or a license.
void main() {
  late Directory dir;
  late Box box;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('license_offline_test');
    Hive.init(dir.path);
    box = await Hive.openBox('settings');
  });

  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  setUp(() async => box.clear());

  Future<void> activate({
    required DateTime verified,
    String plan = 'yearly',
  }) async {
    await box.put('license_activated', true);
    await box.put('license_key', 'CNPO-TEST-TEST-TEST');
    await box.put('license_plan', plan);
    await box.put('license_lastVerified', verified.toIso8601String());
  }

  group('offline limit', () {
    test('sales stay open right after an online check', () async {
      await activate(verified: DateTime.now());

      expect(LicenseService.salesBlocked, isFalse);
      expect(
        LicenseService.onlineCheckDaysLeft,
        LicenseService.offlineGraceDays,
      );
    });

    test('sales pause after the offline limit', () async {
      await activate(
        verified: DateTime.now().subtract(
          const Duration(days: LicenseService.offlineGraceDays, hours: 1),
        ),
      );

      expect(LicenseService.needsOnlineCheck, isTrue);
      expect(LicenseService.salesBlocked, isTrue);
      expect(LicenseService.onlineCheckDaysLeft, 0);
    });

    test('lifetime licenses need the check too', () async {
      await activate(
        plan: 'lifetime',
        verified: DateTime.now().subtract(const Duration(days: 30)),
      );

      expect(LicenseService.isPremium, isTrue);
      expect(LicenseService.salesBlocked, isTrue);
    });

    test('going past the limit keeps premium features', () async {
      await activate(
        verified: DateTime.now().subtract(const Duration(days: 30)),
      );

      expect(LicenseService.isPremium, isTrue);
    });

    test('a check stamped in the future does not count', () async {
      await activate(verified: DateTime.now().add(const Duration(days: 3)));

      expect(LicenseService.needsOnlineCheck, isTrue);
    });

    test(
      'free and trial users are never paused by the offline limit',
      () async {
        expect(LicenseService.salesBlocked, isFalse);

        await box.put('trial_startDate', DateTime.now().toIso8601String());
        expect(LicenseService.isTrialActive, isTrue);
        expect(LicenseService.salesBlocked, isFalse);
      },
    );
  });

  group('clock set back', () {
    test('a clock behind the remembered time pauses sales', () async {
      await box.put(
        'license_clockHigh',
        DateTime.now().add(const Duration(days: 2)).millisecondsSinceEpoch,
      );

      expect(LicenseService.clockLooksWrong, isTrue);
      expect(LicenseService.salesBlocked, isTrue);
    });

    test('small drift is fine', () async {
      await box.put(
        'license_clockHigh',
        DateTime.now().add(const Duration(minutes: 20)).millisecondsSinceEpoch,
      );

      expect(LicenseService.clockLooksWrong, isFalse);
    });

    test('the trial keeps counting from the remembered time', () async {
      final start = DateTime.now().subtract(const Duration(days: 10));
      await box.put('trial_startDate', start.toIso8601String());
      // The app has already seen day 20 of the trial; the clock now says 10.
      await box.put(
        'license_clockHigh',
        start.add(const Duration(days: 20)).millisecondsSinceEpoch,
      );

      expect(LicenseService.isTrialActive, isFalse);
      expect(LicenseService.trialDaysRemaining, 0);
    });

    test('a license expiry is judged against the remembered time', () async {
      await activate(verified: DateTime.now());
      await box.put(
        'license_expiresAt',
        DateTime.now().add(const Duration(days: 5)).toIso8601String(),
      );
      await box.put(
        'license_clockHigh',
        DateTime.now().add(const Duration(days: 10)).millisecondsSinceEpoch,
      );

      expect(LicenseService.isExpired, isTrue);
      expect(LicenseService.isPremium, isFalse);
    });

    test('noteClock only moves forward', () async {
      final later = DateTime.now().add(const Duration(days: 1));
      await box.put('license_clockHigh', later.millisecondsSinceEpoch);

      await LicenseService.noteClock();

      expect(box.get('license_clockHigh'), later.millisecondsSinceEpoch);
    });
  });
}
