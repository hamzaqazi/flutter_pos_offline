import 'dart:async';
import 'dart:io' show Platform;

import 'package:ad_shop_pos/app/utils/launcher.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// How badly this install needs an update.
enum UpdateLevel {
  /// Up to date, or nothing known yet.
  none,

  /// A newer version is out; the app keeps working.
  available,

  /// This build is below the minimum: the app asks to update before use.
  required,
}

/// One platform's release, as the admin page writes it to Firestore
/// (`app_config/update`, under `android` or `ios`).
class PlatformRelease {
  /// Build number of the newest version in the store.
  final int latestBuild;

  /// Builds below this must update before the app can be used. 0 = none.
  final int minBuild;

  /// Version name shown to the user, e.g. "1.0.1". Optional.
  final String version;

  /// Store page. Empty = the default Play Store page (Android) or no link.
  final String storeUrl;

  const PlatformRelease({
    this.latestBuild = 0,
    this.minBuild = 0,
    this.version = '',
    this.storeUrl = '',
  });

  factory PlatformRelease.fromMap(Object? raw) {
    if (raw is! Map) return const PlatformRelease();
    int n(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
    return PlatformRelease(
      latestBuild: n(raw['latestBuild']),
      minBuild: n(raw['minBuild']),
      version: (raw['version'] ?? '').toString().trim(),
      storeUrl: (raw['storeUrl'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toMap() => {
    'latestBuild': latestBuild,
    'minBuild': minBuild,
    'version': version,
    'storeUrl': storeUrl,
  };

  /// What this release means for an install running [currentBuild].
  /// [storeHasUpdate] is Google Play's own answer, when it gave one.
  UpdateLevel levelFor(int currentBuild, {bool storeHasUpdate = false}) {
    if (currentBuild <= 0) return UpdateLevel.none;
    if (minBuild > currentBuild) return UpdateLevel.required;
    if (latestBuild > currentBuild || storeHasUpdate) {
      return UpdateLevel.available;
    }
    return UpdateLevel.none;
  }
}

/// Tells the shop when a new version is out, and updates the app.
///
/// Two sources, checked together:
/// - **Firestore** `app_config/update`, set from the admin page: the latest
///   and minimum build per platform and a short "what's new" note. This is
///   what can force an update after a bad release, and the only source on
///   iPhone.
/// - **Google Play in-app updates** on Android: Play's own "update
///   available" answer and its download-and-restart flow.
///
/// Offline the app never blocks: a forced update needs a fresh answer from
/// the server, so a shop without internet keeps selling. The last answer is
/// kept only to show the "update available" row.
class AppUpdateService {
  AppUpdateService._();

  static const _cacheKey = 'app_update_config';
  static const _checkEvery = Duration(hours: 6);

  /// Rebuilds the home row, the Settings row and the update screen.
  static final Rx<UpdateLevel> level = UpdateLevel.none.obs;

  /// Android: a flexible update finished downloading and waits for a
  /// restart.
  static final RxBool downloaded = false.obs;

  /// Android: a flexible update is downloading.
  static final RxBool downloading = false.obs;

  static PlatformRelease release = const PlatformRelease();
  static String message = '';
  static int currentBuild = 0;
  static String currentVersion = '';

  static AppUpdateInfo? _playInfo;
  static DateTime? _lastCheck;
  static Future<void>? _running;
  static StreamSubscription<InstallStatus>? _installSub;
  static _ResumeObserver? _observer;

  static bool get _isAndroid => !kIsWeb && Platform.isAndroid;
  static bool get _isIOS => !kIsWeb && Platform.isIOS;

  /// Newest version name, when the admin gave one.
  static String get latestVersion => release.version;

  /// Starts checking now and whenever the app comes back to the front.
  static void attach() {
    if (_observer == null) {
      _observer = _ResumeObserver();
      WidgetsBinding.instance.addObserver(_observer!);
    }
    _loadCached();
    unawaited(check());
  }

  /// Checks the server (and Google Play on Android). At most every few
  /// hours unless [force]; never throws.
  static Future<void> check({bool force = false}) {
    if (!force &&
        _lastCheck != null &&
        DateTime.now().difference(_lastCheck!) < _checkEvery) {
      return Future.value();
    }
    return _running ??= _check().whenComplete(() => _running = null);
  }

  static Future<void> _check() async {
    try {
      if (currentBuild == 0) {
        final info = await PackageInfo.fromPlatform();
        currentBuild = int.tryParse(info.buildNumber) ?? 0;
        currentVersion = info.version;
      }
    } catch (_) {
      return;
    }

    var fresh = false;
    try {
      final snap = await FirebaseFirestore.instance
          .collection('app_config')
          .doc('update')
          .get()
          .timeout(const Duration(seconds: 10));
      final data = snap.data() ?? const <String, dynamic>{};
      _apply(data);
      fresh = true;
      _lastCheck = DateTime.now();
      await _box?.put(_cacheKey, {
        'release': release.toMap(),
        'message': message,
      });
    } catch (e) {
      debugPrint('Update check: server not reached ($e)');
    }

    var storeHasUpdate = false;
    if (_isAndroid) {
      try {
        final info = await InAppUpdate.checkForUpdate().timeout(
          const Duration(seconds: 10),
        );
        _playInfo = info;
        storeHasUpdate =
            info.updateAvailability == UpdateAvailability.updateAvailable ||
            info.updateAvailability ==
                UpdateAvailability.developerTriggeredUpdateInProgress;
        if (info.installStatus == InstallStatus.downloaded) {
          downloaded.value = true;
        }
      } catch (_) {
        // Not installed from Google Play (debug, sideloaded) or offline.
        _playInfo = null;
      }
    }

    var next = release.levelFor(currentBuild, storeHasUpdate: storeHasUpdate);
    // Only a fresh answer may block the app (see class docs).
    if (next == UpdateLevel.required && !fresh) next = UpdateLevel.available;
    // The iPhone needs a store link to do anything about it.
    if (_isIOS && next != UpdateLevel.none && _storeUri == null) {
      next = UpdateLevel.none;
    }
    level.value = next;
  }

  static void _apply(Map<String, dynamic> data) {
    release = PlatformRelease.fromMap(_isIOS ? data['ios'] : data['android']);
    message = (data['message'] ?? '').toString().trim();
  }

  static Box? get _box =>
      Hive.isBoxOpen('settings') ? Hive.box('settings') : null;

  static void _loadCached() {
    final raw = _box?.get(_cacheKey);
    if (raw is! Map) return;
    release = PlatformRelease.fromMap(raw['release']);
    message = (raw['message'] ?? '').toString();
  }

  static Uri? get _storeUri {
    if (release.storeUrl.isNotEmpty) return Uri.tryParse(release.storeUrl);
    if (_isAndroid) {
      return Uri.parse(
        'https://play.google.com/store/apps/details?id=com.codynest.pos',
      );
    }
    return null;
  }

  /// Starts the update: Google Play's own flow on Android when it offers
  /// one, otherwise the store page.
  static Future<void> startUpdate() async {
    final info = _playInfo;
    final playReady =
        info != null &&
        info.updateAvailability == UpdateAvailability.updateAvailable;
    if (_isAndroid && playReady) {
      try {
        if (level.value == UpdateLevel.required &&
            info.immediateUpdateAllowed) {
          await InAppUpdate.performImmediateUpdate();
          return;
        }
        if (info.flexibleUpdateAllowed) {
          _listenForInstall();
          downloading.value = true;
          final r = await InAppUpdate.startFlexibleUpdate();
          if (r != AppUpdateResult.success) downloading.value = false;
          return;
        }
      } catch (e) {
        downloading.value = false;
        debugPrint('In-app update failed: $e');
      }
    }
    final uri = _storeUri;
    if (uri != null) {
      await Launcher.launch(uri, mode: LaunchMode.externalApplication);
    }
  }

  static void _listenForInstall() {
    _installSub ??= InAppUpdate.installUpdateListener.listen((s) {
      if (s == InstallStatus.downloaded) {
        downloading.value = false;
        downloaded.value = true;
      } else if (s == InstallStatus.failed || s == InstallStatus.canceled) {
        downloading.value = false;
      }
    });
  }

  /// Android: restarts into the downloaded update.
  static Future<void> installDownloaded() async {
    try {
      await InAppUpdate.completeFlexibleUpdate();
    } catch (e) {
      debugPrint('Finishing the update failed: $e');
    }
  }
}

class _ResumeObserver with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(AppUpdateService.check());
  }
}
