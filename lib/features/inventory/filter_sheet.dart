import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/inventory_filter.dart';
import '../../domain/potency.dart';
import '../../domain/product.dart';
import '../../domain/saved_view.dart';
import '../common/widgets.dart';
import '../places/location_picker.dart';

String statusLabel(StatusFacet status) => switch (status) {
  StatusFacet.low => 'Low',
  StatusFacet.empty => 'Empty',
  StatusFacet.needed => 'To buy',
  StatusFacet.ordered => 'Ordered',
  StatusFacet.expired => 'Expired',
  StatusFacet.expiringSoon => 'Expiring soon',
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
  PotencyScale.korsakovian => 'K',
  PotencyScale.fiftyMillesimal => 'LM / Q',
};

String sortLabel(InventorySort sort) => switch (sort) {
  InventorySort.name => 'Name',
  InventorySort.potency => 'Potency',
  InventorySort.location => 'Location',
  InventorySort.level => 'Level',
  InventorySort.expiry => 'Expiry',
  InventorySort.recentlyAdded => 'Recently added',
};

Future<void> showFilterSheet(BuildContext context) => showPasModalSheet<void>(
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

  Future<void> _saveAsView() async {
    final name = await askText(
      context,
      title: 'Name this view',
      hint: 'e.g. Travel kit',
    );
    if (name == null || !mounted) return;
    final views = ref.read(savedViewsProvider).value ?? const [];
    final view = SavedView(
      id: ref.read(inventoryServiceProvider).newId(),
      name: name,
      filter: _withRange,
      sort: ref.read(inventoryViewProvider).sort,
      sortOrder: views.length,
      updatedAt: ref.read(clockProvider)(),
    );
    await ref.read(repositoryProvider).saveView(view);
    ref.read(inventoryViewProvider.notifier).applyView(view);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productsProvider).value ?? const [];
    final tree = ref.watch(locationTreeProvider);
    final makers = ref.watch(ownMakersProvider);
    final tags = ref.watch(ownTagsProvider);
    final forms = products.map((p) => p.form).nonNulls.toSet().toList()..sort();
    final count = applyInventoryFilter(
      products,
      filter: _withRange,
      locations: tree,
      now: ref.watch(clockProvider)(),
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
                const SectionLabel('Status'),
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
                const SectionLabel('Type'),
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
                const SectionLabel('Potency'),
                _pad(
                  chips(
                    PotencyScale.values,
                    _filter.potencyScales,
                    scaleLabel,
                    (v) => setState(
                      () => _filter = _filter.copyWith(
                        potencyScales: _toggle(_filter.potencyScales, v),
                      ),
                    ),
                  ),
                ),
                _pad(
                  Padding(
                    padding: const EdgeInsets.only(top: PasSpacing.standard),
                    child: Row(
                      children: [
                        Expanded(
                          child: PasTextField(
                            controller: _min,
                            label: 'From',
                            hintText: '6C',
                            textCapitalization: TextCapitalization.characters,
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: PasSpacing.compact),
                        Expanded(
                          child: PasTextField(
                            controller: _max,
                            label: 'To',
                            hintText: '200C',
                            textCapitalization: TextCapitalization.characters,
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SectionLabel('Location'),
                _pad(
                  PasListSection(
                    backgroundColor: context.pasColors.elevatedSurface,
                    children: [
                      PasListRow(
                        title: _filter.locationId == null
                            ? 'Anywhere'
                            : tree.label(_filter.locationId),
                        subtitle: _filter.locationId == null
                            ? null
                            : 'Includes locations inside it',
                        onTap: () async {
                          final choice = await pickLocation(
                            context,
                            current: _filter.locationId,
                            title: 'Location',
                          );
                          if (choice != null) {
                            setState(
                              () => _filter = _filter.copyWith(
                                locationId: () => choice.locationId,
                              ),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ),
                if (makers.isNotEmpty) ...[
                  const SectionLabel('Maker'),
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
                  const SectionLabel('Form'),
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
                  const SectionLabel('Tags'),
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
                // Saved views are shared records: not for View only.
                if (_withRange.activeFacetCount > 0 &&
                    !ref.watch(viewOnlyProvider))
                  Center(
                    child: TextButton(
                      onPressed: _saveAsView,
                      child: const Text('Save as a view'),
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
