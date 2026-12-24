import 'dart:convert';
import 'dart:io' show HttpDate;
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;

/// Service for license key validation via Firebase Firestore.
///
/// Firestore collections:
///   - `licenses` — license key docs (ID = license key, e.g. "CNPO-K7ZM-2XN4-PQ9R")
///   - `trial_devices` — trial device records (ID = device ID, prevents repeat trials)
///
/// License fields: shopName, active, plan, maxDevices, expiresAt, devices[],
///         customerPhone, activatedAt. `devices` is a list of
///         {id, addedAt, lastUsed, label} objects (see `_Device`).
/// Trial device fields: trialStartedAt, deviceModel, trialDurationDays
///
/// Plans: "free", "monthly", "6month", "yearly", "lifetime"
/// Trial: 14-day free trial on first install, all premium features unlocked.
class LicenseService {
  static final _box = Hive.box('settings');

  // =================== Reactive State ===================

  /// Bumped every time license/trial state changes (activation, expiry,
  /// deactivation, trial start...). Because every getter below is static and
  /// reads straight from Hive, the UI has no other way of knowing that
  /// something changed — so any widget that renders license-dependent UI
  /// (banners, plan tiles, premium gates) reads this inside an [Obx] and
  /// therefore rebuilds automatically.
  static final RxInt revision = 0.obs;

  /// Call at the end of every method that mutates license or trial state.
  static void _notifyChanged() {
    revision.value++;
  }

  // =================== Trial Constants ===================

  /// Number of days the free trial lasts.
  static const int trialDurationDays = 14;

  /// Maximum products allowed on the free plan.
  static const int freeMaxProducts = 14;

  /// Days an activated license keeps working without a successful online
  /// check. After that, new sales wait until the app gets online once.
  static const int offlineGraceDays = 7;

  // =================== Trusted Clock ===================
  //
  // Trial and expiry dates must not move back when someone sets the phone's
  // clock back. The app remembers the latest time it has seen
  // (`license_clockHigh`), never counts from earlier than that, and sets it
  // from Google's servers whenever it gets online.

  static const _clockHighKey = 'license_clockHigh';

  /// How far behind the remembered time the clock may be before the app
  /// treats it as wrong (small drift and time-zone travel are fine).
  static const _clockTolerance = Duration(hours: 1);

  static DateTime? get _clockHigh {
    final ms = _box.get(_clockHighKey);
    return ms is int ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
  }

  /// The current time, never earlier than the latest time this app has seen.
  static DateTime get trustedNow {
    final now = DateTime.now();
    final high = _clockHigh;
    return high != null && high.isAfter(now) ? high : now;
  }

  /// True when the phone's clock is well behind a time the app has already
  /// seen, so it was probably set back.
  static bool get clockLooksWrong {
    final high = _clockHigh;
    if (high == null) return false;
    return DateTime.now().isBefore(high.subtract(_clockTolerance));
  }

  /// Remembers the current time if it is later than anything seen before.
  /// Called on start-up, on resume and after each license check.
  static Future<void> noteClock() async {
    final now = DateTime.now();
    final high = _clockHigh;
    if (high == null || now.isAfter(high)) {
      await _box.put(_clockHighKey, now.millisecondsSinceEpoch);
    }
  }

  /// Reads the real time from Google's servers (the HTTP `Date` header) and
  /// makes it the remembered time. Returns null when offline.
  static Future<DateTime?> _syncServerClock() async {
    if (kIsWeb) return null;
    try {
      final res = await http
          .head(Uri.parse('https://www.googleapis.com/generate_204'))
          .timeout(const Duration(seconds: 5));
      final date = res.headers['date'];
      if (date == null) return null;
      final server = HttpDate.parse(date).toLocal();
      await _box.put(_clockHighKey, server.millisecondsSinceEpoch);
      // Trial days and the "clock looks wrong" banner depend on this.
      _notifyChanged();
      return server;
    } catch (e) {
      debugPrint('Server time unavailable: $e');
      return null;
    }
  }

  // =================== Offline Limit ===================

  /// Days since the license was last confirmed online (null if never).
  static int? get daysSinceVerified {
    final last = lastVerified;
    if (last == null) return null;
    return trustedNow.difference(last).inDays;
  }

  /// True when an activated license has gone too long without an online
  /// check, or the clock looks wrong.
  static bool get needsOnlineCheck {
    if (!isActivated) return false;
    if (clockLooksWrong) return true;
    final last = lastVerified;
    if (last == null) return true;
    // A check stamped in the "future" came from a clock set forward.
    if (last.isAfter(trustedNow.add(_clockTolerance))) return true;
    return trustedNow.difference(last) >=
        const Duration(days: offlineGraceDays);
  }

  /// Days left before sales pause for an online check (null when not
  /// activated or no check is recorded).
  static int? get onlineCheckDaysLeft {
    if (!isActivated) return null;
    final since = daysSinceVerified;
    if (since == null) return null;
    final left = offlineGraceDays - since;
    return left < 0 ? 0 : left;
  }

  /// New sales are paused: the license needs an online check, or the
  /// phone's clock looks wrong (this also covers trials).
  static bool get salesBlocked => needsOnlineCheck || clockLooksWrong;

  // =================== Activation Status ===================

  /// Check if this device is already activated (has a paid license key).
  static bool get isActivated {
    return _box.get('license_activated', defaultValue: false) as bool;
  }

  /// Get the activated shop name.
  static String get shopName {
    return _box.get('license_shopName', defaultValue: '') as String;
  }

  /// Get the activated license key.
  static String get licenseKey {
    return _box.get('license_key', defaultValue: '') as String;
  }

  /// Get the license expiry date (null if not set or never expires).
  static DateTime? get expiresAt {
    final str = _box.get('license_expiresAt') as String?;
    if (str == null || str.isEmpty) return null;
    return DateTime.tryParse(str);
  }

  /// When this device last verified a license against the server.
  ///
  /// `verifyActiveLicense` stamps this on every successful Firestore check
  /// and leaves it untouched when it falls back to the offline "trust the
  /// saved copy" path. Comparing it before and after a check is therefore a
  /// reliable way to tell a live server read apart from an offline one.
  static DateTime? get lastVerified {
    final str = _box.get('license_lastVerified') as String?;
    if (str == null || str.isEmpty) return null;
    return DateTime.tryParse(str);
  }

  /// Check if license is expired.
  static bool get isExpired {
    final exp = expiresAt;
    if (exp == null) return false;
    return exp.isBefore(trustedNow);
  }

  /// Days until license expires (null if no expiry / lifetime).
  static int? get daysUntilExpiry {
    final exp = expiresAt;
    if (exp == null) return null;
    return exp.difference(trustedNow).inDays;
  }

