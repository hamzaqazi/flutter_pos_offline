import 'dart:math' as math;

import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// "Back up now" button that shows the backup happening, the same way the
/// onboarding preview does:
///
///   idle → spinning ring "Backing up…" → ring closes → button turns light
///   green with a cloud-check "Backed up to Google Drive" → back to idle.
///
/// [onBackup] does the work and returns whether it succeeded. On failure
/// the button returns to idle and a message explains what went wrong.
/// With "reduce motion" on, the states change without animating.
class DriveBackupButton extends StatefulWidget {
  const DriveBackupButton({
    super.key,
    required this.onBackup,
    this.onFinished,
    this.label = 'Back up now',
    this.doneLabel = 'Backed up to Google Drive',
    this.doneIcon = Icons.cloud_done_rounded,
    this.failTitle = "Backup didn't upload",
    this.failMessage = 'Check your internet connection and try again.',
  });

  final Future<bool> Function() onBackup;

  /// Called once a backup has succeeded (e.g. to refresh a "last backup"
  /// line or a list).
  final VoidCallback? onFinished;

  final String label;

  /// Shown, with [doneIcon], once the backup has succeeded.
  final String doneLabel;
  final IconData doneIcon;

  /// Snackbar shown when [onBackup] returns false.
  final String failTitle;
  final String failMessage;

  @override
  State<DriveBackupButton> createState() => _DriveBackupButtonState();
}

enum _Phase { idle, working, finishing, done }

class _DriveBackupButtonState extends State<DriveBackupButton>
    with TickerProviderStateMixin {
  late final _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final _finish = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  _Phase _phase = _Phase.idle;

  bool get _reduceMotion => MediaQuery.of(context).disableAnimations;

  @override
  void dispose() {
    _spin.dispose();
    _finish.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    if (_phase != _Phase.idle) return;
    HapticFeedback.selectionClick();
    setState(() => _phase = _Phase.working);
    if (!_reduceMotion) _spin.repeat();

    final ok = await widget.onBackup();
    if (!mounted) return;

    if (!ok) {
      _spin.stop();
      setState(() => _phase = _Phase.idle);
      Get.snackbar(
        widget.failTitle,
        widget.failMessage,
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.snackBar,
        colorText: Colors.white,
      );
      return;
    }

    setState(() => _phase = _Phase.finishing);
    if (_reduceMotion) {
      _finish.value = 1;
    } else {
      await _finish.forward(from: 0);
    }
    if (!mounted) return;
    _spin.stop();
    HapticFeedback.lightImpact();
    setState(() => _phase = _Phase.done);
    widget.onFinished?.call();

    await Future.delayed(const Duration(milliseconds: 2200));
    if (!mounted) return;
    setState(() => _phase = _Phase.idle);
    _finish.value = 0;
  }

  /// Progress of [t] through [a]–[b], eased and clamped.
  static double _iv(double t, double a, double b, [Curve c = Curves.easeOut]) {
    if (t <= a) return 0;
    if (t >= b) return 1;
    return c.transform((t - a) / (b - a));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return AnimatedBuilder(
      animation: Listenable.merge([_spin, _finish]),
      builder: (context, _) {
        final f = _phase == _Phase.done ? 1.0 : _finish.value;
        final closing = _iv(f, 0, 0.35); // ring closes to a full circle
        final morph = _iv(f, 0.35, 0.55, Curves.easeInOut); // colours change
        final pop = _iv(f, 0.45, 0.85); // check pops in
        // Label and icon switch at the middle of the colour change.
        final succeeded = f >= 0.45;
        final busy = _phase == _Phase.working || _phase == _Phase.finishing;

        final bg = Color.lerp(cs.primary, AppColors.successLight, morph)!;
        final fg = Color.lerp(cs.onPrimary, AppColors.success, morph)!;

        final String text;
        if (succeeded) {
          text = widget.doneLabel;
        } else if (busy) {
          text = 'Backing up…';
        } else {
          text = widget.label;
        }

        final Widget icon;
        if (succeeded) {
          final s = Curves.easeOutBack.transform(pop);
          icon = Opacity(
            opacity: pop,
            child: Transform.scale(
              scale: 0.5 + 0.5 * s,
              child: Icon(widget.doneIcon, size: 22, color: fg),
            ),
          );
        } else if (busy) {
          icon = Transform.rotate(
            angle: _spin.value * 2 * math.pi,
            child: CircularProgressIndicator(
              value: _reduceMotion ? null : 0.25 + 0.75 * closing,
              strokeWidth: 2.4,
              strokeCap: StrokeCap.round,
              color: fg,
              backgroundColor: fg.withValues(alpha: 0.25),
            ),
          );
        } else {
          icon = Icon(Icons.cloud_upload_outlined, size: 20, color: fg);
        }

        return Semantics(
          button: true,
          enabled: _phase == _Phase.idle,
          liveRegion: true,
          label: text,
          child: ExcludeSemantics(
            child: Material(
              color: bg,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _phase == _Phase.idle ? _run : null,
                child: SizedBox(
                  height: 50,
                  width: double.infinity,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: Center(child: icon),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Flexible(
                        // Fade-through: the old label is gone before the new
                        // one appears, so the two never overlap.
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 260),
                          switchInCurve: const Interval(0.5, 1),
                          switchOutCurve: const Interval(0.5, 1),
                          child: Text(
                            text,
                            key: ValueKey(text),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: fg,
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
