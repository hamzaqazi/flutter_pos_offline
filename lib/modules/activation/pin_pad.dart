import 'dart:async';
import 'dart:math' as math;

import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/data/services/license_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shared PIN entry pieces used by the setup and unlock screens, so both
/// look and behave the same: four plain dots and a round-key number pad.

/// Row of PIN dots. Call [PinDotsState.shake] (via a GlobalKey) to give
/// wrong-entry feedback.
class PinDots extends StatefulWidget {
  const PinDots({
    super.key,
    required this.filled,
    this.length = 4,
    this.error = false,
  });

  final int filled;
  final int length;
  final bool error;

  @override
  State<PinDots> createState() => PinDotsState();
}

class PinDotsState extends State<PinDots> with SingleTickerProviderStateMixin {
  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
  );

  void shake() {
    HapticFeedback.heavyImpact();
    _shake.forward(from: 0);
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final active = widget.error ? AppColors.danger : cs.onSurface;

    return AnimatedBuilder(
      animation: _shake,
      builder: (context, child) {
        // Damped side-to-side wobble.
        final t = _shake.value;
        final dx = math.sin(t * math.pi * 6) * 10 * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(widget.length, (i) {
          final filled = i < widget.filled;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 14,
            height: 14,
            margin: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: filled ? active : Colors.transparent,
              border: Border.all(
                color: filled
                    ? active
                    : (widget.error ? AppColors.danger : cs.outline),
                width: 1.5,
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// 3×4 number pad with round keys and a delete key.
class PinPad extends StatelessWidget {
  const PinPad({super.key, required this.onDigit, required this.onDelete});

  final ValueChanged<String> onDigit;
  final VoidCallback onDelete;

  static const double _key = 76;

  @override
  Widget build(BuildContext context) {
    Widget row(List<Widget> keys) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: keys,
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          row(['1', '2', '3'].map(_digit).toList()),
          row(['4', '5', '6'].map(_digit).toList()),
          row(['7', '8', '9'].map(_digit).toList()),
          row([
            const SizedBox(width: _key, height: _key),
            _digit('0'),
            _DeleteKey(onTap: onDelete),
          ]),
        ],
      ),
    );
  }

  Widget _digit(String d) => _DigitKey(digit: d, onTap: () => onDigit(d));
}

class _DigitKey extends StatelessWidget {
  const _DigitKey({required this.digit, required this.onTap});

  final String digit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: PinPad._key,
      height: PinPad._key,
      child: Material(
        color: AppColors.card,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Center(
            child: Text(
              digit,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w400,
                fontFeatures: AppText.tabular,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DeleteKey extends StatelessWidget {
  const _DeleteKey({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: PinPad._key,
      height: PinPad._key,
      child: Semantics(
        button: true,
        label: 'Delete',
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Icon(
            Icons.backspace_outlined,
            size: 24,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// Wrong-PIN lockout handling shared by the unlock and verify screens.
/// Counters live in [LicenseService] so they persist across restarts.
mixin PinLockoutMixin<T extends StatefulWidget> on State<T> {
  Timer? _lockTicker;
  String? pinError;

  bool get pinLocked => LicenseService.pinLockRemaining > Duration.zero;

  String get pinLockMessage =>
      'Too many tries. Try again in '
      '${LicenseService.formatPinWait(LicenseService.pinLockRemaining)}.';

  @override
  void initState() {
    super.initState();
    if (pinLocked) _startLockTicker();
  }

  @override
  void dispose() {
    _lockTicker?.cancel();
    super.dispose();
  }

  void _startLockTicker() {
    _lockTicker?.cancel();
    _lockTicker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (!pinLocked) {
        t.cancel();
        setState(() => pinError = null);
      } else {
        setState(() {});
      }
    });
  }

  /// Call after a wrong PIN. Sets [pinError] or starts the lockout.
  Future<void> onWrongPin() async {
    final left = await LicenseService.registerPinFailure();
    if (!mounted) return;
    setState(() {
      if (left == 0) {
        pinError = null;
        _startLockTicker();
      } else if (left <= 2) {
        pinError = 'Wrong PIN. $left ${left == 1 ? 'try' : 'tries'} left.';
      } else {
        pinError = 'Wrong PIN. Try again.';
      }
    });
  }
}