  /// Get the deactivation reason (shown on activation screen).
  static String get deactivationReason {
    return _box.get('license_deactivationReason', defaultValue: '') as String;
  }

  /// Check if there's a deactivation reason to show.
  static bool get hasDeactivationReason {
    return (_box.get('license_deactivationReason', defaultValue: '') as String)
        .isNotEmpty;
  }

  /// Clear the deactivation reason (after it's been shown).
  static void clearDeactivationReason() {
    _box.delete('license_deactivationReason');
    _notifyChanged();
  }

  // =================== Plan & Premium ===================

  /// Get the current plan type.
  /// Returns: "trial", "free", "monthly", "6month", "yearly", "lifetime"
  /// Paid plan always supersedes trial — if user has an active license,
  /// we show the paid plan regardless of whether trial is also running.
  static String get plan {
    if (isActivated) {
      return _box.get('license_plan', defaultValue: 'free') as String;
    }
    if (isTrialActive) return 'trial';
    return 'free';
  }

  /// Get the stored plan (without trial override). Used for display purposes.
  static String get storedPlan {
    return _box.get('license_plan', defaultValue: 'free') as String;
  }

  /// Check if the user has premium access (paid plan OR active trial).
  /// Paid plan always supersedes trial — if user has an active license,
  /// we consider them premium via the paid plan, not the trial.
  static bool get isPremium {
    // Paid license overrides everything
    if (isActivated) {
      // Lifetime never expires
      final p = storedPlan;
      if (p == 'lifetime') return true;

      // Monthly / 6-month / yearly — check expiry. Going too long without
      // an online check pauses new sales (see [salesBlocked]) rather than
      // taking premium features away.
      if (p == 'monthly' || p == '6month' || p == 'yearly') {
        return !isExpired;
      }
      return false;
    }

    // No paid license — check trial
    if (isTrialActive) return true;

    // Neither paid nor trial
    return false;
  }

  /// Check if user is on the free tier (no premium, no trial).
  static bool get isFreeTier {
    return !isPremium && !isTrialActive;
  }

  /// Whether this device is a **paying customer** — a licence key is
  /// activated AND currently valid (not expired, within offline grace).
  ///
  /// Distinct from [isPremium], which is also true during a free trial, and
  /// from [isPaidPlan], which ignores activation/expiry. A trial or free-tier
  /// user is NOT a paying customer. Used to suppress the "Powered by
  /// Codynest" vendor branding on receipts, invoices and reports once the
  /// owner has bought a licence.
  static bool get isPayingCustomer {
    return isActivated && isPremium;
  }

  /// Maximum number of products allowed for current plan.
  static int get maxProducts {
    if (isPremium) return 999999; // Unlimited
    return freeMaxProducts;
  }

  // =================== Trial ===================

  /// Check if this is the first time the app is launched (no trial or activation).
  static bool get isFirstInstall {
    return !_box.containsKey('trial_startDate') && !isActivated;
  }

  /// Get the trial start date.
  static DateTime? get trialStartDate {
    final str = _box.get('trial_startDate') as String?;
    if (str == null || str.isEmpty) return null;
    return DateTime.tryParse(str);
  }

  /// Check if the trial is currently active.
  static bool get isTrialActive {
    final start = trialStartDate;
    if (start == null) return false;
    if (_box.get('trial_expired', defaultValue: false) as bool) return false;
    final daysElapsed = trustedNow.difference(start).inDays;
    return daysElapsed < trialDurationDays;
  }

  /// Days remaining in the trial (0 if expired or no trial).
  static int get trialDaysRemaining {
    final start = trialStartDate;
    if (start == null) return 0;
    final daysElapsed = trustedNow.difference(start).inDays;
    final remaining = trialDurationDays - daysElapsed;
    return remaining > 0 ? remaining : 0;
  }

  /// Start the 14-day free trial.
  /// Also registers the device in Firestore to prevent repeat trials
  /// after clearing app data. [customerPhone] is required for trial
  /// verification — stored in Firestore for WhatsApp follow-up reminders.
  static Future<void> startTrial({String customerPhone = ''}) async {
    await _box.put('trial_startDate', DateTime.now().toIso8601String());
    await _box.put('trial_expired', false);
    if (customerPhone.isNotEmpty) {
      await _box.put('trial_customerPhone', customerPhone);
    }
    // Register device in Firestore to block repeat trials on this device
    await registerTrialDevice(customerPhone: customerPhone);
    _notifyChanged();
  }

  /// Mark the trial as expired (called when trial days run out).
  static void expireTrial() {
    _box.put('trial_expired', true);
    _notifyChanged();
  }

  /// Check if trial has just expired (was active but now expired).
  /// Used to show "trial expired" message once.
  static bool get trialJustExpired {
    final start = trialStartDate;
    if (start == null) return false;
    final wasNotExpired =
        !(_box.get('trial_expired', defaultValue: false) as bool);
    final daysElapsed = trustedNow.difference(start).inDays;
    final isNowExpired = daysElapsed >= trialDurationDays;
    return wasNotExpired && isNowExpired;
  }

  // =================== Trial Device Tracking (Firestore) ===================

  /// Check if this device has ever had a trial (even if expired).
  /// Used to determine whether to show the "Start Free Trial" card.
  static bool get hasUsedTrial {
    return _box.containsKey('trial_startDate');
  }

  /// Check if this device can start a NEW trial (never used one, not activated).
  static bool get canStartNewTrial {
    return !hasUsedTrial && !isActivated;
  }

  /// Check Firestore if this device has already used a free trial.
  /// Returns:
  ///   - `true`  → device is eligible (no record found)
  ///   - `false` → device already used a trial (blocked)
  ///   - `null`  → offline / Firestore unreachable (provisional allow)
  static Future<bool?> checkDeviceTrialEligibility() async {
    try {
      final currentDeviceId = await deviceId;
      final doc = await FirebaseFirestore.instance
          .collection('trial_devices')
          .doc(currentDeviceId)
          .get();

      if (doc.exists) {
        debugPrint('⚠️ Device already used trial — repeat blocked');
        return false;
      }
      return true;
    } catch (e) {
      debugPrint('⚠️ Trial eligibility check failed (offline?): $e');
      return null; // Can't verify — allow provisional trial
    }
  }

