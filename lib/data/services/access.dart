import 'package:ad_shop_pos/data/models/staff_model.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:ad_shop_pos/modules/staff/staff_controller.dart';
import 'package:get/get.dart';
import 'package:hive_flutter/hive_flutter.dart';

/// Things a cashier can't do on their own.
enum Perm {
  /// An extra discount at checkout.
  discount('give a discount'),

  /// Returns and refunds.
  refund('give a refund'),

  /// Adding, editing or deleting products, prices and stock.
  editProducts('change products'),

  /// Reports, profit and margins.
  viewReports('see reports and profit'),

  /// Shop expenses.
  expenses('open expenses'),

  /// Deleting records: returns, payments, customers.
  deleteRecords('delete records'),

  /// Seeing everyone's hours and correcting clock-in times.
  timesheet('see and correct the time sheet'),

  /// Shop settings, backups and restore, staff, license and PIN.
  /// Owner only: a manager can't approve these.
  ownerSettings('change shop settings');

  const Perm(this.action);

  /// What the permission lets someone do, for prompts ("… to give a refund").
  final String action;
}

/// Who is using the app, by what they may do.
enum StaffRole {
  owner('Owner'),
  manager('Manager'),
  cashier('Cashier');

  const StaffRole(this.label);
  final String label;

  /// The role saved on a staff member ("Cashier", "Manager", "Owner").
  static StaffRole of(String saved) => switch (saved.trim().toLowerCase()) {
    'owner' => StaffRole.owner,
    'manager' => StaffRole.manager,
    _ => StaffRole.cashier,
  };

  /// One line on what the role can do, for the staff form.
  String get summary => switch (this) {
    StaffRole.owner => 'Everything, including settings and backups.',
    StaffRole.manager =>
      'Discounts, refunds, products, reports, expenses and the time sheet. Not settings.',
    StaffRole.cashier =>
      'Sales, customers and credit. A manager approves the rest.',
  };
}

/// Staff roles and permissions.
///
/// Staff sign-in is on when the app's PIN lock is on and at least one staff
/// member has their own PIN. The PIN typed on the lock screen then says who
/// is working: the app PIN is the owner, a staff PIN is that person. With
/// staff sign-in off, everyone can do everything, as before.
class Access {
  Access._();

  static StaffController get _staff => Get.find<StaffController>();

  /// Whether a [role] may do [perm].
  static bool allows(StaffRole role, Perm perm) => switch (role) {
    StaffRole.owner => true,
    StaffRole.manager => perm != Perm.ownerSettings,
    StaffRole.cashier => false,
  };

  /// Whether staff sign in with their own PINs.
  static bool get staffMode =>
      LicenseService.isPinEnabled && _staff.staff.any((s) => s.hasPin);

  /// The staff member signed in, or null for the owner (and when staff
  /// sign-in is off).
  static StaffModel? get currentStaff {
    if (!staffMode) return null;
    final s = _staff.activeCashier;
    return s != null && s.hasPin ? s : null;
  }

  /// The role of whoever is using the app now.
  static StaffRole get role {
    final s = currentStaff;
    return s == null ? StaffRole.owner : StaffRole.of(s.role);
  }

  /// Whether whoever is using the app may do [perm] without approval.
  /// Reads reactive state, so an Obx using it updates on a user switch.
  static bool can(Perm perm) => allows(role, perm);

  /// Who [pin] belongs to: 'owner', a staff id, or null when it matches
  /// nobody. Staff PINs only count while staff sign-in is possible.
  static String? identify(String pin) {
    if (LicenseService.verifyPin(pin)) return ownerId;
    if (!LicenseService.isPinEnabled) return null;
    for (final s in _staff.staff) {
      if (s.hasPin && LicenseService.pinMatchesHash(pin, s.pinHash)) {
        return s.id;
      }
    }
    return null;
  }

  /// Whether [pin] belongs to someone allowed to approve [perm]: the owner,
  /// or a staff member whose role allows it.
  static bool canApprove(String pin, Perm perm) {
    final who = identify(pin);
    if (who == null) return false;
    if (who == ownerId) return true;
    final s = _staff.findById(who);
    return s != null && allows(StaffRole.of(s.role), perm);
  }

  /// Whether [pin] is already used by the owner or another staff member
  /// (PINs must be unique, because the PIN alone says who is signing in).
  static bool pinTaken(String pin, {String? exceptStaffId}) {
    if (LicenseService.verifyPin(pin)) return true;
    return _staff.staff.any(
      (s) =>
          s.id != exceptStaffId &&
          s.hasPin &&
          LicenseService.pinMatchesHash(pin, s.pinHash),
    );
  }

  /// Makes [who] (from [identify]) the person using the app. Sales are
  /// then recorded under them.
  static void signIn(String who) {
    // Unlocking again keeps the start time; a different person starts anew.
    final current = _staff.activeCashierId.value ?? ownerId;
    if (current != who || signedInAt == null) {
      Hive.box(
        'settings',
      ).put(_signedInAtKey, DateTime.now().toIso8601String());
    }
    if (who == ownerId) {
      _staff.clearActiveCashier();
    } else {
      _staff.setActiveCashier(who);
    }
  }

  /// When whoever is using the app now signed in (null before the first
  /// staff sign-in).
  static DateTime? get signedInAt {
    final raw = Hive.box('settings').get(_signedInAtKey);
    return raw is String ? DateTime.tryParse(raw) : null;
  }

  static const _signedInAtKey = 'signed_in_at';

  /// Stands for the owner in [identify] and [signIn].
  static const ownerId = 'owner';
}
