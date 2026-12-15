import 'package:collection/collection.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/combination_directory.dart';
import '../../domain/inventory_rules.dart';
import '../../domain/potency.dart';
import '../../domain/product.dart';
import '../../domain/product_draft.dart';
import '../../domain/remedy_catalog.dart';
import '../../domain/text_normalize.dart';
import '../capture/capture.dart';
import '../common/widgets.dart';
import '../paywall/paywall.dart';
import '../places/case_grid.dart';
import '../places/location_picker.dart';
import 'remedy_name_field.dart';

/// What the add screen starts from.
class AddRequest {
  const AddRequest({this.draft, this.locationId, this.slot, this.scan = false});

  final ProductDraft? draft;
  final String? locationId;
  final int? slot;

  /// Open the barcode scanner straight away.
  final bool scan;
}

class _IngredientRow {
  _IngredientRow({String name = '', String potency = ''})
    : name = TextEditingController(text: name),
      potency = TextEditingController(text: potency);

  final TextEditingController name;
  final TextEditingController potency;

  void dispose() {
    name.dispose();
    potency.dispose();
  }
}

/// Adds a product, or edits [productId].
class ProductFormScreen extends ConsumerStatefulWidget {
  const ProductFormScreen({
    this.request = const AddRequest(),
    this.productId,
    super.key,
  });