  /// Register this device in Firestore as having used a trial.
  /// Prevents repeat trials on the same device after clearing app data.
  /// [customerPhone] is stored for WhatsApp follow-up reminders.
  static Future<void> registerTrialDevice({String customerPhone = ''}) async {
    try {
      final currentDeviceId = await deviceId;
      final deviceModel = await deviceLabel;

      final docData = <String, dynamic>{
        'trialStartedAt': FieldValue.serverTimestamp(),
        'lastUsedAt': FieldValue.serverTimestamp(),
        'deviceModel': deviceModel,
        'trialDurationDays': trialDurationDays,
      };
      if (customerPhone.isNotEmpty) {
        docData['customerPhone'] = customerPhone;
      }

      await FirebaseFirestore.instance
          .collection('trial_devices')
          .doc(currentDeviceId)
          .set(docData);
      debugPrint('✅ Trial device registered in Firestore: $currentDeviceId');

      // Clear pending flag if it was set
      await _box.delete('trial_registrationPending');
    } catch (e) {
      debugPrint('⚠️ Failed to register trial device in Firestore: $e');
      // Mark for retry on next online connection
      await _box.put('trial_registrationPending', true);
    }
  }

  /// A readable name for this device, e.g. "samsung SM-A515F" or
  /// "iPhone 13". Stored with each device on a license so the owner can tell
  /// their phones apart when removing one.
  static Future<String> get deviceLabel async {
    final info = DeviceInfoPlugin();
    try {
      if (kIsWeb) {
        final web = await info.webBrowserInfo;
        final name = '${web.browserName.name} ${web.platform ?? ""}'.trim();
        return name.isEmpty || name == 'unknown' ? 'Web Browser' : name;
      }
      switch (defaultTargetPlatform) {
        case TargetPlatform.android:
          final android = await info.androidInfo;
          final brand = android.brand.isEmpty
              ? ''
              : '${android.brand[0].toUpperCase()}${android.brand.substring(1)} ';
          return '$brand${android.model}';
        case TargetPlatform.iOS:
          final ios = await info.iosInfo;
          final name = ios.modelName;
          // The simulator and unrecognised new models report "Unknown".
          return name.isEmpty || name.toLowerCase().startsWith('unknown')
              ? ios.model
              : name;
        case TargetPlatform.macOS:
          return (await info.macOsInfo).computerName;
        case TargetPlatform.windows:
          return (await info.windowsInfo).computerName;
        case TargetPlatform.linux:
          return (await info.linuxInfo).prettyName;
        default:
          return 'unknown';
      }
    } catch (e) {
      debugPrint('⚠️ Failed to get device model: $e');
      return 'unknown';
    }
  }

  /// A trial started before the Android id change is recorded under the old
  /// id. Record it under the new one too, so reinstalling the app can't start
  /// a second trial. Runs once.
  static Future<void> _migrateTrialRecord() async {
    if (_box.get('trial_idMigrated', defaultValue: false) as bool) return;
    final legacy = await _legacyDeviceId();
    final current = await deviceId;
    if (legacy == null || legacy == current) {
      await _box.put('trial_idMigrated', true);
      return;
    }
    try {
      final col = FirebaseFirestore.instance.collection('trial_devices');
      final doc = await col.doc(current).get(
        const GetOptions(source: Source.server),
      );
      if (!doc.exists) {
        await col.doc(current).set({
          'trialStartedAt': trialStartDate != null
              ? Timestamp.fromDate(trialStartDate!)
              : FieldValue.serverTimestamp(),
          'lastUsedAt': FieldValue.serverTimestamp(),
          'deviceModel': await deviceLabel,
          'trialDurationDays': trialDurationDays,
          if (trialCustomerPhone.isNotEmpty) 'customerPhone': trialCustomerPhone,
        });
      }
      await _box.put('trial_idMigrated', true);
    } catch (e) {
      debugPrint('⚠️ Trial record migration failed (will retry): $e');
    }
  }

  /// Update the "last used" timestamp for this device's trial record.
  /// Called on app start so the admin panel can see when a trial device
  /// was last active.
  static Future<void> _touchTrialDeviceLastUsed() async {
    try {
      final currentDeviceId = await deviceId;
      await FirebaseFirestore.instance
          .collection('trial_devices')
          .doc(currentDeviceId)
          .update({'lastUsedAt': FieldValue.serverTimestamp()});
    } catch (e) {
      debugPrint('⚠️ Failed to update trial device last-used timestamp: $e');
    }
  }

  /// Check if trial registration is pending (failed due to offline).
  static bool get trialRegistrationPending {
    return _box.get('trial_registrationPending', defaultValue: false) as bool;
  }

  /// Retry pending trial device registration (called when app goes online).
  static Future<void> retryTrialRegistration() async {
    if (!trialRegistrationPending) return;
    final phone = _box.get('trial_customerPhone', defaultValue: '') as String;
    await registerTrialDevice(customerPhone: phone);
  }

  /// Get the phone number stored during trial registration.
  static String get trialCustomerPhone {
    return _box.get('trial_customerPhone', defaultValue: '') as String;
  }

  /// Mark that this device has already used a trial (from Firestore record).
  /// Called when Firestore shows device already had trial but local data
  /// was cleared. Sets an old expired trial locally so:
  ///   - `isFirstInstall` returns false (no new auto-trial)
  ///   - `hasUsedTrial` returns true (hides trial card on activation screen)
  static Future<void> markTrialAlreadyUsed() async {
    await _box.put('trial_startDate', DateTime(2020, 1, 1).toIso8601String());
    await _box.put('trial_expired', true);
    _notifyChanged();
  }

  // =================== PIN Lock ===================

  /// Check if PIN lock is enabled.
  static bool get isPinEnabled {
    return _box.get('license_pinEnabled', defaultValue: false) as bool;
  }

  // The PIN is never stored as typed. It is kept as a salted, slow hash
  // ("v1$rounds$salt$hash") under `license_pinHash`. Older installs kept it
  // in plain text under `license_pin`; [migratePinStorage] converts that on
  // start-up, and [verifyPin] still accepts it until then.
  static const _pinHashKey = 'license_pinHash';
  static const _legacyPinKey = 'license_pin';
  static const _pinRounds = 20000;

  static String _hashPin(String pin, List<int> salt, int rounds) {
    var digest = sha256.convert([...salt, ...utf8.encode(pin)]).bytes;
    for (var i = 1; i < rounds; i++) {
      digest = sha256.convert([...digest, ...salt]).bytes;
    }
    return base64Url.encode(digest);
  }

  static String _encodePin(String pin) {
    final rnd = Random.secure();
    final salt = List<int>.generate(16, (_) => rnd.nextInt(256));
    final hash = _hashPin(pin, salt, _pinRounds);
    return 'v1\$$_pinRounds\$${base64Url.encode(salt)}\$$hash';
  }

