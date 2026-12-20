import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/inventory_filter.dart';
import '../../domain/potency.dart';
import '../../domain/product.dart';
import '../common/form_rows.dart';
import '../common/widgets.dart';
import '../places/location_picker.dart';

String statusLabel(StatusFacet status) => switch (status) {
  StatusFacet.toBuy => 'To Buy',
  StatusFacet.out => 'Out',
};

String kindLabel(ProductKind kind) => switch (kind) {
  ProductKind.single => 'Remedies',
  ProductKind.combination => 'Combinations',
  ProductKind.other => 'Other',
};

String scaleLabel(PotencyScale scale) => switch (scale) {
  PotencyScale.motherTincture => 'MT',
  PotencyScale.decimal => 'X / D',
  PotencyScale.centesimal => 'C',
  PotencyScale.korsakovian => 'CK',
  PotencyScale.fiftyMillesimal => 'LM / Q',
};

Future<void> showFilterSheet(BuildContext context) => showSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (context) => const _FilterSheet(),
);

class _FilterSheet extends ConsumerStatefulWidget {
  const _FilterSheet();

  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  late InventoryFilter _filter = ref.read(inventoryViewProvider).filter;
  late final _min = TextEditingController(
    text: _filter.minPotency?.label ?? '',
  );
  late final _max = TextEditingController(
    text: _filter.maxPotency?.label ?? '',
  );

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  Set<T> _toggle<T>(Set<T> set, T value) =>
      set.contains(value) ? ({...set}..remove(value)) : {...set, value};

  InventoryFilter get _withRange => _filter.copyWith(
    minPotency: () => Potency.tryParse(_min.text),
    maxPotency: () => Potency.tryParse(_max.text),
  );

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productsProvider).value ?? const [];
    final tree = ref.watch(locationTreeProvider);
    final makers = ref.watch(ownMakersProvider);
    final tags = ref.watch(ownTagsProvider);
    final forms = products.map((p) => p.form).nonNulls.toSet().toList()..sort();
    // The scales held, in scale order, and any chosen before.
    final held = {
      for (final p in products) ...p.potencies.map((x) => x.scale),
      ..._filter.potencyScales,
    };
    final scales = PotencyScale.values.where(held.contains).toList();
    final count = applyInventoryFilter(
      products,
      filter: _withRange,
      locations: tree,
    ).length;

    Widget chips<T>(
      Iterable<T> values,
      Set<T> selected,
      String Function(T) label,
      void Function(T) onTap,
    ) => Wrap(
      spacing: PasSpacing.compact,
      runSpacing: PasSpacing.compact,
      children: [
        for (final value in values)
          FilterChip(
            label: Text(label(value)),
            selected: selected.contains(value),
            onSelected: (_) => onTap(value),
          ),
      ],
    );

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PasSheetHeader(
            title: 'Filter',
            leadingLabel: 'Clear',
            onLeading: () => setState(() {
              _filter = InventoryFilter(query: _filter.query);
              _min.clear();
              _max.clear();
            }),
            trailingLabel: 'Done',
            onTrailing: () {
              ref.read(inventoryViewProvider.notifier).setFilter(_withRange);
              Navigator.pop(context);
            },
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: PasSpacing.page),
              children: [
                const FormCaption('Status'),
                _pad(
                  chips(
                    StatusFacet.values,
                    _filter.statuses,
                    statusLabel,
                    (v) => setState(
                      () => _filter = _filter.copyWith(
                        statuses: _toggle(_filter.statuses, v),
                      ),
                    ),
                  ),
                ),
                const FormCaption('Type'),
                _pad(
                  chips(
                    ProductKind.values,
                    _filter.kinds,
                    kindLabel,
                    (v) => setState(
                      () => _filter = _filter.copyWith(
                        kinds: _toggle(_filter.kinds, v),
                      ),
                    ),
                  ),
                ),
                const FormCaption('Potency'),
                _pad(
                  chips(
                    scales.isEmpty ? PotencyScale.values : scales,
                    _filter.potencyScales,
                    scaleLabel,
                    (v) => setState(
                      () => _filter = _filter.copyWith(
                        potencyScales: _toggle(_filter.potencyScales, v),
                      ),
                    ),
                  ),
                ),
                // A range as form rows: From, To.
                FormSection(
                  rows: [
                    FormRow(
                      label: 'From',
                      child: RowTextField(
                        key: const ValueKey('filter-from'),
                        controller: _min,
                        placeholder: 'e.g. 6C',
                        textCapitalization: TextCapitalization.characters,
                        autocorrect: false,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    FormRow(
                      label: 'To',
                      child: RowTextField(
                        key: const ValueKey('filter-to'),
                        controller: _max,
                        placeholder: 'e.g. 200C',
                        textCapitalization: TextCapitalization.characters,
                        autocorrect: false,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
                FormSection(
                  title: 'Location',
                  footer: _filter.locationId == null
                      ? null
                      : Text(
                          'Includes locations inside it.',
                          style: PasTypography.bodySmall.copyWith(
                            color: context.pasColors.conclusionText,
                          ),
                        ),
                  rows: [
                    InkWell(
                      key: const ValueKey('filter-location'),
                      onTap: () async {
                        final choice = await pickLocation(
                          context,
                          current: _filter.locationId,
                          anyLabel: 'Anywhere',
                          noneChosen: _filter.unplaced,
                          title: 'Location',
                        );
                        if (choice != null) {
                          setState(
                            () => _filter = _filter.copyWith(
                              locationId: () => choice.locationId,
                              unplaced:
                                  !choice.any && choice.locationId == null,
                            ),
                          );
                        }
                      },
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: PasSpacing.comfortable,
                          ),
                          child: RowValue(
                            _filter.unplaced
                                ? 'No location'
                                : _filter.locationId == null
                                ? 'Anywhere'
                                : tree.label(_filter.locationId),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (makers.isNotEmpty) ...[
                  const FormCaption('Brand'),
                  _pad(
                    chips(
                      makers,
                      _filter.makers,
                      (v) => v,
                      (v) => setState(
                        () => _filter = _filter.copyWith(
                          makers: _toggle(_filter.makers, v),
                        ),
                      ),
                    ),
                  ),
                ],
                if (forms.isNotEmpty) ...[
                  const FormCaption('Form'),
                  _pad(
                    chips(
                      forms,
                      _filter.forms,
                      (v) => v,
                      (v) => setState(
                        () => _filter = _filter.copyWith(
                          forms: _toggle(_filter.forms, v),
                        ),
                      ),
                    ),
                  ),
                ],
                if (tags.isNotEmpty) ...[
                  const FormCaption('Tags'),
                  _pad(
                    chips(
                      tags,
                      _filter.tags,
                      (v) => v,
                      (v) => setState(
                        () => _filter = _filter.copyWith(
                          tags: _toggle(_filter.tags, v),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: PasSpacing.generous),
                _pad(
                  MainButton(
                    key: const ValueKey('filter-show'),
                    onPressed: () {
                      ref
                          .read(inventoryViewProvider.notifier)
                          .setFilter(_withRange);
                      Navigator.pop(context);
                    },
                    child: Text(
                      count == 1 ? 'Show 1 product' : 'Show $count products',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pad(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
    child: child,
  );
}
