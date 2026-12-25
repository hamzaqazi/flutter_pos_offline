import 'dart:io';

import 'package:ad_shop_pos/data/models/staff_model.dart';
import 'package:ad_shop_pos/data/services/access.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:ad_shop_pos/modules/staff/staff_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';

void main() {
  group('roles', () {
    test('owners can do everything', () {
      for (final p in Perm.values) {
        expect(Access.allows(StaffRole.owner, p), isTrue, reason: '$p');
      }
    });

    test('managers can do everything but owner settings', () {
      for (final p in Perm.values) {
        expect(
          Access.allows(StaffRole.manager, p),
          p != Perm.ownerSettings,
          reason: '$p',
        );
      }
    });

    test('cashiers need approval for every permission', () {
      for (final p in Perm.values) {
        expect(Access.allows(StaffRole.cashier, p), isFalse, reason: '$p');
      }
    });

    test('saved role names are read leniently', () {
      expect(StaffRole.of('Owner'), StaffRole.owner);
      expect(StaffRole.of(' manager '), StaffRole.manager);
      expect(StaffRole.of('Cashier'), StaffRole.cashier);
      expect(StaffRole.of(''), StaffRole.cashier);
      expect(StaffRole.of('Helper'), StaffRole.cashier);
    });
  });

  group('sign-in', () {
    late Directory dir;
    late StaffController staff;

    // HiveService keeps its boxes once opened, so open them once and
    // empty them between tests.
    setUpAll(() async {
      dir = await Directory.systemTemp.createTemp('staff_access_test');
      Hive.init(dir.path);
      await Hive.openBox('settings');
      await Hive.openBox('staff');
    });

    setUp(() async {
      await Hive.box('settings').clear();
      await Hive.box('staff').clear();
      staff = Get.put(StaffController());
    });

    tearDown(Get.reset);

    tearDownAll(() async {
      await Hive.deleteFromDisk();
      await dir.delete(recursive: true);
    });

    StaffModel member(String id, String role, String pin) => StaffModel(
      id: id,
      name: id,
      role: role,
      pinHash: LicenseService.encodePinHash(pin),
    );

    test('without staff PINs everyone is the owner', () async {
      await LicenseService.setPin('1111');
      staff.addStaff(StaffModel(id: 'c', name: 'c'));
      staff.setActiveCashier('c');
      expect(Access.staffMode, isFalse);
      expect(Access.role, StaffRole.owner);
      expect(Access.can(Perm.ownerSettings), isTrue);
    });

    test('the PIN says who is signing in', () async {
      await LicenseService.setPin('1111');
      staff.addStaff(member('cash', 'Cashier', '2222'));
      staff.addStaff(member('mgr', 'Manager', '3333'));
      expect(Access.staffMode, isTrue);

      expect(Access.identify('1111'), Access.ownerId);
      expect(Access.identify('2222'), 'cash');
      expect(Access.identify('3333'), 'mgr');
      expect(Access.identify('9999'), isNull);

      Access.signIn('cash');
      expect(Access.role, StaffRole.cashier);
      expect(Access.can(Perm.refund), isFalse);
      expect(staff.activeCashierId.value, 'cash');

      Access.signIn('mgr');
      expect(Access.role, StaffRole.manager);
      expect(Access.can(Perm.refund), isTrue);
      expect(Access.can(Perm.ownerSettings), isFalse);

      Access.signIn(Access.ownerId);
      expect(Access.role, StaffRole.owner);
      expect(staff.activeCashierId.value, isNull);
    });

    test(
      'unlocking again keeps the sign-in time; a new person resets it',
      () async {
        await LicenseService.setPin('1111');
        staff.addStaff(member('cash', 'Cashier', '2222'));
        expect(Access.signedInAt, isNull);

        Access.signIn('cash');
        final first = Access.signedInAt;
        expect(first, isNotNull);

        await Future<void>.delayed(const Duration(milliseconds: 5));
        Access.signIn('cash'); // same person unlocks again
        expect(Access.signedInAt, first);

        Access.signIn(Access.ownerId); // someone else takes over
        expect(Access.signedInAt!.isAfter(first!), isTrue);
      },
    );

    test(
      'managers approve, cashiers cannot, owner settings need the owner',
      () async {
        await LicenseService.setPin('1111');
        staff.addStaff(member('cash', 'Cashier', '2222'));
        staff.addStaff(member('mgr', 'Manager', '3333'));

        expect(Access.canApprove('3333', Perm.discount), isTrue);
        expect(Access.canApprove('2222', Perm.discount), isFalse);
        expect(Access.canApprove('3333', Perm.ownerSettings), isFalse);
        expect(Access.canApprove('1111', Perm.ownerSettings), isTrue);
        expect(Access.canApprove('0000', Perm.discount), isFalse);
      },
    );

    test('PINs must be unique', () async {
      await LicenseService.setPin('1111');
      staff.addStaff(member('cash', 'Cashier', '2222'));
      expect(Access.pinTaken('1111'), isTrue);
      expect(Access.pinTaken('2222'), isTrue);
      expect(Access.pinTaken('2222', exceptStaffId: 'cash'), isFalse);
      expect(Access.pinTaken('4444'), isFalse);
    });

    test('turning the PIN lock off turns staff sign-in off', () async {
      await LicenseService.setPin('1111');
      staff.addStaff(member('cash', 'Cashier', '2222'));
      Access.signIn('cash');
      expect(Access.role, StaffRole.cashier);

      await LicenseService.setPin('');
      expect(Access.staffMode, isFalse);
      expect(Access.role, StaffRole.owner);
      // Staff PINs don't open the app on their own.
      expect(Access.identify('2222'), isNull);
    });

    test('staff PINs survive a save and load', () {
      final m = member('cash', 'Cashier', '2222');
      final back = StaffModel.fromMap(m.toMap());
      expect(back.hasPin, isTrue);
      expect(LicenseService.pinMatchesHash('2222', back.pinHash), isTrue);
      expect(LicenseService.pinMatchesHash('2223', back.pinHash), isFalse);
      expect(StaffModel.fromMap({'id': 'x', 'name': 'x'}).hasPin, isFalse);
    });
  });
}
