import 'dart:ui' show Rect;

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';

/// Where the iOS share sheet is anchored.
///
/// iOS 26 presents the share sheet as a popover on iPhone too, and without
/// an anchor it silently shows nothing. Pass [context] to anchor to the
/// tapped widget; otherwise it anchors to the bottom centre of the screen.
Rect shareOrigin([BuildContext? context]) {
  final box = context?.findRenderObject();
  if (box is RenderBox && box.hasSize && box.attached) {
    return box.localToGlobal(Offset.zero) & box.size;
  }
  final size = Get.size;
  if (size.isEmpty) return const Rect.fromLTWH(0, 0, 1, 1);
  return Rect.fromLTWH(size.width / 2 - 1, size.height - 120, 2, 2);
}

/// Opens the system share sheet for [files]. Works on iOS 26 and iPad.
Future<ShareResult> shareFiles(
  List<XFile> files, {
  String? subject,
  String? text,
  BuildContext? context,
}) {
  return Share.shareXFiles(
    files,
    subject: subject,
    text: text,
    sharePositionOrigin: shareOrigin(context),
  );
}