  static bool _sameText(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  /// Moves a PIN saved in plain text by an older version to the hashed form.
  static Future<void> migratePinStorage() async {
    final legacy = _box.get(_legacyPinKey);
    if (legacy is! String) return;
    if (legacy.isNotEmpty && _box.get(_pinHashKey) == null) {
      await _box.put(_pinHashKey, _encodePin(legacy));
    }
    await _box.delete(_legacyPinKey);
  }

  /// Set PIN lock. An empty [pin] removes it.
  static Future<void> setPin(String pin) async {
    if (pin.isEmpty) {
      await _box.delete(_pinHashKey);
    } else {
      await _box.put(_pinHashKey, _encodePin(pin));
    }
    await _box.delete(_legacyPinKey);
    await _box.put('license_pinEnabled', pin.isNotEmpty);
  }

  /// Toggle PIN lock on/off.
  static Future<void> togglePin(bool enabled) async {
    await _box.put('license_pinEnabled', enabled);
  }

  /// Verify a PIN.
  static bool verifyPin(String pin) {
    if (pin.isEmpty) return false;
    final stored = _box.get(_pinHashKey);
    if (stored is String) {
      final parts = stored.split(r'$');
      if (parts.length != 4 || parts[0] != 'v1') return false;
      final rounds = int.tryParse(parts[1]) ?? 0;
      if (rounds <= 0) return false;
      final List<int> salt;
      try {
        salt = base64Url.decode(parts[2]);
      } catch (_) {
        return false;
      }
      return _sameText(_hashPin(pin, salt, rounds), parts[3]);
    }
    // Not migrated yet (plain text from an older version).
    final legacy = _box.get(_legacyPinKey);
    return legacy is String && legacy.isNotEmpty && _sameText(pin, legacy);
  }

  // ── Wrong-PIN lockout ──
  // Shared by the unlock screen and the "enter current PIN" check, and
  // stored in Hive so restarting the app doesn't reset it. Each lockout in
  // a row lasts longer: 30s, 1m, 5m, then 15m.

  /// Wrong tries allowed before the keypad locks.
  static const pinMaxAttempts = 5;
  static const _pinLockSteps = [
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 5),
    Duration(minutes: 15),
  ];

  static int get _pinFailed =>
      _box.get('license_pinFailed', defaultValue: 0) as int;
  static int get _pinLockouts =>
      _box.get('license_pinLockouts', defaultValue: 0) as int;

  /// Time left before PIN entry is allowed again (zero when not locked).
  static Duration get pinLockRemaining {
    final ms = _box.get('license_pinLockedUntil', defaultValue: 0) as int;
    if (ms == 0) return Duration.zero;
    final left = DateTime.fromMillisecondsSinceEpoch(
      ms,
    ).difference(DateTime.now());
    if (left <= Duration.zero) return Duration.zero;
    // Guard against the clock being moved back: never wait longer than
    // the longest step.
    return left > _pinLockSteps.last ? _pinLockSteps.last : left;
  }

  /// Records a wrong PIN. Returns the tries left before a lockout; 0 means
  /// the keypad is now locked for [pinLockRemaining].
  static Future<int> registerPinFailure() async {
    final failed = _pinFailed + 1;
    if (failed < pinMaxAttempts) {
      await _box.put('license_pinFailed', failed);
      return pinMaxAttempts - failed;
    }
    final lockouts = _pinLockouts;
    final step = _pinLockSteps[lockouts.clamp(0, _pinLockSteps.length - 1)];
    await _box.put('license_pinFailed', 0);
    await _box.put('license_pinLockouts', lockouts + 1);
    await _box.put(
      'license_pinLockedUntil',
      DateTime.now().add(step).millisecondsSinceEpoch,
    );
    return 0;
  }

  /// Clears the counters after a correct PIN.
  static Future<void> resetPinFailures() async {
    await _box.put('license_pinFailed', 0);
    await _box.put('license_pinLockouts', 0);
    await _box.put('license_pinLockedUntil', 0);
  }

  /// Whether "Forgot PIN?" can be resolved with the license key (only
  /// activated devices have one stored).
  static bool get canResetPinWithKey =>
      isActivated && licenseKey.trim().isNotEmpty;

  /// Forgot-PIN recovery: if [input] matches this device's license key
  /// (case, spaces and dashes ignored), turns PIN lock off and clears the
  /// lockout so the owner can set a new PIN. Returns false on mismatch.
  static Future<bool> resetPinWithLicenseKey(String input) async {
    String norm(String v) =>
        v.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    if (!canResetPinWithKey) return false;
    final given = norm(input);
    if (given.isEmpty || given != norm(licenseKey)) return false;
    await setPin('');
    await resetPinFailures();
    return true;
  }

  /// "28s" / "4m 10s" — for lockout countdowns.
  static String formatPinWait(Duration d) {
    final secs = d.inSeconds + 1;
    if (secs < 60) return '${secs}s';
    final m = secs ~/ 60, r = secs % 60;
    return r == 0 ? '${m}m' : '${m}m ${r}s';
  }

  // =================== Device Info ===================

  /// Get this device's unique ID.
  ///
  /// The id is stable across app reinstalls (hardware-derived) but varies
  /// per physical device. On **Android** it folds in brand + model in
  /// addition to `ANDROID_ID`, because `ANDROID_ID` alone can collide
  /// (shared emulators, some OEM ROMs) and was making different devices
  /// report the same id.
  ///
  /// The result is cached for the session: it never changes while the app
  /// runs, and it is read on every license check.
  static Future<String> get deviceId async {
    final cached = _cachedDeviceId;
    if (cached != null) return cached;
    _deviceIdCacheable = true;
    final id = await _computeDeviceId();
    if (_deviceIdCacheable) _cachedDeviceId = id;
    return id;
  }

  static String? _cachedDeviceId;
  static bool _deviceIdCacheable = true;

