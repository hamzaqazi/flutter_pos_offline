import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

/// Handles picking, storing, resolving and backing up product photos and
/// the shop logo.
///
/// Images live in the app's documents directory (`product_images/`).
/// Only the **file name** is saved in Hive, never the full path: iOS moves
/// the app's container on every update, and a backup restored on another
/// phone has a different documents directory, so a saved absolute path
/// breaks in both cases. [resolve] rebuilds the full path at runtime.
/// Older records that still hold a full path keep working, because only
/// the file name part is used.
class ProductImageService {
  static const _folder = 'product_images';

  /// Documents directory, cached by [init] so widgets can resolve paths
  /// synchronously while building.
  static String? _docsPath;

  /// Call once at startup, before any image is shown.
  static Future<void> init() async {
    if (kIsWeb) return;
    try {
      _docsPath = (await getApplicationDocumentsDirectory()).path;
    } catch (e) {
      debugPrint('⚠️ Image storage unavailable: $e');
    }
  }

  /// Lets tests point storage at a temporary folder.
  @visibleForTesting
  static set docsPathForTest(String? path) => _docsPath = path;

  static String? get _dirPath =>
      _docsPath == null ? null : '$_docsPath/$_folder';

  static String _baseName(String path) =>
      path.split(RegExp(r'[/\\]')).last;

  /// Full path for a stored image reference (a file name, or a legacy full
  /// path). Returns null when nothing is stored.
  static String? resolve(String? stored) {
    if (stored == null || stored.isEmpty) return null;
    final dir = _dirPath;
    if (dir == null) return stored;
    final inDir = '$dir/${_baseName(stored)}';
    if (File(inDir).existsSync()) return inDir;
    // A legacy path outside our folder (e.g. a logo picked before this
    // fix, still sitting in the picker cache) — use it while it lasts.
    return stored;
  }

  /// The stored image as a file, or null when it is missing on disk.
  static File? fileFor(String? stored) {
    final path = resolve(stored);
    if (path == null) return null;
    final file = File(path);
    return file.existsSync() ? file : null;
  }

  /// Pick an image from [source] (camera or gallery), downscale it, copy it
  /// into permanent app storage, and return the saved **file name**.
  /// Returns null if the user cancelled.
  static Future<String?> pickAndSave(ImageSource source) async {
    // The app manifest declares CAMERA (for the barcode scanner), so
    // image_picker requires the permission to be granted before using
    // the camera source.
    if (source == ImageSource.camera) {
      final status = await Permission.camera.request();
      if (!status.isGranted) return null;
    }

    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 80,
    );
    if (picked == null) return null;
    return _keep(picked, prefix: 'prod');
  }

  /// Pick a shop logo from the gallery and keep it in permanent storage.
  /// Returns the saved file name, or null if cancelled.
  static Future<String?> pickLogo() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 600,
      maxHeight: 600,
      imageQuality: 85,
    );
    if (picked == null) return null;
    return _keep(picked, prefix: 'logo');
  }

  /// Copies a picked file out of the picker's temp cache (which the OS may
  /// clear at any time) into our folder.
  static Future<String?> _keep(XFile picked, {required String prefix}) async {
    final dir = _dirPath;
    if (dir == null) return null;
    await Directory(dir).create(recursive: true);
    final name = _baseName(picked.path);
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : 'jpg';
    final fileName = '${prefix}_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await File(picked.path).copy('$dir/$fileName');
    return fileName;
  }

  /// Delete a stored image (safe to call with null/missing references).
  static Future<void> deleteImage(String? stored) async {
    try {
      await fileFor(stored)?.delete();
    } catch (_) {
      // Ignore — worst case an orphan file stays on disk.
    }
  }

  // ── Backups ──

  /// Only plain file names are written on restore, so a crafted backup
  /// can't write outside the images folder.
  static final _safeName = RegExp(r'^[A-Za-z0-9_\-]+\.[A-Za-z0-9]{1,5}$');

  /// The images in [refs] as `{fileName: base64}`, for a backup file.
  /// Missing files are skipped.
  static Future<Map<String, String>> encodeForBackup(
    Iterable<String?> refs,
  ) async {
    final out = <String, String>{};
    for (final ref in refs) {
      final file = fileFor(ref);
      if (file == null) continue;
      final name = _baseName(file.path);
      if (!_safeName.hasMatch(name) || out.containsKey(name)) continue;
      try {
        out[name] = base64Encode(await file.readAsBytes());
      } catch (e) {
        debugPrint('⚠️ Skipped image $name in backup: $e');
      }
    }
    return out;
  }

  /// Writes the images from a backup's `images` map back to disk.
  static Future<void> restoreFromBackup(Object? images) async {
    final dir = _dirPath;
    if (dir == null || images is! Map) return;
    await Directory(dir).create(recursive: true);
    for (final entry in images.entries) {
      final name = entry.key;
      final data = entry.value;
      if (name is! String || data is! String || !_safeName.hasMatch(name)) {
        continue;
      }
      try {
        await File('$dir/$name').writeAsBytes(base64Decode(data));
      } catch (e) {
        debugPrint('⚠️ Could not restore image $name: $e');
      }
    }
  }
}