  final AddRequest request;
  final String? productId;

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends ConsumerState<ProductFormScreen> {
  Product? _original;
  bool _loading = true;

  ProductKind _kind = ProductKind.single;
  final _name = TextEditingController();
  final _potency = TextEditingController();
  final _strength = TextEditingController();
  final _maker = TextEditingController();
  final _sizeAmount = TextEditingController();
  final _slot = TextEditingController();
  final _lot = TextEditingController();
  final _price = TextEditingController();
  final _vendor = TextEditingController();
  final _vendorUrl = TextEditingController();
  final _barcode = TextEditingController();
  final _pelletSize = TextEditingController();
  final _notes = TextEditingController();
  final List<_IngredientRow> _ingredients = [];
  String? _form;
  String? _sizeUnit;
  int _quantity = 1;
  StockLevel? _level;
  String? _locationId;
  CalendarDate? _expiresOn;
  CalendarDate? _openedOn;
  List<String> _tags = [];
  ReorderState _reorder = ReorderState.none;
  bool _showMore = false;
  DraftSource? _source;
  String? _potencyError;
  String? _ingredientError;
  String? _nameError;
  bool _saving = false;

  bool get _isEdit => widget.productId != null;

  @override
  void initState() {
    super.initState();
    _potency.addListener(_validatePotency);
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(repositoryProvider);
    final id = widget.productId;
    if (id != null) {
      final product = await repo.product(id);
      if (product != null) _fillFromProduct(product);
      _original = product;
    } else {
      final defaults = await readEntryDefaults(repo);
      // The maker starts blank: the last one is often wrong for the next
      // bottle, and makers already in the inventory are suggested as you
      // type. (Save and add another still keeps it, for a run from one
      // maker.)
      _form = defaults.form;
      _locationId = widget.request.locationId ?? defaults.locationId;
      if (widget.request.slot != null) {
        _slot.text = '${widget.request.slot}';
      } else {
        _suggestSlot();
      }
      final draft = widget.request.draft;
      if (draft != null) _applyDraft(draft);
    }
    if (!mounted) return;
    setState(() => _loading = false);
    if (widget.request.scan) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scan());
    }
  }

  void _fillFromProduct(Product p) {
    _kind = p.kind;
    _name.text = p.name;
    _potency.text = p.potency?.label ?? '';
    _strength.text = p.strength ?? '';
    _maker.text = p.maker ?? '';
    _form = p.form;
    _sizeAmount.text = p.sizeLabel == null ? '' : _number(p.sizeAmount!);
    _sizeUnit = p.sizeUnit;
    _pelletSize.text = p.pelletSize ?? '';
    _quantity = p.quantity;
    _level = p.level;
    _locationId = p.locationId;
    _slot.text = p.slot?.toString() ?? '';
    _lot.text = p.lot ?? '';
    _expiresOn = p.expiresOn;
    _openedOn = p.openedOn;
    _price.text = p.price == null ? '' : p.price!.toStringAsFixed(2);
    _vendor.text = p.vendor ?? '';
    _vendorUrl.text = p.vendorUrl ?? '';
    _barcode.text = p.barcode ?? '';
    _notes.text = p.notes ?? '';
    _tags = [...p.tags];
    _reorder = p.reorder;
    _setIngredients(p.ingredients);
    _showMore =
        [
          p.lot,
          p.expiresOn,
          p.openedOn,
          p.price,
          p.vendor,
          p.vendorUrl,
          p.barcode,
          p.pelletSize,
          p.notes,
        ].any((v) => v != null) ||
        p.tags.isNotEmpty;
  }

  void _setIngredients(List<Ingredient> ingredients) {
    for (final row in _ingredients) {
      row.dispose();
    }
    _ingredients
      ..clear()
      ..addAll([
        for (final (name, potency) in _groupedRows(ingredients))
          _IngredientRow(name: name, potency: potency),
      ]);
  }

  /// A known combination's remedies differ by form (HemCalm pellets and
  /// ointment). When the form changes and the remedies are still exactly
  /// one formula of that name, as filled in, they follow the form. Remedies
  /// the user has edited are never replaced.
  void _matchFormulaToForm() {
    if (_kind != ProductKind.combination) return;
    final formulas = knownCombinationFormulas(_name.text);
    if (formulas.length < 2 || _untouchedFormula() == null) return;
    final target = formulas.firstWhereOrNull((c) => c.comesAs(_form));
    if (target == null || _isFormula(target)) return;
    _setIngredients(target.parsedIngredients);
  }

  /// True when the remedies are exactly [formula]'s, as filled in.
  bool _isFormula(KnownCombination formula) {
    List<(String, String)> rows(Iterable<(String, String)> list) => [
      for (final (name, potency) in list)
        (name.trim().toLowerCase(), potency.replaceAll(' ', '').toUpperCase()),
    ];
    return const ListEquality<(String, String)>().equals(
      rows(_groupedRows(formula.parsedIngredients)),
      rows([for (final row in _ingredients) (row.name.text, row.potency.text)]),
    );
  }

  /// The known formula the remedies still are, untouched, or null.
  KnownCombination? _untouchedFormula() =>
      knownCombinationFormulas(_name.text).firstWhereOrNull(_isFormula);

  /// Fills a known combination picked from the suggestions. A form the user
  /// already chose stays, unless the suggestion named its own (HemCalm ·
  /// Ointment): the user knows their bottle, and a note says when the list
  /// is for another form.
  void _applyKnownCombination(ProductDraft draft) {
    final chosen = _form;
    _applyDraft(draft);
    if (chosen != null && knownCombinationFormulas(draft.name).length < 2) {
      _form = chosen;
    }
  }

  /// Fills what a draft knows; never blanks what it does not.
  void _applyDraft(ProductDraft draft) {
    _kind = draft.kind;
    if (draft.name.isNotEmpty) _name.text = draft.name;
    if (draft.potency != null) _potency.text = draft.potency!.label;
    if (draft.strength != null) _strength.text = draft.strength!;
    if (draft.maker != null) _maker.text = draft.maker!;
    if (draft.form != null) _form = draft.form;
    if (draft.sizeAmount != null) _sizeAmount.text = _number(draft.sizeAmount!);
    if (draft.sizeUnit != null) _sizeUnit = draft.sizeUnit;
    if (draft.barcode != null) {
      _barcode.text = draft.barcode!;
      _showMore = true;
    }
    if (draft.ingredients.isNotEmpty || draft.kind == ProductKind.combination) {
      _setIngredients(draft.ingredients);
    }
    _source = draft.source == DraftSource.typed ? _source : draft.source;
  }

  void _suggestSlot() {
    final tree = ref.read(locationTreeProvider);
    final location = tree[_locationId];
    if (location == null || !location.isCase) {
      _slot.text = '';
      return;
    }
    final products = ref.read(productsProvider).value ?? const [];
    final free = nextFreeSlot(
      location,
      products.where((p) => p.id != widget.productId),
    );
    _slot.text = free?.toString() ?? '';
  }

  void _validatePotency() {
    final text = _potency.text.trim();
    final error = text.isEmpty || Potency.tryParse(text) != null
        ? null
        : 'Use a potency like 30C, 6X, 1M or LM1.';
    if (error != _potencyError) setState(() => _potencyError = error);
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _potency,
      _strength,
      _maker,
      _sizeAmount,
      _slot,
      _lot,
      _price,
      _vendor,
      _vendorUrl,
      _barcode,
      _pelletSize,
      _notes,
    ]) {
      c.dispose();
    }
    for (final row in _ingredients) {
      row.dispose();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------- capture

  Future<void> _scan() async {
    final code = await scanBarcode(context, ref);
    if (code == null || !mounted) return;
    final services = ref.read(appServicesProvider);
    showMessage(context, 'Looking up $code…');
    final match = await lookUpBarcode(services, code);
    if (!mounted) return;
    switch (match) {
      case LearnedMatch(:final entry):
        setState(() => _applyDraft(ProductDraft.fromBarcodeEntry(entry)));
        showMessage(context, 'From a saved barcode.');
      case DirectoryMatch(:final draft):
        setState(() => _applyDraft(draft));
        showMessage(context, 'From the FDA listing. Check details.');
      case NoMatch():
        setState(() {
          _barcode.text = match.code;
          _showMore = true;
        });
        showMessage(
          context,
          'Barcode not found. Enter it once to remember it.',
        );
    }
  }

  Future<void> _scanBarcodeOnly() async {
    final code = await scanBarcode(context, ref);
    if (code == null || !mounted) return;
    setState(() => _barcode.text = code.replaceAll(RegExp(r'\D'), ''));
  }

  Future<void> _readLabel() async {
    final draft = await readLabelPhoto(
      context,
      ref.read(appServicesProvider),
      ownNames: ref.read(ownNamesProvider),
      ownMakers: ref.read(ownMakersProvider),
    );
    if (draft == null || !mounted) return;
    setState(() => _applyDraft(draft));
    showMessage(context, 'Read from label. Check details.');
  }

  // ------------------------------------------------------------------- save

  Product? _build() {
    final now = ref.read(clockProvider)();
    var name = tidy(_name.text);
    final ingredients = <Ingredient>[];
    for (final row in _ingredients) {
      final remedy = tidy(row.name.text);
      if (remedy.isEmpty) continue;
      final potencies = Potency.tryParseList(row.potency.text);
      if (_kind == ProductKind.combination && potencies == null) {
        setState(
          () => _ingredientError =
              'Check the potency of $remedy, e.g. 6X or 4X, 30X.',
        );
        return null;
      }
      if (potencies == null || potencies.isEmpty) {
        ingredients.add(Ingredient(name: remedy));
      } else {
        ingredients.addAll([
          for (final potency in potencies)
            Ingredient(name: remedy, potency: potency),
        ]);
      }
    }
    if (_ingredientError != null) setState(() => _ingredientError = null);
    if (name.isEmpty &&
        _kind == ProductKind.combination &&
        ingredients.isNotEmpty) {
      name = ingredients.map((i) => i.name).join(' + ');
    }
    if (name.isEmpty) {
      setState(
        () => _nameError = switch (_kind) {
          ProductKind.single => 'Enter the remedy.',
          ProductKind.combination => 'Enter the product name.',
          ProductKind.other => 'Enter the product name.',
        },
      );
      return null;
    }
    if (_potencyError != null) return null;
    String? text(TextEditingController c) {
      final value = tidy(c.text);
      return value.isEmpty ? null : value;
    }

    final tree = ref.read(locationTreeProvider);
    final isCase = tree[_locationId]?.isCase ?? false;
    final original = _original;
    return Product(
      id: original?.id ?? ref.read(inventoryServiceProvider).newId(),
      kind: _kind,
      name: name,
      potency: _kind == ProductKind.single
          ? Potency.tryParse(_potency.text)
          : null,
      ingredients: _kind == ProductKind.combination ? ingredients : const [],
      strength: _kind == ProductKind.other ? text(_strength) : null,
      maker: text(_maker),
      form: _form,
      sizeAmount: double.tryParse(_sizeAmount.text.trim().replaceAll(',', '.')),
      sizeUnit: _sizeAmount.text.trim().isEmpty ? null : (_sizeUnit ?? 'g'),
      pelletSize: text(_pelletSize),
      quantity: _quantity,
      level: _level,
      locationId: _locationId,
      slot: isCase ? int.tryParse(_slot.text.trim()) : null,
      lot: text(_lot),
      expiresOn: _expiresOn,
      openedOn: _openedOn,
      price: double.tryParse(
        _price.text.trim().replaceAll(RegExp(r'[^0-9.]'), ''),
      ),
      vendor: text(_vendor),
      vendorUrl: text(_vendorUrl),
      barcode: text(_barcode)?.replaceAll(RegExp(r'\D'), ''),
      notes: text(_notes),
      tags: _tags,
      reorder: _isEdit
          ? withLevel(
              original!.copyWith(reorder: _reorder),
              _level,
              now,
            ).reorder
          : ((_level == StockLevel.low || _level == StockLevel.empty) &&
                    _quantity <= 1
                ? ReorderState.needed
                : ReorderState.none),
      createdAt: original?.createdAt ?? now,
      updatedAt: now,
    );
  }

  Future<void> _save({bool another = false}) async {
    if (_saving) return;
    final built = _build();
    if (built == null) return;
    setState(() => _saving = true);
    var product = built;
    // Set when the user chose Replace: moved out of its slot once the
    // new one is saved.
    Product? displaced;
    final service = ref.read(inventoryServiceProvider);
    final repo = ref.read(repositoryProvider);
    try {
      if (_isEdit) {
        final slotted = await _resolveSlot(product);
        if (slotted == null || !mounted) return;
        (product, displaced) = slotted;
        await service.updateProduct(product);
        if (displaced != null) {
          await service.updateProduct(displaced.copyWith(slot: () => null));
        }
        if (mounted) context.pop();
        return;
      }
      // The same thing in the same place is one entry with a quantity, not
      // two entries.
      final existing = sameStock(
        ref.read(productsProvider).value ?? const [],
        product,
      );
      if (existing != null) {
        final merge = await _askMerge(existing, product.quantity);
        if (merge == null || !mounted) return;
        if (merge) {
          final total = existing.quantity + product.quantity;
          await service.updateProduct(existing.copyWith(quantity: total));
          if (!mounted) return;
          showMessage(context, '${existing.title} · Qty $total');
          if (another) {
            _startAnother(product);
          } else {
            context.pop();
          }
          return;
        }
      }
      if (!mounted) return;
      final slotted = await _resolveSlot(product);
      if (slotted == null || !mounted) return;
      (product, displaced) = slotted;
      final adding = product;
      final added = await addWithPaywall(
        context,
        ({partial = false}) => service.addProducts([adding], partial: partial),
      );
      if (added == null || !mounted) return;
      if (displaced != null && added.isNotEmpty) {
        await service.updateProduct(displaced.copyWith(slot: () => null));
        if (!mounted) return;
      }
      await saveEntryDefaults(
        repo,
        EntryDefaults(
          maker: product.maker,
          form: product.form,
          locationId: product.locationId,
        ),
      );
      if (!mounted) return;
      if (another) {
        _startAnother(product);
        showMessage(context, 'Saved ${product.title}.');
      } else {
        showMessage(context, 'Saved ${product.title}.');
        context.pop();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// When [product] goes into a slot that already holds something, asks
  /// what to do: keep both there, replace (the other leaves its slot but
  /// stays in the case), or use the next free slot. Returns the product to
  /// save and the one to move out of the slot, or null to go back.
  Future<(Product, Product?)?> _resolveSlot(Product product) =>
      resolveSlot(context, ref, product);

  /// True to add to [existing], false to keep a separate entry, null to go
  /// back to the form.
  Future<bool?> _askMerge(Product existing, int adding) {
    final where = ref
        .read(locationTreeProvider)
        .label(existing.locationId, slot: existing.slot);
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog.adaptive(
        title: const Text('Already in inventory'),
        content: Text(
          [
            existing.title,
            if (where.isNotEmpty) where,
            'Qty ${existing.quantity}',
          ].join(' · '),
        ),
        actions: [
          TextButton(
            key: const ValueKey('keep-separate'),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep separate'),
          ),
          TextButton(
            key: const ValueKey('add-to-it'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'Add $adding',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  /// Keeps what a run of entries shares (kind, maker, form, size, place)
  /// and clears what each bottle has of its own. A case moves to the next
  /// free slot.
  void _startAnother(Product saved) {
    setState(() {
      _name.clear();
      _potency.clear();
      _strength.clear();
      _lot.clear();
      _barcode.clear();
      _notes.clear();
      _expiresOn = null;
      _openedOn = null;
      _quantity = 1;
      _level = null;
      _source = null;
      _setIngredients(const []);
      _suggestSlot();
    });
  }

  // ------------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator.adaptive()),
      );
    }
    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit' : 'Add'),
        leading: TextButton(
          onPressed: () => context.pop(),
          child: const Text('Cancel'),
        ),
        leadingWidth: 90,
        actions: [
          TextButton(
            key: const ValueKey('save'),
            onPressed: _saving ? null : _save,
            child: const Text(
              'Save',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            PasSpacing.page,
            PasSpacing.compact,
            PasSpacing.page,
            PasSpacing.section,
          ),
          children: [
            if (!_isEdit) ...[
              Row(
                children: [
                  Expanded(
                    child: PasOutlinedButton.icon(
                      key: const ValueKey('scan'),
                      onPressed: _scan,
                      icon: Icons.qr_code_scanner,
                      label: 'Scan barcode',
                    ),
                  ),
                  const SizedBox(width: PasSpacing.compact),
                  Expanded(
                    child: PasOutlinedButton.icon(
                      key: const ValueKey('read-label'),
                      onPressed: _readLabel,
                      icon: Icons.document_scanner_outlined,
                      label: 'Read label',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: PasSpacing.comfortable),
            ],
            if (_source != null) _SourceNote(_source!),
            PasSegmentedControl<ProductKind>(
              groupValue: _kind,
              children: const {
                ProductKind.single: Text('Remedy'),
                ProductKind.combination: Text('Combination'),
                ProductKind.other: Text('Other'),
              },
              onValueChanged: (kind) => setState(() {
                _kind = kind;
                _nameError = null;
              }),
            ),
            const SizedBox(height: PasSpacing.comfortable),
            ..._whatFields(),
            _DuplicateNote(
              kind: _kind,
              name: _name,
              potency: _potency,
              excludeId: widget.productId,
            ),
            const SizedBox(height: PasSpacing.comfortable),
            _makerField(),
            const SizedBox(height: PasSpacing.comfortable),
            _label('Form'),
            _FormChips(
              quick: ref.watch(quickFormsProvider),
              choices: ref.watch(formChoicesProvider),
              value: _form,
              onChanged: (form) => setState(() {
                _form = form;
                _matchFormulaToForm();
              }),
            ),
            const SizedBox(height: PasSpacing.comfortable),
            _sizeRow(),
            const SizedBox(height: PasSpacing.comfortable),
            Row(
              children: [
                Expanded(child: _label('Quantity')),
                QuantityStepper(
                  value: _quantity,
                  onChanged: (quantity) => setState(() => _quantity = quantity),
                ),
              ],
            ),
            const SizedBox(height: PasSpacing.generous),
            _label('Level'),
            LevelPicker(
              value: _level,
              onChanged: (level) => setState(() => _level = level),
            ),
            const SizedBox(height: PasSpacing.generous),
            _whereFields(),
            const SizedBox(height: PasSpacing.generous),
            if (!_showMore)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const ValueKey('more-details'),
                  onPressed: () => setState(() => _showMore = true),
                  icon: const Icon(Icons.expand_more),
                  label: const Text('More details'),
                ),
              )
            else
              ..._moreFields(),
            if (!_isEdit) ...[
              const SizedBox(height: PasSpacing.generous),
              MainButton(
                key: const ValueKey('save-add-another'),
                onPressed: _saving ? null : () => _save(another: true),
                child: const Text('Save and add another'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: PasSpacing.compact),
    child: Text(
      text,
      style: PasTypography.label.copyWith(
        color: context.pasColors.conclusionText,
      ),
    ),
  );

  List<Widget> _whatFields() {
    final ownNames = ref.watch(ownNamesProvider);
    final makers = {...ref.watch(ownMakersProvider), ...knownMakers}.toList();
    final colors = context.pasColors;
    final error = _nameError == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: PasSpacing.tight),
            child: Text(
              _nameError!,
              style: PasTypography.bodySmall.copyWith(color: colors.error),
            ),
          );

    switch (_kind) {
      case ProductKind.single:
        return [
          RemedyNameField(
            key: const ValueKey('name'),
            controller: _name,
            ownNames: ownNames,
            makers: makers,
            autofocus:
                !_isEdit &&
                widget.request.draft == null &&
                !widget.request.scan,
            combinations: true,
            onDraft: (draft) => setState(() {
              _nameError = null;
              if (draft.kind == ProductKind.combination) {
                _applyKnownCombination(draft);
                return;
              }
              if (draft.potency != null) _potency.text = draft.potency!.label;
              if (draft.maker != null) _maker.text = draft.maker!;
            }),
          ),
          ?error,
          _NotARemedyNote(
            name: _name,
            form: _form,
            ownNames: ownNames,
            onCombination: (known) => setState(() {
              if (known != null) {
                final chosen = _form;
                _applyDraft(known.draft);
                if (chosen != null) _form = chosen;
              } else {
                _kind = ProductKind.combination;
              }
            }),
          ),
          const SizedBox(height: PasSpacing.comfortable),
          PasTextField(
            key: const ValueKey('potency'),
            controller: _potency,
            label: 'Potency',
            hintText: 'e.g. 30C, 6X, 1M, LM1',
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.characters,
          ),
          if (_potencyError != null)
            Padding(
              padding: const EdgeInsets.only(top: PasSpacing.tight),
              child: Text(
                _potencyError!,
                style: PasTypography.bodySmall.copyWith(color: colors.error),
              ),
            ),
          const SizedBox(height: PasSpacing.compact),
          Wrap(
            spacing: PasSpacing.compact,
            runSpacing: PasSpacing.compact,
            children: [
              for (final label in ref.watch(potencyChipsProvider))
                ChoiceChip(
                  label: Text(label),
                  selected:
                      Potency.tryParse(_potency.text) ==
                      Potency.tryParse(label),
                  onSelected: (_) => setState(() => _potency.text = label),
                ),
            ],
          ),
        ];
      case ProductKind.combination:
        return [
          RemedyNameField(
            key: const ValueKey('name'),
            controller: _name,
            label: 'Product name',
            hint: 'e.g. ColdCalm, Traumeel',
            remedies: false,
            combinations: true,
            quickEntry: false,
            onDraft: (draft) => setState(() {
              _nameError = null;
              _applyKnownCombination(draft);
            }),
          ),
          ?error,
          const SizedBox(height: PasSpacing.comfortable),
          _label('Remedies (optional)'),
          for (final (index, row) in _ingredients.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: PasSpacing.compact),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    key: ValueKey('ingredient-name-$index'),
                    flex: 3,
                    child: RemedyNameField(
                      key: ValueKey(row),
                      controller: row.name,
                      ownNames: ownNames,
                      label: 'Remedy ${index + 1}',
                      hint: 'Name',
                      quickEntry: false,
                      onDraft: (_) {},
                    ),
                  ),
                  const SizedBox(width: PasSpacing.compact),
                  Expanded(
                    flex: 2,
                    child: PasTextField(
                      key: ValueKey('ingredient-potency-$index'),
                      controller: row.potency,
                      label: 'Potency',
                      hintText: '6X, 30C',
                      autocorrect: false,
                      textCapitalization: TextCapitalization.characters,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove',
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: () => setState(() {
                      _ingredients.removeAt(index).dispose();
                    }),
                  ),
                ],
              ),
            ),
          if (_ingredientError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: PasSpacing.tight),
              child: Text(
                _ingredientError!,
                style: PasTypography.bodySmall.copyWith(color: colors.error),
              ),
            ),
          // A maker's list for another form than this bottle's (Traumeel is
          // listed only as an ointment): say so while it is untouched.
          ListenableBuilder(
            listenable: Listenable.merge([
              _name,
              for (final row in _ingredients) ...[row.name, row.potency],
            ]),
            builder: (context, _) {
              final formula = _untouchedFormula();
              if (formula == null ||
                  _form == null ||
                  formula.form == null ||
                  formula.comesAs(_form)) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: PasSpacing.tight),
                child: Text(
                  'This list is for ${formula.name} '
                  '${formula.form!.toLowerCase()}. Check it against your '
                  'label.',
                  key: const ValueKey('formula-other-form'),
                  style: PasTypography.bodySmall.copyWith(
                    color: context.aurum.half,
                  ),
                ),
              );
            },
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('add-ingredient'),
              onPressed: () =>
                  setState(() => _ingredients.add(_IngredientRow())),
              icon: const Icon(Icons.add),
              label: const Text('Add a remedy'),
            ),
          ),
        ];
      case ProductKind.other:
        return [
          PasTextField(
            key: const ValueKey('name'),
            controller: _name,
            label: 'Product name',
            hintText: 'e.g. Rescue Remedy, Vitamin D3',
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() => _nameError = null),
          ),
          ?error,
          const SizedBox(height: PasSpacing.comfortable),
          PasTextField(
            controller: _strength,
            label: 'Strength',
            hintText: 'e.g. 1000 IU, 1:5',
          ),
        ];
    }
  }

  Widget _makerField() {
    final makers = {...ref.watch(ownMakersProvider), ...knownMakers}.toList();
    return PasAutocompleteField(
      key: const ValueKey('maker'),
      label: 'Maker',
      controller: _maker,
      suggestions: ref.watch(ownMakersProvider),
      catalogSuggestions: makers,
      hintText: 'e.g. Boiron',
      onChanged: (_) {},
    );
  }

  Widget _sizeRow() => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: PasTextField(
          key: const ValueKey('size'),
          controller: _sizeAmount,
          label: 'Size',
          hintText: 'e.g. 4',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
      ),
      const SizedBox(width: PasSpacing.compact),
      _unitPicker(),
    ],
  );

  /// Sentinel for the "Other…" entry; never saved.
  static const _otherUnit = '_other_';

  Widget _unitPicker() {
    final choices = ref.watch(unitChoicesProvider);
    final current = _sizeUnit ?? 'g';
    return DropdownButton<String>(
      key: const ValueKey('size-unit'),
      value: current,
      underline: const SizedBox.shrink(),
      items: [
        for (final unit in [
          ...choices,
          if (!choices.contains(current)) current,
        ])
          DropdownMenuItem(value: unit, child: Text(unitLabel(unit))),
        const DropdownMenuItem(value: _otherUnit, child: Text('Other…')),
      ],
      onChanged: (unit) async {
        if (unit != _otherUnit) {
          setState(() => _sizeUnit = unit);
          return;
        }
        final typed = await askText(
          context,
          title: 'Unit',
          hint: 'e.g. vials',
          action: 'Use',
        );
        if (typed != null && mounted) {
          setState(() => _sizeUnit = matchChoice(tidy(typed), choices));
        }
      },
    );
  }

  Widget _whereFields() {
    final tree = ref.watch(locationTreeProvider);
    final location = tree[_locationId];
    final colors = context.pasColors;
    final products = ref.watch(productsProvider).value ?? const [];
    final slot = int.tryParse(_slot.text.trim());
    final occupant = location != null && location.isCase && slot != null
        ? slotOccupancy(location, products)[slot]
        : null;
    final taken = occupant != null && occupant.id != widget.productId;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _label('Where it is'),
        PasListSection(
          backgroundColor: context.pasColors.pageGround,
          children: [
            PasListRow(
              key: const ValueKey('location'),
              title: location == null
                  ? 'Choose a location'
                  : tree.label(location.id),
              leading: Icon(
                location?.isCase ?? false
                    ? Icons.grid_view_rounded
                    : Icons.place_outlined,
                color: colors.conclusionText,
              ),
              onTap: () async {
                final choice = await pickLocation(
                  context,
                  current: _locationId,
                );
                if (choice == null) return;
                setState(() {
                  _locationId = choice.locationId;
                  _suggestSlot();
                });
              },
            ),
          ],
        ),
        if (location != null && location.isCase) ...[
          const SizedBox(height: PasSpacing.compact),
          PasTextField(
            key: const ValueKey('slot'),
            controller: _slot,
            label: 'Slot (1–${location.slotCount})',
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
          ),
          if (taken)
            Padding(
              padding: const EdgeInsets.only(top: PasSpacing.tight),
              child: Text(
                'Slot $slot already holds ${occupant.title}.',
                style: PasTypography.bodySmall.copyWith(
                  color: context.aurum.low,
                ),
              ),
            ),
        ],
      ],
    );
  }

  List<Widget> _moreFields() {
    String dateLabel(CalendarDate? date) => date == null
        ? 'Not set'
        : '${_monthNames[date.month - 1]} ${date.year}';

    return [
      _label('More details'),
      PasListSection(
        backgroundColor: context.pasColors.pageGround,
        children: [
          PasListRow(
            title: 'Expires',
            subtitle: dateLabel(_expiresOn),
            onTap: () async {
              final date = await _pickMonth(_expiresOn, future: true);
              if (date != null) setState(() => _expiresOn = date.$1);
            },
          ),
          PasListRow(
            title: 'Opened',
            subtitle: dateLabel(_openedOn),
            onTap: () async {
              final date = await _pickMonth(_openedOn, future: false);
              if (date != null) setState(() => _openedOn = date.$1);
            },
          ),
        ],
      ),
      const SizedBox(height: PasSpacing.comfortable),
      PasTextField(controller: _lot, label: 'Lot', autocorrect: false),
      const SizedBox(height: PasSpacing.comfortable),
      Row(
        children: [
          Expanded(
            child: PasTextField(
              controller: _price,
              label: 'Price',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
          ),
          const SizedBox(width: PasSpacing.compact),
          Expanded(
            child: PasTextField(
              controller: _pelletSize,
              label: 'Pellet size',
              hintText: 'e.g. #10',
            ),
          ),
        ],
      ),
      const SizedBox(height: PasSpacing.comfortable),
      PasAutocompleteField(
        label: 'Where to buy',
        controller: _vendor,
        suggestions: ref.watch(ownVendorsProvider),
        hintText: 'Shop or website',
        onChanged: (_) {},
      ),
      const SizedBox(height: PasSpacing.comfortable),
      PasTextField(
        controller: _vendorUrl,
        label: 'Link to buy again',
        hintText: 'https://',
        keyboardType: TextInputType.url,
        autocorrect: false,
      ),
      const SizedBox(height: PasSpacing.comfortable),
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: PasTextField(
              key: const ValueKey('barcode'),
              controller: _barcode,
              label: 'Barcode',
              keyboardType: TextInputType.number,
            ),
          ),
          // Fills only the barcode: what is already entered stays.
          IconButton(
            key: const ValueKey('scan-barcode-only'),
            tooltip: 'Scan barcode',
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: _scanBarcodeOnly,
          ),
        ],
      ),
      const SizedBox(height: PasSpacing.comfortable),
      _label('Tags'),
      PasTagInput(
        selected: _tags,
        suggestions: ref.watch(ownTagsProvider),
        hintText: 'e.g. travel, first aid',
        onAdd: (tag) => setState(() => _tags = {..._tags, tag}.toList()),
        onRemove: (tag) =>
            setState(() => _tags = _tags.where((t) => t != tag).toList()),
      ),
      const SizedBox(height: PasSpacing.comfortable),
      PasTextField(
        controller: _notes,
        label: 'Notes',
        minLines: 2,
        maxLines: 6,
      ),
      if (_isEdit) ...[
        const SizedBox(height: PasSpacing.comfortable),
        _label('Reorder'),
        PasSegmentedControl<ReorderState>(
          groupValue: _reorder,
          children: const {
            ReorderState.none: Text('No'),
            ReorderState.needed: Text('To buy'),
            ReorderState.ordered: Text('Ordered'),
          },
          onValueChanged: (state) => setState(() => _reorder = state),
        ),
      ],
    ];
  }

  /// Month and year only: bottles print expiry that way. Returns a record
  /// so "cleared" (null inside) differs from "cancelled" (null outside).
  Future<(CalendarDate?,)?> _pickMonth(
    CalendarDate? initial, {
    required bool future,
  }) async {
    final now = DateTime.now();
    var chosen = initial?.toDateTime() ?? DateTime(now.year, now.month);
    return showPasModalSheet<(CalendarDate?,)>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PasSheetHeader(
              title: future ? 'Expires' : 'Opened',
              leadingLabel: 'Clear',
              onLeading: () => Navigator.pop(context, (null,)),
              trailingLabel: 'Done',
              onTrailing: () => Navigator.pop(context, (
                CalendarDate(chosen.year, chosen.month),
              )),
            ),
            SizedBox(
              height: 216,
              child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.monthYear,
                initialDateTime: chosen,
                minimumYear: now.year - 30,
                maximumYear: now.year + 15,
                onDateTimeChanged: (date) => chosen = date,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String monthYear(CalendarDate date) =>
    '${_monthNames[date.month - 1]} ${date.year}';

String _number(double value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : '$value';

class _SourceNote extends StatelessWidget {
  const _SourceNote(this.source);

  final DraftSource source;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final text = switch (source) {
      DraftSource.learnedBarcode => 'From a saved barcode.',
      DraftSource.openFda => 'From the FDA listing. Check details.',
      DraftSource.label => 'Read from label. Check details.',
      DraftSource.copy => 'Copied from a product.',
      DraftSource.template => 'From a case template.',
      DraftSource.typed => '',
    };
    if (text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: PasSpacing.comfortable),
      child: Container(
        padding: const EdgeInsets.all(PasSpacing.standard),
        decoration: BoxDecoration(
          color: colors.systemTint,
          borderRadius: PasRadius.mediumRadius,
        ),
        child: Row(
          children: [
            Icon(
              Icons.auto_awesome_outlined,
              size: 18,
              color: colors.primaryAction,
            ),
            const SizedBox(width: PasSpacing.compact),
            Expanded(
              child: Text(
                text,
                style: PasTypography.bodySmall.copyWith(
                  color: colors.evidenceText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "You have 2 of these" under the name, so nobody buys a third by
/// accident. Information only; it never blocks saving.
class _DuplicateNote extends ConsumerWidget {
  const _DuplicateNote({
    required this.kind,
    required this.name,
    required this.potency,
    required this.excludeId,
  });

  final ProductKind kind;
  final TextEditingController name;
  final TextEditingController potency;
  final String? excludeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListenableBuilder(
      listenable: Listenable.merge([name, potency]),
      builder: (context, _) {
        final text = name.text.trim();
        if (text.isEmpty) return const SizedBox.shrink();
        final products = ref.watch(productsProvider).value ?? const [];
        final same = sameProduct(
          products.where((p) => p.id != excludeId),
          kind: kind,
          name: text,
          potency: Potency.tryParse(potency.text),
        );
        if (same.isEmpty) return const SizedBox.shrink();
        final tree = ref.watch(locationTreeProvider);
        final where = same
            .map((p) => tree.label(p.locationId, slot: p.slot))
            .where((label) => label.isNotEmpty)
            .toSet()
            .take(2)
            .join('; ');
        final held = totalQuantity(same);

        return Padding(
          padding: const EdgeInsets.only(top: PasSpacing.compact),
          child: Text(
            where.isEmpty
                ? 'Already have $held'
                : 'Already have $held · $where',
            key: const ValueKey('duplicate-note'),
            style: PasTypography.bodySmall.copyWith(color: context.aurum.half),
          ),
        );
      },
    );
  }
}

/// The most used forms as chips, the selected one among them, and More…
/// for every other form or a new one.
class _FormChips extends StatelessWidget {
  const _FormChips({
    required this.quick,
    required this.choices,
    required this.value,
    required this.onChanged,
  });

  final List<String> quick;
  final List<String> choices;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final current = value;
    return Wrap(
      spacing: PasSpacing.compact,
      runSpacing: PasSpacing.compact,
      children: [
        for (final form in [
          ...quick,
          if (current != null && !quick.contains(current)) current,
        ])
          ChoiceChip(
            label: Text(form),
            selected: current == form,
            onSelected: (selected) => onChanged(selected ? form : null),
          ),
        ActionChip(
          key: const ValueKey('form-more'),
          label: const Text('More…'),
          onPressed: () => _more(context),
        ),
      ],
    );
  }

  Future<void> _more(BuildContext context) async {
    final colors = context.pasColors;
    final picked = await showPasModalSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.8,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PasSheetHeader(
                title: 'Form',
                leadingLabel: 'Cancel',
                onLeading: () => Navigator.pop(context),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final form in choices)
                      ListTile(
                        title: Text(form),
                        trailing: form == value
                            ? Icon(Icons.check, color: colors.primaryAction)
                            : null,
                        onTap: () => Navigator.pop(context, form),
                      ),
                    ListTile(
                      key: const ValueKey('form-other'),
                      leading: Icon(Icons.add, color: colors.primaryAction),
                      title: const Text('Other…'),
                      onTap: () => Navigator.pop(context, _otherForm),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || !context.mounted) return;
    if (picked != _otherForm) {
      onChanged(picked);
      return;
    }
    final typed = await askText(
      context,
      title: 'Form',
      hint: 'e.g. Suppositories',
      action: 'Use',
    );
    if (typed == null || tidy(typed).isEmpty) return;
    // Capitalised like the built-in forms: "Suppositories".
    final text = tidy(typed);
    onChanged(matchChoice(text[0].toUpperCase() + text.substring(1), choices));
  }
}

const _otherForm = '\u0000other';

/// Under a remedy name the app does not know: a known combination is
/// offered with its remedies; anything else can become a combination in one
/// tap, with no remedies needed.
class _NotARemedyNote extends StatelessWidget {
  const _NotARemedyNote({
    required this.name,
    required this.form,
    required this.ownNames,
    required this.onCombination,
  });

  final TextEditingController name;
  final List<String> ownNames;

  /// With the known combination, or null to switch with the name as typed.
  final ValueChanged<KnownCombination?> onCombination;

  /// The form chosen so far, which picks the formula where it differs.
  final String? form;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: name,
    builder: (context, value, _) {
      final text = tidy(value.text);
      final known = knownCombinationNamed(text, form: form);
      if (known == null && !_unknownRemedy(text)) {
        return const SizedBox.shrink();
      }
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const ValueKey('make-combination'),
          onPressed: () => onCombination(known),
          icon: const Icon(Icons.workspaces_outline),
          label: Text(
            known == null
                ? 'Combination remedy'
                : known.comesAs(form) || form == null
                ? "Fill in ${known.name}'s ${known.ingredients.length} remedies"
                // Not listed in the chosen form: say which form it is.
                : "Fill in ${known.name}'s ${known.form?.toLowerCase() ?? ''} "
                      'remedies (${known.ingredients.length})',
          ),
        ),
      );
    },
  );

  bool _unknownRemedy(String text) {
    if (compactKey(text).length < 4) return false;
    final key = compactKey(text);
    // Only once nothing is left to suggest, so it never flickers while a
    // known name is still being typed.
    if (searchRemedyNames(text, extraNames: ownNames, limit: 1).isNotEmpty ||
        searchKnownCombinations(text).isNotEmpty) {
      return false;
    }
    return !remedyCatalog.any((n) => compactKey(n) == key) &&
        !remedyOtherNames.containsKey(key) &&
        !remedyAbbreviations.containsKey(key) &&
        !ownNames.any((n) => compactKey(n) == key);
  }
}

/// One row per remedy, its potencies together: "Belladonna  4X, 30X".
List<(String, String)> _groupedRows(List<Ingredient> ingredients) {
  final potencies = <String, List<String>>{};
  for (final i in ingredients) {
    potencies.putIfAbsent(i.name, () => []).addAll([?i.potency?.label]);
  }
  return [
    for (final MapEntry(key: name, value: labels) in potencies.entries)
      (name, labels.join(', ')),
  ];
}
