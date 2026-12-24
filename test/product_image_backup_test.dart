import 'dart:convert';
import 'dart:io';

import 'package:ad_shop_pos/data/services/product_image_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory docs;
  late Directory images;

  setUp(() async {
    docs = await Directory.systemTemp.createTemp('img_backup_test');
    images = Directory('${docs.path}/product_images')..createSync();
    ProductImageService.docsPathForTest = docs.path;
  });

  tearDown(() async {
    ProductImageService.docsPathForTest = null;
    await docs.delete(recursive: true);
  });

  test('photos and logo survive a backup and restore', () async {
    File('${images.path}/prod_1.jpg').writeAsBytesSync([1, 2, 3]);
    File('${images.path}/logo_2.png').writeAsBytesSync([9, 8]);

    final encoded = await ProductImageService.encodeForBackup([
      'prod_1.jpg',
      // A legacy full path from another phone: only the name is used.
      '/var/mobile/old/Documents/product_images/logo_2.png',
      'missing.jpg',
      null,
    ]);
    expect(encoded.keys, unorderedEquals(['prod_1.jpg', 'logo_2.png']));

    // New phone: the folder is empty.
    images.deleteSync(recursive: true);
    final backup = jsonDecode(jsonEncode({'images': encoded}));
    await ProductImageService.restoreFromBackup(backup['images']);

    expect(File('${images.path}/prod_1.jpg').readAsBytesSync(), [1, 2, 3]);
    expect(File('${images.path}/logo_2.png').readAsBytesSync(), [9, 8]);
    expect(ProductImageService.resolve('prod_1.jpg'),
        '${images.path}/prod_1.jpg');
  });

  test('a tampered backup cannot write outside the images folder', () async {
    final data = base64Encode([7]);
    await ProductImageService.restoreFromBackup({
      '../escape.jpg': data,
      'sub/dir.jpg': data,
      '..': data,
      'ok_1.jpg': data,
      'bad.jpg': 42, // not base64 text
    });
    expect(File('${docs.path}/escape.jpg').existsSync(), isFalse);
    expect(images.listSync().map((f) => f.uri.pathSegments.last),
        ['ok_1.jpg']);
  });

  test('restoring ignores a missing or malformed images section', () async {
    await ProductImageService.restoreFromBackup(null);
    await ProductImageService.restoreFromBackup('nope');
    expect(images.listSync(), isEmpty);
  });
}
