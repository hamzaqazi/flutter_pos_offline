import 'package:ad_shop_pos/app/theme/app_accent.dart';
import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Opens the custom color picker. Resolves to the picked color (as chosen,
/// before any readability adjustment) or null if cancelled.
Future<Color?> showCustomColorPicker(
  BuildContext context, {
  required Color initial,
}) {
  return showModalBottomSheet<Color>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => _CustomColorPicker(initial: initial),
  );
}

class _CustomColorPicker extends StatefulWidget {
  const _CustomColorPicker({required this.initial});

  final Color initial;

  @override
  State<_CustomColorPicker> createState() => _CustomColorPickerState();
}

class _CustomColorPickerState extends State<_CustomColorPicker> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initial);
  late final _hex = TextEditingController(text: _hexOf(widget.initial));
  bool _editingHex = false;

  static String _hexOf(Color c) =>
      (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _set(HSVColor hsv) {
    setState(() {
      _hsv = hsv;
      if (!_editingHex) _hex.text = _hexOf(hsv.toColor());
    });
  }

  void _onHexChanged(String v) {
    final clean = v.replaceAll('#', '').trim();
    if (clean.length != 6) return;
    final n = int.tryParse(clean, radix: 16);
    if (n == null) return;
    _editingHex = true;
    _set(HSVColor.fromColor(Color(0xFF000000 | n)));
    _editingHex = false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final picked = _hsv.toColor();
    final usable = AppAccent.readableOnWhiteText(picked);
    final adjusted = usable.toARGB32() != picked.toARGB32();

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Custom color',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          // Saturation (x) × brightness (y) for the current hue.
          AspectRatio(
            aspectRatio: 1.6,
            child: _SatValBox(hsv: _hsv, onChanged: _set),
          ),
          const SizedBox(height: AppSpacing.lg),
          _HueSlider(hue: _hsv.hue, onChanged: (h) => _set(_hsv.withHue(h))),
          const SizedBox(height: AppSpacing.lg),

          // Hex code + live result.
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _hex,
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F]')),
                    LengthLimitingTextInputFormatter(6),
                  ],
                  onChanged: _onHexChanged,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontFeatures: AppText.tabular,
                    letterSpacing: 1,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Hex code',
                    prefixText: '#',
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              FilledButton(
                onPressed: () {},
                style: FilledButton.styleFrom(
                  backgroundColor: usable,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Charge'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 36,
            child: Text(
              adjusted
                  ? 'Darkened slightly so button text stays readable. The '
                        'preview shows how it will look.'
                  : 'Button text is readable on this color.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(picked),
                  style: FilledButton.styleFrom(
                    backgroundColor: usable,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Use this color'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 2D picker: horizontal = saturation, vertical = brightness.
class _SatValBox extends StatelessWidget {
  const _SatValBox({required this.hsv, required this.onChanged});

  final HSVColor hsv;
  final ValueChanged<HSVColor> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        void update(Offset p) {
          final s = (p.dx / c.maxWidth).clamp(0.0, 1.0);
          final v = 1 - (p.dy / c.maxHeight).clamp(0.0, 1.0);
          onChanged(hsv.withSaturation(s).withValue(v));
        }

        final thumb = Offset(
          hsv.saturation * c.maxWidth,
          (1 - hsv.value) * c.maxHeight,
        );

        return GestureDetector(
          onPanDown: (d) => update(d.localPosition),
          onPanUpdate: (d) => update(d.localPosition),
          // Gradients are clipped to the rounded box; the thumb sits on
          // top unclipped so it stays whole at the edges and corners.
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.white,
                                HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor(),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Colors.black],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: thumb.dx - 12,
                top: thumb.dy - 12,
                child: _Thumb(color: hsv.toColor()),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Rainbow track for picking the hue (0–360).
class _HueSlider extends StatelessWidget {
  const _HueSlider({required this.hue, required this.onChanged});

  final double hue;
  final ValueChanged<double> onChanged;

  static final _colors = [
    for (var h = 0; h <= 360; h += 30)
      HSVColor.fromAHSV(1, h.toDouble(), 1, 1).toColor(),
  ];

  @override
  Widget build(BuildContext context) {
    return Semantics(
      slider: true,
      label: 'Hue',
      value: '${hue.round()}°',
      child: LayoutBuilder(
        builder: (context, c) {
          const thumb = 24.0;
          final track = c.maxWidth - thumb;
          void update(Offset p) =>
              onChanged(((p.dx - thumb / 2) / track).clamp(0.0, 1.0) * 360);

          return GestureDetector(
            onPanDown: (d) => update(d.localPosition),
            onPanUpdate: (d) => update(d.localPosition),
            child: SizedBox(
              height: 32,
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: thumb / 2),
                    child: Container(
                      height: 14,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(7),
                        gradient: LinearGradient(colors: _colors),
                      ),
                    ),
                  ),
                  Positioned(
                    left: hue / 360 * track,
                    child: _Thumb(
                      color: HSVColor.fromAHSV(1, hue, 1, 1).toColor(),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
    );
  }
}