  /// The iOS Keychain keeps its items when the app is deleted, unlike
  /// `identifierForVendor`, which changes on a reinstall. `_this_device`
  /// keeps the id off backups, so a new phone restored from this one's
  /// backup still counts as a new device.
  static const _keychain = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );
  static const _keychainDeviceIdKey = 'codynest.deviceId';

  /// iOS id that survives a reinstall. The first id this phone ever reported
  /// (`ios_<identifierForVendor>`) is saved in the Keychain and reused, so
  /// phones activated before this change keep their device slot.
  ///
  /// Without this, deleting and reinstalling the app made the phone look new:
  /// it used up another device slot on the license (and could hit "Device
  /// limit reached"), and could start another free trial.
  static Future<String> _iosDeviceId(DeviceInfoPlugin info) async {
    var readOk = false;
    try {
      final saved = await _keychain.read(key: _keychainDeviceIdKey);
      readOk = true;
      if (saved != null && saved.isNotEmpty) return saved;
    } catch (e) {
      debugPrint('⚠️ Keychain read failed: $e');
    }
    final vendorId = (await info.iosInfo).identifierForVendor;
    final id = (vendorId == null || vendorId.isEmpty)
        ? await _fallbackDeviceId()
        : 'ios_$vendorId';
    if (readOk) {
      try {
        await _keychain.write(key: _keychainDeviceIdKey, value: id);
      } catch (e) {
        debugPrint('⚠️ Keychain write failed: $e');
      }
    } else {
      // The Keychain may hold a different saved id we couldn't read just
      // now (e.g. before the first unlock). Don't overwrite it, and don't
      // keep this answer for the session either.
      _deviceIdCacheable = false;
    }
    return id;
  }

  static const _deviceChannel = MethodChannel('com.codynest.pos/device');
  static const _androidIdKey = 'device_androidId';

  /// Known bad ANDROID_ID shared by many old (Android 2.2) phones.
  static const _brokenAndroidId = '9774d56d682e549c';

  /// `android_<ANDROID_ID>`: unique per phone and kept across reinstalls.
  ///
  /// Replaces the old id, which was built from `Build.ID` (the Android
  /// *system build number*, not a per-phone id) plus brand and model. That
  /// was the same on every phone of one model and Android version, so a
  /// second shop with a popular phone was refused a free trial, and it
  /// changed after a system update, which logged paying customers out.
  /// Phones registered with the old id are moved over on their next check
  /// (see [_legacyDeviceId]).
  static Future<String> _androidDeviceId(DeviceInfoPlugin info) async {
    try {
      final raw = await _deviceChannel.invokeMethod<String>('getAndroidId');
      final id = raw?.trim() ?? '';
      if (id.isNotEmpty && id != _brokenAndroidId) {
        if (_box.get(_androidIdKey) != id) await _box.put(_androidIdKey, id);
        return 'android_$id';
      }
    } catch (e) {
      debugPrint('⚠️ ANDROID_ID unavailable: $e');
    }
    // Keep answering the same id if it was read before, so one failed read
    // can't make this phone look new.
    final saved = _box.get(_androidIdKey) as String?;
    if (saved != null && saved.isNotEmpty) return 'android_$saved';
    _deviceIdCacheable = false;
    return (await _legacyDeviceId(info))!;
  }

  /// The id this phone used before [_androidDeviceId] (Android only), so a
  /// license or trial registered with it can be moved to the new id.
  static Future<String?> _legacyDeviceId([DeviceInfoPlugin? info]) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      final android = await (info ?? DeviceInfoPlugin()).androidInfo;
      return 'android_${android.id}_${android.brand}_${android.model}';
    } catch (_) {
      return null;
    }
  }

  static Future<String> _computeDeviceId() async {
    // ── Web: generate a browser fingerprint ──
    if (kIsWeb) {
      // Check if we already have a stored web device ID
      final storedId = _box.get('web_deviceId') as String?;
      if (storedId != null && storedId.isNotEmpty) {
        return 'web_$storedId';
      }
      // Generate a unique ID for this browser instance
      // (stored in Hive so it persists across sessions)
      final newId = DateTime.now().microsecondsSinceEpoch.toString();
      await _box.put('web_deviceId', newId);
      return 'web_$newId';
    }

    // ── Native platforms ──
    final deviceInfo = DeviceInfoPlugin();
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        return _androidDeviceId(deviceInfo);
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        return _iosDeviceId(deviceInfo);
      } else if (defaultTargetPlatform == TargetPlatform.macOS) {
        final mac = await deviceInfo.macOsInfo;
        final id = mac.systemGUID;
        if (id == null || id.isEmpty) return _fallbackDeviceId();
        return 'macos_$id';
      } else if (defaultTargetPlatform == TargetPlatform.windows) {
        final win = await deviceInfo.windowsInfo;
        return 'windows_${win.computerName}';
      } else if (defaultTargetPlatform == TargetPlatform.linux) {
        final linux = await deviceInfo.linuxInfo;
        final id = linux.machineId;
        if (id == null || id.isEmpty) return _fallbackDeviceId();
        return 'linux_$id';
      }
    } catch (e) {
      debugPrint('⚠️ Failed to get device ID: $e');
    }
    // Never return a constant: a shared id would make every affected device
    // look like one. Persist a per-device stand-in instead (web-style).
    return _fallbackDeviceId();
  }

  /// Last-resort per-device id, used only when the hardware id is
  /// unavailable. Stored in Hive so affected devices don't collide.
  static Future<String> _fallbackDeviceId() async {
    final stored = _box.get('local_deviceId') as String?;
    if (stored != null && stored.isNotEmpty) return stored;
    final newId = 'local_${DateTime.now().microsecondsSinceEpoch}';
    await _box.put('local_deviceId', newId);
    return newId;
  }

  // =================== License Validation ===================

  /// Validate a license key against Firestore.
  /// Returns a LicenseResult with success/failure and details.
  static Future<LicenseResult> validateLicense(String key) async {
    final normalized = key.trim().toUpperCase();
    try {
      await noteClock();
      final serverNow = await _syncServerClock();
      final currentDeviceId = await deviceId;
      final legacyId = await _legacyDeviceId();
      final label = await deviceLabel;
      final ref = FirebaseFirestore.instance
          .collection('licenses')
          .doc(normalized);

      // A transaction, so two phones activating at the same moment can't
      // both squeeze past `maxDevices`, and a device another phone just
      // added or removed isn't written back over.
      final result = await FirebaseFirestore.instance
          .runTransaction<LicenseResult>((tx) async {
            final doc = await tx.get(ref);
            if (!doc.exists) {
              return LicenseResult(
                success: false,
                message: 'Invalid license key. Please check and try again.',
              );
            }
            final data = doc.data()!;

            if (data['active'] != true) {
              return LicenseResult(
                success: false,
                message:
                    'This license key has been deactivated. Contact support.',
              );
            }

            final expiresAt = parseExpiry(data['expiresAt']);
            if (expiresAt != null && expiresAt.isBefore(trustedNow)) {
              return LicenseResult(
                success: false,
                message:
                    'License expired on ${_formatDate(expiresAt)}. Contact support to renew.',
              );
            }

            final shopName = data['shopName'] as String? ?? 'My Shop';
            final plan = data['plan'] as String? ?? 'lifetime';
            final maxDevices = _maxDevicesOf(data);
            final devices = _readDevices(data);
            final now = serverNow ?? trustedNow;

            final existing = _findDevice(devices, currentDeviceId);
            final legacy =
                existing == null &&
                    legacyId != null &&
                    legacyId != currentDeviceId
                ? _findDevice(devices, legacyId)
                : null;
            if (legacy != null) {
              // This phone, registered under its old id: move it over
              // instead of taking another slot.
              devices[devices.indexOf(legacy)] = _Device(
                id: currentDeviceId,
                addedAt: legacy.addedAt,
                lastUsed: now,
                label: legacy.label ?? label,
              );
            } else if (existing == null) {
              if (devices.length >= maxDevices) {
                return LicenseResult(
                  success: false,
                  deviceLimitReached: true,
                  maxDevices: maxDevices,
                  message:
                      'This key is already on $maxDevices '
                      '${maxDevices == 1 ? 'phone' : 'phones'}, the most it '
                      'allows. Remove one to use it here.',
                );
              }
              devices.add(
                _Device(
                  id: currentDeviceId,
                  addedAt: now,
                  lastUsed: now,
                  label: label,
                ),
              );
            } else {
              existing.lastUsed = now;
              existing.label ??= label;
            }

            // Writing the clean `devices` shape also migrates a legacy doc.
            tx.update(ref, _devicesUpdateFields(devices));

            return LicenseResult(
              success: true,
              message: 'Activated successfully!',
              shopName: shopName,
              plan: plan,
              expiresAt: expiresAt,
            );
          });

      if (result.success) {
        await _saveActivation(
          key: normalized,
          shopName: result.shopName ?? 'My Shop',
          plan: result.plan ?? 'lifetime',
          expiresAt: result.expiresAt,
          verifiedAt: serverNow,
        );
      }
      return result;
    } catch (e, s) {
      debugPrint('🔥 LICENSE ERROR: $e');
      debugPrint('STACK TRACE: $s');

      String userMessage =
          'Connection error. Please check your internet and try again.';
      if (e.toString().contains('permission-denied') ||
          e.toString().contains('PERMISSION_DENIED')) {
        userMessage = 'Access denied. Please contact support.';
      } else if (e.toString().contains('not-found')) {
        userMessage = 'Invalid license key. Please check and try again.';
      }

      return LicenseResult(success: false, message: userMessage);
    }
  }

  static int _maxDevicesOf(Map<String, dynamic> data) {
    final value = data['maxDevices'];
    return value is num ? value.toInt() : 3;
  }

  // =================== Devices on a license ===================

  /// The phones registered on [key] (this phone's key when omitted), read
  /// from the server. Throws when offline or the key doesn't exist.
  static Future<LicenseDevices> fetchDevices([String? key]) async {
    final k = (key ?? licenseKey).trim().toUpperCase();
    if (k.isEmpty) throw StateError('No license key');
    final doc = await FirebaseFirestore.instance
        .collection('licenses')
        .doc(k)
        .get(const GetOptions(source: Source.server));
    if (!doc.exists) throw StateError('License not found');
    final data = doc.data() ?? const <String, dynamic>{};
    final me = await deviceId;
    final legacy = await _legacyDeviceId();
    final devices = _readDevices(data)
        .map(
          (d) => LicenseDevice(
            id: d.id,
            name: d.label ?? LicenseDevice.nameFromId(d.id),
            addedAt: d.addedAt,
            lastUsed: d.lastUsed,
            isThisPhone: d.id == me || d.id == legacy,
          ),
        )
        .toList()
      // This phone first, then the most recently used.
      ..sort((a, b) {
        if (a.isThisPhone != b.isThisPhone) return a.isThisPhone ? -1 : 1;
        final at = a.lastUsed ?? a.addedAt ?? DateTime(2000);
        final bt = b.lastUsed ?? b.addedAt ?? DateTime(2000);
        return bt.compareTo(at);
      });
    return LicenseDevices(devices: devices, maxDevices: _maxDevicesOf(data));
  }

  /// Frees a device slot on [key]. That phone stops using the license the
  /// next time it checks online. Throws when offline.
  static Future<void> removeDevice(String key, String id) async {
    final ref = FirebaseFirestore.instance
        .collection('licenses')
        .doc(key.trim().toUpperCase());
    await FirebaseFirestore.instance.runTransaction<void>((tx) async {
      final doc = await tx.get(ref);
      if (!doc.exists) return;
      final devices = _readDevices(doc.data() ?? const <String, dynamic>{});
      final before = devices.length;
      devices.removeWhere((d) => d.id == id);
      if (devices.length != before) {
        tx.update(ref, _devicesUpdateFields(devices));
      }
    });
  }

  /// Records this device's activity on [key] without touching the other
  /// devices: re-reads inside a transaction so a phone another device just
  /// added or removed isn't overwritten. Does nothing if this device was
  /// removed in the meantime.
  static Future<void> _touchDevice(
    String key,
    String id,
    DateTime now, {
    String? replaceId,
  }) async {
    final label = await deviceLabel;
    final ref = FirebaseFirestore.instance.collection('licenses').doc(key);
    await FirebaseFirestore.instance.runTransaction<void>((tx) async {
      final doc = await tx.get(ref);
      if (!doc.exists) return;
      final data = doc.data() ?? const <String, dynamic>{};
      final devices = _readDevices(data);
      final device = _findDevice(devices, id);
      if (device != null) {
        device.lastUsed = now;
        device.label ??= label;
      } else {
        // Move this phone from its old id to the new one, keeping its slot.
        final old = replaceId == null ? null : _findDevice(devices, replaceId);
        if (old == null) return;
        devices[devices.indexOf(old)] = _Device(
          id: id,
          addedAt: old.addedAt,
          lastUsed: now,
          label: old.label ?? label,
        );
      }
      tx.update(ref, _devicesUpdateFields(devices));
    });
  }

  /// Background check — verify license is still active (called on app start).
  static Future<bool> verifyActiveLicense() async {
    await noteClock();
    final serverNow = await _syncServerClock();
    if (!isActivated && hasUsedTrial) await _migrateTrialRecord();
    // Check trial status first
    if (isTrialActive && !isActivated) {
      // Check if trial just expired
      if (trialJustExpired) {
        expireTrial();
        return false;
      }

      // Verify provisional trial: if Firestore registration is pending
      // (started while offline), check eligibility now.
      if (trialRegistrationPending) {
        final eligible = await checkDeviceTrialEligibility();
        if (eligible == false) {
          // Device already used a trial — revoke this provisional one
          await markTrialAlreadyUsed();
          debugPrint(
            '⚠️ Provisional trial revoked — device already used trial',
          );
          return false;
        }
        // Eligible or still offline — try to complete registration
        await retryTrialRegistration();
      }

      await _touchTrialDeviceLastUsed();
      return isTrialActive;
    }

    if (!isActivated) return false;

    try {
      final key = licenseKey;
      if (key.isEmpty) return false;

      final doc = await FirebaseFirestore.instance
          .collection('licenses')
          .doc(key)
          .get(const GetOptions(source: Source.server));

      if (!doc.exists) {
        await deactivate(reason: 'License key not found. Contact support.');
        return false;
      }

      final data = doc.data() ?? const <String, dynamic>{};

      if (data['active'] != true) {
        await deactivate(
          reason:
              'Your license has been deactivated by the administrator. Contact support to reactivate.',
        );
        return false;
      }

      // Check expiry
      final serverExpiry = parseExpiry(data['expiresAt']);
      if (serverExpiry != null && serverExpiry.isBefore(trustedNow)) {
        await deactivate(
          reason:
              'Your license expired on ${_formatDate(serverExpiry)}. Contact support to renew your license.',
        );
        return false;
      }

      // Check if this device is still registered
      final devices = _readDevices(data);
      final currentDeviceId = await deviceId;
      final currentDevice = _findDevice(devices, currentDeviceId);
      String? migrateFrom;
      if (currentDevice == null) {
        final legacy = await _legacyDeviceId();
        if (legacy != null &&
            legacy != currentDeviceId &&
            _findDevice(devices, legacy) != null) {
          migrateFrom = legacy;
        }
      }
      if (currentDevice == null && migrateFrom == null) {
        // Device was removed from Firestore — deactivate
        await deactivate(
          reason:
              'This device is no longer registered. The license may have been moved to another device. Contact support if this is unexpected.',
        );
        return false;
      }
      // Pull the admin's copy into the local cache.
      //
      // Enforcement above already ran against Firestore, but every screen
      // reads the cached values, and only `_saveActivation` ever writes them.
      // Without this, extending (or shortening) a license in Firestore — or
      // renaming the shop, or switching a plan — never reached the app: it
      // kept showing the expiry it was activated with, however often it was
      // restarted.
      final serverPlan = data['plan'] as String? ?? storedPlan;
      if (serverPlan != storedPlan) {
        await _box.put('license_plan', serverPlan);
      }

      final serverShop = data['shopName'] as String?;
      if (serverShop != null &&
          serverShop.isNotEmpty &&
          serverShop != shopName) {
        await _box.put('license_shopName', serverShop);
      }

      if (serverExpiry == null) {
        // No expiry on the server (a lifetime license). Drop any stale date
        // so the app stops counting down to it.
        if (expiresAt != null) {
          await _box.delete('license_expiresAt');
        }
      } else if (serverExpiry != expiresAt) {
        await _box.put('license_expiresAt', serverExpiry.toIso8601String());
      }

      // Stamp the successful check (server time when we have it) — this is
      // what keeps sales open for the next [offlineGraceDays].
      await _box.put(
        'license_lastVerified',
        (serverNow ?? DateTime.now()).toIso8601String(),
      );

      // Record this device's activity. Also migrates a legacy doc.
      await _touchDevice(
        key,
        currentDeviceId,
        serverNow ?? trustedNow,
        replaceId: migrateFrom,
      );

      // Screens showing the expiry read this inside an Obx, so a renewal
      // appears as soon as verification finishes.
      _notifyChanged();

      return true;
    } catch (e) {
      // No internet — trust the saved activation (with offline grace).
      // Logged so a failed sync is diagnosable: it is the difference between
      // "offline" and "the server said something we could not read".
      debugPrint('License verification failed, using saved copy: $e');
      return isActivated;
    }
  }
  // =================== Save / Deactivate ===================

  /// Save activation details locally.
  /// Also expires the free trial (paid plan supersedes trial) and removes
  /// the device from the trial_devices Firestore collection (they're now
  /// a paying customer, tracked in the license's `devices` list).
  static Future<void> _saveActivation({
    required String key,
    required String shopName,
    String plan = 'lifetime',
    DateTime? expiresAt,
    DateTime? verifiedAt,
  }) async {
    await _box.put('license_activated', true);
    await _box.put('license_key', key);
    await _box.put('license_shopName', shopName);
    await _box.put('license_plan', plan);
    await _box.put(
      'license_lastVerified',
      (verifiedAt ?? DateTime.now()).toIso8601String(),
    );
    if (expiresAt != null) {
      await _box.put('license_expiresAt', expiresAt.toIso8601String());
    } else {
      await _box.delete('license_expiresAt');
    }

    // ── Paid plan supersedes trial ──
    // Expire the local trial so isTrialActive returns false
    // (trial_startDate is kept so hasUsedTrial still works)
    await _box.put('trial_expired', true);

    // Remove this device from trial_devices Firestore
    // (it's now tracked in the license's `devices` list)
    await _removeTrialDeviceRecord();

    _notifyChanged();
  }

  /// Deactivate this device (local wipe).
  /// [reason] is saved so the activation screen can show why.
  static Future<void> deactivate({String reason = ''}) async {
    // Save reason BEFORE wiping other fields
    if (reason.isNotEmpty) {
      await _box.put('license_deactivationReason', reason);
    }

    // Try to unregister this device from Firestore
    await _unregisterDevice();

    await _box.delete('license_activated');
    await _box.delete('license_key');
    await _box.delete('license_shopName');
    await _box.delete('license_expiresAt');
    await _box.delete('license_plan');
    await _box.delete('license_lastVerified');
    await _box.delete('license_pin');
    await _box.delete('license_pinHash');
    await _box.delete('license_pinEnabled');
    // Keep trial_startDate so we know trial was used — don't delete it

    // Activating a license expires the local trial ("paid supersedes
    // trial"). If that license is now gone and the original window hasn't
    // fully elapsed, hand the unused days back instead of leaving the user
    // on a "trial has ended" screen — the trial never actually ran out.
    final trialStart = trialStartDate;
    if (trialStart != null &&
        trustedNow.difference(trialStart).inDays < trialDurationDays) {
      await _box.put('trial_expired', false);
    }

    _notifyChanged();
  }

  /// Remove this device from Firestore trial_devices collection.
  /// Called when a license is activated — the device is now tracked
  /// in the license's `devices` list, not under trial_devices.
  static Future<void> _removeTrialDeviceRecord() async {
    try {
      final currentDeviceId = await deviceId;
      await FirebaseFirestore.instance
          .collection('trial_devices')
          .doc(currentDeviceId)
          .delete();
      debugPrint(
        '✅ Removed device from trial_devices (upgraded to paid license)',
      );
    } catch (e) {
      debugPrint('⚠️ Failed to remove trial device record: $e');
    }
  }

  /// Remove this device from the license's `devices` list.
  static Future<void> _unregisterDevice() async {
    try {
      final key = _box.get('license_key') as String? ?? '';
      if (key.isEmpty) return;
      await removeDevice(key, await deviceId);
    } catch (e) {
      debugPrint('⚠️ Failed to unregister device: $e');
    }
  }

  /// Read a license's registered devices, normalizing both the current shape
  /// (a `devices` array of objects) and the legacy shape (a `registeredDevices`
  /// array of strings plus a `deviceLastUsed` map) into a single list.
  ///
  /// This is what keeps pre-migration licenses working: the app reads an old
  /// doc fine, and the next time that doc is written it is stored in the clean
  /// `devices` shape (see `_devicesUpdateFields`), so legacy data migrates
  /// itself on use.
  static List<_Device> _readDevices(Map<String, dynamic> data) {
    final devices = <_Device>[];
    final seen = <String>{};

    final current = data['devices'];
    if (current is List) {
      for (final entry in current) {
        if (entry is! Map) continue;
        final id = entry['id'] as String? ?? '';
        if (id.isEmpty || !seen.add(id)) continue;
        devices.add(
          _Device(
            id: id,
            addedAt: _asDate(entry['addedAt']),
            lastUsed: _asDate(entry['lastUsed']),
            label: entry['label'] as String?,
          ),
        );
      }
    } else if (data['registeredDevices'] is List) {
      // Legacy docs that haven't been migrated yet: a `registeredDevices`
      // array of strings plus a `deviceLastUsed` map.
      final lastUsed = data['deviceLastUsed'];
      for (final entry in data['registeredDevices'] as List) {
        if (entry is! String || entry.isEmpty || !seen.add(entry)) continue;
        devices.add(
          _Device(
            id: entry,
            lastUsed: (lastUsed is Map && lastUsed[entry] is Timestamp)
                ? (lastUsed[entry] as Timestamp).toDate()
                : null,
          ),
        );
      }
    }

    return devices;
  }

  static DateTime? _asDate(Object? value) {
    return value is Timestamp ? value.toDate() : null;
  }

  static _Device? _findDevice(List<_Device> devices, String id) {
    for (final device in devices) {
      if (device.id == id) return device;
    }
    return null;
  }

  /// Firestore update fields for a license's device list: the clean
  /// `devices` array, plus deletion of the legacy `registeredDevices` /
  /// `deviceLastUsed` fields so a doc is fully migrated in a single write.
  /// Deleting a field that is already absent is a no-op, so this is safe on
  /// every write and removes a device's data atomically with the device.
  static Map<String, dynamic> _devicesUpdateFields(List<_Device> devices) {
    return {
      'devices': devices.map((device) => device.toFirestore()).toList(),
      'registeredDevices': FieldValue.delete(),
      'deviceLastUsed': FieldValue.delete(),
    };
  }

  // =================== Plan Helpers ===================

  /// Human-readable plan name.
  static String get planDisplayName {
    switch (plan) {
      case 'trial':
        return 'Free Trial';
      case 'monthly':
        return 'Monthly';
      case '6month':
        return '6 Months';
      case 'yearly':
        return 'Yearly';
      case 'lifetime':
        return 'Lifetime';
      case 'free':
      default:
        return 'Free';
    }
  }

  /// Plan display name with emoji.
  static String get planDisplayWithEmoji {
    switch (plan) {
      case 'trial':
        return '🎁  Free Trial';
      case 'monthly':
        return '📅  Monthly';
      case '6month':
        return '🗓️  6 Months';
      case 'yearly':
        return '🗓️  Yearly';
      case 'lifetime':
        return '♾️  Lifetime';
      case 'free':
      default:
        return '🎁  Free';
    }
  }

  /// Check if the plan is a paid plan (not free/trial).
  static bool get isPaidPlan {
    final p = storedPlan;
    return p == 'monthly' || p == '6month' || p == 'yearly' || p == 'lifetime';
  }

  // =================== Formatting ===================

  /// Reads a license's `expiresAt` field from a Firestore document.
  ///
  /// The admin panel writes a real `Timestamp`, but a date typed into the
  /// Firebase console by hand can arrive as an ISO string. Reading it through
  /// one place means either shape works, and — this is the point — a cast
  /// failure can no longer abort a whole verification and leave the app
  /// quietly showing the dates it was activated with.
  ///
  /// Returns null for "no expiry" (a lifetime license) and for anything
  /// unreadable, which is treated the same way.
  static DateTime? parseExpiry(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  static String _formatDate(DateTime date) {
    return '${date.day} ${_monthName(date.month)} ${date.year}';
  }

  static String _monthName(int month) {
    const names = [
      '',
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return names[month];
  }
}

/// A single registered device on a license, in its stored (Firestore) form.
///
/// Replaces the old pair of a `registeredDevices` string array and a
/// `deviceLastUsed` map: each device now carries its own `addedAt` /
/// `lastUsed` / `label`, so removing a device removes all of its data in one
/// step and the two pieces of information can never drift out of sync.
class _Device {
  _Device({required this.id, this.addedAt, this.lastUsed, this.label});

  final String id;
  DateTime? addedAt;
  DateTime? lastUsed;
  String? label;

  /// Serialize to the `devices` array shape used in a Firestore update.
  Map<String, dynamic> toFirestore() {
    return {
      'id': id,
      if (addedAt != null) 'addedAt': Timestamp.fromDate(addedAt!),
      if (lastUsed != null) 'lastUsed': Timestamp.fromDate(lastUsed!),
      if (label != null && label!.isNotEmpty) 'label': label,
    };
  }
}

/// Result of a license validation attempt.
class LicenseResult {
  final bool success;
  final String message;
  final String? shopName;
  final String? plan;
  final DateTime? expiresAt;

  /// The key is valid but already on as many devices as it allows. The
  /// activation screen offers to remove one.
  final bool deviceLimitReached;
  final int? maxDevices;

  LicenseResult({
    required this.success,
    required this.message,
    this.shopName,
    this.plan,
    this.expiresAt,
    this.deviceLimitReached = false,
    this.maxDevices,
  });
}

/// A phone registered on a license, as shown to the owner.
class LicenseDevice {
  const LicenseDevice({
    required this.id,
    required this.name,
    this.addedAt,
    this.lastUsed,
    this.isThisPhone = false,
  });

  final String id;
  final String name;
  final DateTime? addedAt;
  final DateTime? lastUsed;
  final bool isThisPhone;

  /// Best guess at a name for devices registered before labels were saved.
  /// Android ids end in `_<brand>_<model>`.
  static String nameFromId(String id) {
    if (id.startsWith('android_')) {
      final parts = id.split('_');
      if (parts.length >= 4) return parts.sublist(2).join(' ');
      return 'Android phone';
    }
    if (id.startsWith('ios_')) return 'iPhone or iPad';
    if (id.startsWith('web_')) return 'Web browser';
    if (id.startsWith('macos_')) return 'Mac';
    if (id.startsWith('windows_')) return id.substring(8);
    if (id.startsWith('linux_')) return 'Linux computer';
    return 'Device';
  }
}

/// The devices on a license and how many it allows.
class LicenseDevices {
  const LicenseDevices({required this.devices, required this.maxDevices});

  final List<LicenseDevice> devices;
  final int maxDevices;
}
