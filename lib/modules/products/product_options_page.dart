import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/data/models/product_option.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Edits a product's sizes and add-ons. Returns the groups on Save, null on
/// back.
class ProductOptionsPage extends StatefulWidget {
  const ProductOptionsPage({super.key, required this.groups});
  final List<ProductOptionGroup> groups;

  @override
  State<ProductOptionsPage> createState() => _ProductOptionsPageState();
}

class _Opt {
  _Opt(this.name, this.price);
  String name;
  String price;
  final key = UniqueKey();
}

class _Group {
  _Group(this.name, this.multiple, this.options);
  String name;
  bool multiple;
  final List<_Opt> options;
  final key = UniqueKey();

  factory _Group.from(ProductOptionGroup g) => _Group(g.name, g.multiple, [
    for (final o in g.options)
      _Opt(o.name, o.price > 0 ? o.price.toStringAsFixed(0) : ''),
  ]);
}

class _ProductOptionsPageState extends State<ProductOptionsPage> {
  late final List<_Group> _groups = [
    for (final g in widget.groups) _Group.from(g),
  ];
  String? _error;

  void _addGroup(ProductOptionGroup template) {
    setState(() => _groups.add(_Group.from(template)));
  }

  List<ProductOptionGroup>? _read() {
    final out = <ProductOptionGroup>[];
    for (final g in _groups) {
      final options = <ProductOption>[];
      for (final o in g.options) {
        final name = o.name.trim();
        if (name.isEmpty) continue;
        final price = o.price.trim().isEmpty ? 0.0 : double.tryParse(o.price);
        if (price == null || price < 0) {
          _error = 'Extra price for "$name" must be a number, 0 or more.';
          return null;
        }
        options.add(ProductOption(name: name, price: price));
      }
      if (options.isEmpty) continue;
      final names = options.map((o) => o.name.toLowerCase()).toSet();
      if (names.length != options.length) {
        _error = '"${g.name}" has the same option twice.';
        return null;
      }
      out.add(
        ProductOptionGroup(
          name: g.name.trim().isEmpty ? 'Options' : g.name.trim(),
          multiple: g.multiple,
          options: options,
        ),
      );
    }
    _error = null;
    return out;
  }

  void _save() {
    final groups = _read();
    if (groups == null) {
      setState(() {});
      return;
    }
    Get.back(result: groups);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: cs.onSurfaceVariant,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sizes & add-ons'),
        actions: [TextButton(onPressed: _save, child: const Text('Save'))],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.navClearance,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Text(
              'Asked when this product is sold. The extra price is added to '
              'the product\'s price; leave it empty for no extra charge.',
              style: muted,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.danger,
              ),
            ),
          ],
          for (final g in _groups) ...[
            const SizedBox(height: AppSpacing.lg),
            Card(
              key: g.key,
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            initialValue: g.name,
                            onChanged: (v) => g.name = v,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: const InputDecoration(
                              labelText: 'Group name',
                              hintText: 'Size, Add-ons, Milk…',
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Remove group',
                          onPressed: () => setState(() => _groups.remove(g)),
                          icon: Icon(
                            Icons.delete_outline,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.sm,
                      children: [
                        for (final multi in [false, true])
                          ChoiceChip(
                            label: Text(multi ? 'Pick any' : 'Pick one'),
                            selected: g.multiple == multi,
                            onSelected: (_) =>
                                setState(() => g.multiple = multi),
                            showCheckmark: false,
                            selectedColor: cs.secondary,
                            labelStyle: TextStyle(
                              color: g.multiple == multi
                                  ? cs.onSecondary
                                  : cs.onSurface,
                            ),
                            side: BorderSide(
                              color: g.multiple == multi
                                  ? cs.secondary
                                  : cs.outlineVariant,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      g.multiple
                          ? 'Any number can be picked, or none.'
                          : 'Exactly one is picked; the first is picked '
                                'unless changed.',
                      style: muted,
                    ),
                    for (final o in g.options)
                      Padding(
                        key: o.key,
                        padding: const EdgeInsets.only(top: AppSpacing.sm),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: TextFormField(
                                initialValue: o.name,
                                onChanged: (v) => o.name = v,
                                textCapitalization:
                                    TextCapitalization.sentences,
                                decoration: const InputDecoration(
                                  hintText: 'Option',
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              flex: 2,
                              child: TextFormField(
                                initialValue: o.price,
                                onChanged: (v) => o.price = v,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: const InputDecoration(
                                  prefixText: '+ ',
                                  hintText: 'Extra',
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Remove option',
                              onPressed: () =>
                                  setState(() => g.options.remove(o)),
                              icon: Icon(
                                Icons.close_rounded,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () =>
                            setState(() => g.options.add(_Opt('', ''))),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Add option'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
          Text('Add a group', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final t in ProductOptionGroup.templates)
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 18),
                  label: Text(t.name),
                  onPressed: () => _addGroup(t),
                ),
              ActionChip(
                avatar: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Blank'),
                onPressed: () => _addGroup(
                  const ProductOptionGroup(
                    name: '',
                    options: [ProductOption(name: '')],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
