import 'dart:async';

import 'package:collection/collection.dart';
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
import '../common/form_rows.dart';
import '../common/split_layout.dart';
import '../common/widgets.dart';
import '../paywall/paywall.dart';
import '../places/case_grid.dart';
import '../places/maker_kits_sheet.dart';
import '../places/place_rows.dart';
import 'remedy_name_field.dart';

/// What the add screen starts from.
/// Said on Save while no locations are set up, so none was asked for.
const noLocationsYetNote =
    'No locations yet: set them up on the Locations tab.';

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
  final _scroll = ScrollController();
  final _name = TextEditingController();
  final _potency = TextEditingController();
  final _strength = TextEditingController();
  final _maker = TextEditingController();
  final _sizeAmount = TextEditingController();
  final _barcode = TextEditingController();
  final _pelletSize = TextEditingController();
  final _notes = TextEditingController();
  final List<_IngredientRow> _ingredients = [];
  String? _form;
  String? _sizeUnit;

  /// Where it is, with how many in each place. On Add, the new ones.
  List<Stock> _places = [];

  /// On Add, the place whose slot was suggested ("next free"), until the
  /// user picks one.
  int? _suggestedSlot;

  /// On Add, whether the user has chosen where it goes. A location they
  /// started from counts, with the slot suggested in it; the last location
  /// used does not, so Save asks.
  bool _whereChosen = true;

  /// No locations were set up at Save, so none was asked for.
  bool _noLocationsYet = false;

  /// The last location used, highlighted when asking where.
  String? _lastLocationId;

  /// Save as a new product even though it matches one already owned.
  bool _asNew = false;
  List<String> _tags = [];
  bool _showMore = false;
  DraftSource? _source;
  String? _potencyError;
  String? _ingredientError;
  String? _nameError;
  bool _saving = false;

  /// The form as it was opened (or last saved, with Save and add another),
  /// to tell whether Cancel would lose anything.
  String? _baseline;

  bool get _isEdit => widget.productId != null;

  /// Everything the form holds, as one value to compare.
  String _snapshot() => [
    _kind.name,
    for (final c in [
      _name,
      _potency,
      _strength,
      _maker,
      _sizeAmount,
      _barcode,
      _pelletSize,
      _notes,
    ])
      c.text.trim(),
    _form,
    _sizeUnit,
    _tags.join(','),
    for (final p in _places) '${p.locationId}/${p.slot}/${p.count}',
    for (final row in _ingredients)
      '${row.name.text.trim()}/${row.potency.text.trim()}',
  ].join('|');

  bool get _changed => _baseline != null && _snapshot() != _baseline;

  /// Cancel, or a back gesture: asks first when something would be lost.
  /// Adds a maker's kit instead: a case of its own, filled. With nothing
  /// typed here, Add closes and the kit's case opens in its place; with
  /// something typed, it stays, so nothing is lost.
  Future<void> _addKit() async {
    final router = GoRouter.of(context);
    final start = ref.read(locationTreeProvider)[widget.request.locationId];
    final location = await addMakerKit(
      context,
      ref,
      // A case holds slots, not locations.
      parentId: start == null || start.isCase ? null : start.id,
      open: false,
    );
    if (location == null || !mounted || _changed) return;
    router.pop();
    // On iPad, beside the Locations list.
    if (SplitList.active == null) {
      unawaited(router.push('/places/${location.id}'));
    } else {
      router.go('/places/${location.id}');
    }
  }

  Future<void> _cancel() async {
    if (_changed) {
      final discard = await confirm(
        context,
        title: 'Discard changes?',
        action: 'Discard',
        cancelLabel: 'Keep editing',
        destructive: true,
      );
      if (!discard || !mounted) return;
    }
    context.pop();
  }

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
      _lastLocationId = defaults.locationId;
      final from = widget.request.locationId;
      _places = [Stock(locationId: from, slot: widget.request.slot)];
      // A location started from is chosen, and so is the slot shown for
      // it (Slot 14 · next free): Save takes what the form shows.
      if (from == null) {
        _whereChosen = false;
      } else if (widget.request.slot == null) {
        _suggestSlot();
      }
      final draft = widget.request.draft;
      if (draft != null) _applyDraft(draft);
    }
    if (!mounted) return;
    setState(() => _loading = false);
    _baseline = _snapshot();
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
    _places = [...p.places];
    _barcode.text = p.barcode ?? '';
    _notes.text = p.notes ?? '';
    _tags = [...p.tags];
    _setIngredients(p.ingredients);
    _showMore = p.barcode != null || p.pelletSize != null;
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
    // Only when the form names one formula: with two in it (Newton's
    // 15X and 20X liquids) the user's choice stays.
    final fitting = formulas.where((c) => c.comesAs(_form)).toList();
    if (fitting.length != 1) return;
    final target = fitting.single;
    if (_isFormula(target)) return;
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
    if (draft.pelletSize != null) {
      _pelletSize.text = draft.pelletSize!;
      _showMore = true;
    }
    if (draft.barcode != null) {
      _barcode.text = draft.barcode!;
      _showMore = true;
    }
    if (draft.ingredients.isNotEmpty || draft.kind == ProductKind.combination) {
      _setIngredients(draft.ingredients);
    }
    _source = draft.source == DraftSource.typed ? _source : draft.source;
  }

  /// On Add, a case place starts on its next free slot ("Slot 14 · next
  /// free"). A full case has none: saving asks for a slot to share.
  void _suggestSlot() {
    _suggestedSlot = null;
    if (_places.isEmpty) return;
    final first = _places.first;
    final location = ref.read(locationTreeProvider)[first.locationId];
    if (location == null || !location.isCase) return;
    final products = ref.read(productsProvider).value ?? const [];
    final free = nextFreeSlot(location, products);
    _places[0] = Stock(
      locationId: first.locationId,
      slot: free,
      count: first.count,
    );
    if (free != null) _suggestedSlot = 0;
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
      _barcode,
      _pelletSize,
      _notes,
    ]) {
      c.dispose();
    }
    for (final row in _ingredients) {
      row.dispose();
    }
    _scroll.dispose();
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

  /// The product as entered, or null when something must be fixed first.
  /// With [report] false nothing is flagged: for the match banner.
  Product? _build({bool report = true}) {
    final now = ref.read(clockProvider)();
    var name = tidy(_name.text);
    final ingredients = <Ingredient>[];
    for (final row in _ingredients) {
      final remedy = tidy(row.name.text);
      if (remedy.isEmpty) continue;
      final potencies = Potency.tryParseList(row.potency.text);
      if (_kind == ProductKind.combination && potencies == null) {
        if (!report) return null;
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
    if (report && _ingredientError != null) {
      setState(() => _ingredientError = null);
    }
    if (name.isEmpty &&
        _kind == ProductKind.combination &&
        ingredients.isNotEmpty) {
      name = ingredients.map((i) => i.name).join(' + ');
    }
    if (name.isEmpty) {
      if (!report) return null;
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

    final original = _original;
    final product = Product(
      id: original?.id ?? 'new',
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
      lastPlace: original?.lastPlace,
      barcode: text(_barcode)?.replaceAll(RegExp(r'\D'), ''),
      notes: text(_notes),
      tags: _tags,
      reorder: original?.reorder ?? ReorderState.none,
      toBuyNote: original?.toBuyNote,
      createdAt: original?.createdAt ?? now,
      updatedAt: now,
    );
    return withPlaces(product, _places, now);
  }

  /// On Add, the product already owned that this is (see matchingProduct),
  /// unless the user chose to save it as a new one.
  Product? _match() {
    if (_isEdit || _asNew) return null;
    final candidate = _build(report: false);
    if (candidate == null) return null;
    return matchingProduct(
      ref.read(productsProvider).value ?? const [],
      candidate,
    );
  }

  /// On Add, asks where it goes unless the user has chosen: the location,
  /// with the last one used highlighted, and No location a choice.
  Future<bool> _confirmWhere() async {
    if (_isEdit || _whereChosen || _places.isEmpty) return true;
    final first = _places.first;
    // No locations set up yet: No location is the only answer, so it is
    // not asked, only said.
    if (first.locationId == null &&
        ref.read(locationTreeProvider).roots.isEmpty) {
      _whereChosen = true;
      _noLocationsYet = true;
      return true;
    }
    final picked = await pickPlace(
      context,
      ref,
      current: _lastLocationId,
      title: 'Where is it?',
    );
    if (picked == null || !mounted) return false;
    setState(() {
      _places[0] = picked.withCount(first.count);
      _whereChosen = true;
      _suggestedSlot = null;
    });
    return true;
  }

  /// A place in a full case has no slot yet: asks for one to share.
  Future<bool> _fillMissingSlots() async {
    final tree = ref.read(locationTreeProvider);
    for (final (index, stock) in _places.indexed) {
      final location = tree[stock.locationId];
      if (location == null || !location.isCase || stock.slot != null) continue;
      final slot = await askSlot(context, ref, location.id);
      if (slot == null || !mounted) return false;
      setState(() {
        _places[index] = Stock(
          locationId: stock.locationId,
          slot: slot,
          count: stock.count,
        );
        if (_suggestedSlot == index) _suggestedSlot = null;
      });
    }
    return true;
  }

  Future<void> _save({bool another = false}) async {
    if (_saving) return;
    if (_build() == null) return;
    if (!await _confirmWhere() || !mounted) return;
    if (!await _fillMissingSlots() || !mounted) return;
    final built = _build();
    if (built == null) return;
    setState(() => _saving = true);
    final service = ref.read(inventoryServiceProvider);
    final repo = ref.read(repositoryProvider);
    try {
      if (_isEdit) {
        await service.updateProduct(built, openedAs: _original);
        if (mounted) context.pop();
        return;
      }
      final existing = _match();
      if (existing != null) {
        // Adds to what the user has: the new places, and any barcode,
        // tags or notes it did not have yet.
        final merged = existing.copyWith(
          barcode: () => existing.barcode ?? built.barcode,
          tags: {...existing.tags, ...built.tags}.toList(),
          notes: () => existing.notes ?? built.notes,
        );
        final saved = await service.addToExisting(merged, built.places);
        if (!mounted) return;
        showMessage(
          context,
          _noLocationsYet
              ? '${saved.title} · ${saved.quantity} in all. $noLocationsYetNote'
              : '${saved.title} · ${saved.quantity} in all',
        );
        if (another) {
          _startAnother();
        } else {
          context.pop();
        }
        return;
      }
      final adding = built.copyWith(id: service.newId());
      final added = await addWithPaywall(
        context,
        ({partial = false}) => service.addProducts([adding], partial: partial),
      );
      if (added == null || !mounted) return;
      await saveEntryDefaults(
        repo,
        EntryDefaults(
          maker: adding.maker,
          form: adding.form,
          locationId: _places.firstOrNull?.locationId,
        ),
      );
      if (!mounted) return;
      showMessage(
        context,
        _noLocationsYet
            ? 'Saved ${adding.title}. $noLocationsYetNote'
            : 'Saved ${[adding.title, if (_places.firstOrNull?.slot case final slot?) 'Slot $slot'].join(' · ')}.',
      );
      if (another) {
        _startAnother();
      } else {
        context.pop();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Keeps what a run of entries shares (kind, brand, form, size, place)
  /// and clears what each product has of its own. A case moves to the next
  /// free slot.
  void _startAnother() {
    setState(() {
      _name.clear();
      _potency.clear();
      _strength.clear();
      _barcode.clear();
      _notes.clear();
      _asNew = false;
      _source = null;
      _setIngredients(const []);
      _places = [Stock(locationId: _places.firstOrNull?.locationId)];
      // The next free slot, as shown, is where the next one goes: Save
      // does not ask again.
      _suggestSlot();
      _whereChosen = true;
    });
    _baseline = _snapshot();
    // Back to the top, where the next name goes.
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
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
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancel();
      },
      child: _scaffold(context, colors),
    );
  }

  Widget _scaffold(BuildContext context, PasColorTokens colors) {
    const side = EdgeInsets.symmetric(horizontal: PasSpacing.page);
    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit product' : 'Add product'),
        leading: TextButton(
          key: const ValueKey('cancel'),
          onPressed: _cancel,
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
          controller: _scroll,
          padding: const EdgeInsets.only(
            top: PasSpacing.compact,
            bottom: PasSpacing.section,
          ),
          children: [
            if (!_isEdit) ...[
              Padding(
                padding: side,
                child: Row(
                  children: [
                    Expanded(
                      child: _StartTile(
                        key: const ValueKey('scan'),
                        icon: Icons.qr_code_scanner,
                        label: 'Scan barcode',
                        onTap: _scan,
                      ),
                    ),
                    const SizedBox(width: PasSpacing.compact),
                    Expanded(
                      child: _StartTile(
                        key: const ValueKey('read-label'),
                        icon: Icons.document_scanner_outlined,
                        label: 'Read label',
                        onTap: _readLabel,
                      ),
                    ),
                    // Not into a slot: that is one product.
                    if (widget.request.slot == null) ...[
                      const SizedBox(width: PasSpacing.compact),
                      Expanded(
                        child: _StartTile(
                          key: const ValueKey('add-kit-tile'),
                          icon: Icons.grid_view_rounded,
                          label: 'Add kit',
                          onTap: _addKit,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: PasSpacing.comfortable),
            ],
            if (_source != null)
              Padding(padding: side, child: _SourceNote(_source!)),
            Padding(
              padding: side,
              child: PasSegmentedControl<ProductKind>(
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
            ),
            ..._whatSections(),
            FormSection(
              title: 'Details',
              rows: [
                FormRow(label: 'Brand', child: _makerField()),
                FormRow(
                  key: const ValueKey('form-more'),
                  label: 'Form',
                  onTap: _chooseForm,
                  child: RowValue(_form),
                ),
                _sizeRow(),
              ],
            ),
            _whereFields(),
            FormSection(title: 'More', rows: _moreRows()),
            if (!_isEdit) ...[
              const SizedBox(height: PasSpacing.generous),
              Padding(
                padding: side,
                child: MainButton(
                  key: const ValueKey('save-add-another'),
                  onPressed: _saving ? null : () => _save(another: true),
                  child: const Text('Save and add another'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// A line in red under a section: what to fix.
  Widget _error(String text) => Padding(
    padding: const EdgeInsets.only(top: PasSpacing.tight),
    child: Text(
      text,
      style: PasTypography.bodySmall.copyWith(color: context.pasColors.error),
    ),
  );

  List<Widget> _whatSections() {
    final ownNames = ref.watch(ownNamesProvider);
    final ownCombinations = ref.watch(ownCombinationNamesProvider);
    final makers = {...ref.watch(ownMakersProvider), ...knownMakers}.toList();
    final ownPotencies = _ownPotencies(
      ref.watch(productsProvider).value ?? const [],
    );
    final colors = context.pasColors;
    final nameError = _nameError == null ? null : _error(_nameError!);

    switch (_kind) {
      case ProductKind.single:
        return [
          FormSection(
            title: 'Remedy',
            rows: [
              // The name, and under it, lined up with the value, an offer
              // to make it a combination: where the eye is while typing.
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FormRow(
                    label: 'Name',
                    child: RemedyNameField(
                      key: const ValueKey('name'),
                      inRow: true,
                      controller: _name,
                      ownNames: ownNames,
                      combinationNames: ownCombinations,
                      makers: makers,
                      hint: 'e.g. arn 200',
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
                        if (draft.potency != null) {
                          _potency.text = draft.potency!.label;
                        }
                        if (draft.maker != null) _maker.text = draft.maker!;
                      }),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(
                      left: FormRow.valueInset - PasSpacing.compact,
                    ),
                    child: _NotARemedyNote(
                      name: _name,
                      form: _form,
                      ownNames: ownNames,
                      onCombination: (known) => setState(() {
                        // Done with the name: its suggestions close rather than
                        // hang over the remedies (and Save) as the page moves.
                        FocusScope.of(context).unfocus();
                        if (known != null) {
                          final chosen = _form;
                          _applyDraft(known.draft);
                          if (chosen != null) _form = chosen;
                        } else {
                          _kind = ProductKind.combination;
                        }
                      }),
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FormRow(
                    label: 'Potency',
                    child: RowTextField(
                      key: const ValueKey('potency'),
                      controller: _potency,
                      placeholder: 'e.g. 30C, 6X, 1M',
                      autocorrect: false,
                      enableSuggestions: false,
                      textCapitalization: TextCapitalization.characters,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      FormRow.valueInset,
                      0,
                      PasSpacing.comfortable,
                      PasSpacing.standard,
                    ),
                    child: Wrap(
                      spacing: PasSpacing.compact,
                      runSpacing: PasSpacing.compact,
                      children: [
                        for (final label in potencyChips)
                          ChoiceChip(
                            label: Text(label),
                            // Small, as iOS's: two rows fit beside the labels.
                            showCheckmark: false,
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            selected:
                                Potency.tryParse(_potency.text) ==
                                Potency.tryParse(label),
                            onSelected: (_) =>
                                setState(() => _potency.text = label),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
            footer: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ?nameError,
                if (_potencyError != null) _error(_potencyError!),
              ],
            ),
          ),
        ];
      case ProductKind.combination:
        return [
          FormSection(
            title: 'Combination',
            rows: [
              FormRow(
                label: 'Name',
                child: RemedyNameField(
                  key: const ValueKey('name'),
                  inRow: true,
                  controller: _name,
                  hint: 'e.g. ColdCalm, Traumeel',
                  remedies: false,
                  combinations: true,
                  quickEntry: false,
                  onDraft: (draft) => setState(() {
                    _nameError = null;
                    _applyKnownCombination(draft);
                  }),
                ),
              ),
            ],
            footer: nameError,
          ),
          FormSection(
            title: 'Remedies (optional)',
            rows: [
              for (final (index, row) in _ingredients.indexed)
                Padding(
                  padding: const EdgeInsets.only(left: PasSpacing.comfortable),
                  child: Row(
                    children: [
                      Expanded(
                        key: ValueKey('ingredient-name-$index'),
                        flex: 3,
                        // "arn 30" offers Arnica montana 30C, filling the
                        // potency too; any potency can still be typed.
                        child: RemedyNameField(
                          key: ValueKey(row),
                          inRow: true,
                          controller: row.name,
                          ownNames: ownNames,
                          makers: const [],
                          hint: 'Remedy ${index + 1}',
                          onDraft: (draft) {
                            if (draft.potency case final potency?) {
                              row.potency.text = potency.label;
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: PasSpacing.compact),
                      Expanded(
                        flex: 2,
                        child: PotencyAutocomplete(
                          key: ValueKey('ingredient-potency-$index'),
                          controller: row.potency,
                          own: ownPotencies,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove',
                        icon: Icon(
                          Icons.remove_circle_outline,
                          color: colors.conclusionText,
                        ),
                        onPressed: () => setState(() {
                          _ingredients.removeAt(index).dispose();
                        }),
                      ),
                    ],
                  ),
                ),
              AddRow(
                key: const ValueKey('add-ingredient'),
                label: 'Add a remedy',
                onTap: () => setState(() => _ingredients.add(_IngredientRow())),
              ),
            ],
            footer: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_ingredientError != null) _error(_ingredientError!),
                // A maker's list for another form than this bottle's
                // (Traumeel is listed only as an ointment): say so while it
                // is untouched.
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
                      padding: const EdgeInsets.only(top: PasSpacing.tight),
                      child: Text(
                        'This list is for ${formula.name} '
                        '${formula.form!.toLowerCase()}. Check it against '
                        'your label.',
                        key: const ValueKey('formula-other-form'),
                        style: PasTypography.bodySmall.copyWith(
                          color: context.aurum.half,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ];
      case ProductKind.other:
        return [
          FormSection(
            title: 'Product',
            rows: [
              FormRow(
                label: 'Name',
                child: RowTextField(
                  key: const ValueKey('name'),
                  controller: _name,
                  placeholder: 'e.g. Rescue Remedy',
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => setState(() => _nameError = null),
                ),
              ),
              FormRow(
                label: 'Strength',
                child: RowTextField(
                  controller: _strength,
                  placeholder: 'e.g. 1000 IU, 1:5',
                ),
              ),
            ],
            footer: nameError,
          ),
        ];
    }
  }

  Widget _makerField() {
    final makers = {...ref.watch(ownMakersProvider), ...knownMakers}.toList();
    return RowAutocomplete(
      key: const ValueKey('maker'),
      controller: _maker,
      suggestions: ref.watch(ownMakersProvider),
      catalog: makers,
      placeholder: 'e.g. Boiron',
    );
  }

  Future<void> _chooseForm() async {
    final picked = await _pickForm(
      context,
      quick: ref.read(quickFormsProvider),
      choices: ref.read(formChoicesProvider),
      value: _form,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _form = picked == _noForm ? null : picked;
      _matchFormulaToForm();
    });
  }

  Widget _sizeRow() {
    final colors = context.pasColors;
    return FormRow(
      label: 'Size',
      trailing: InkWell(
        key: const ValueKey('size-unit'),
        onTap: _chooseUnit,
        borderRadius: PasRadius.mediumRadius,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: PasSpacing.compact,
            vertical: PasSpacing.standard,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                unitLabel(_sizeUnit ?? 'g'),
                style: PasTypography.bodyLarge.copyWith(
                  color: colors.primaryAction,
                ),
              ),
              Icon(Icons.unfold_more, size: 18, color: colors.primaryAction),
            ],
          ),
        ),
      ),
      child: RowTextField(
        key: const ValueKey('size'),
        controller: _sizeAmount,
        placeholder: 'e.g. 4',
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
      ),
    );
  }

  /// Sentinel for the "Other…" entry; never saved.
  static const _otherUnit = '_other_';

  Future<void> _chooseUnit() async {
    final choices = ref.read(unitChoicesProvider);
    final current = _sizeUnit ?? 'g';
    final options = [
      ...choices,
      if (!choices.contains(current)) current,
      _otherUnit,
    ];
    final unit = await pickOne(
      context,
      options: options,
      selected: current,
      label: (u) => u == _otherUnit ? 'Other…' : unitLabel(u),
    );
    if (unit == null || !mounted) return;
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
  }

  Widget _whereFields() {
    final tree = ref.watch(locationTreeProvider);
    final colors = context.pasColors;
    // Rebuilt as the fields change, so the banner follows what is typed.
    return ListenableBuilder(
      listenable: Listenable.merge([
        _name,
        _potency,
        _strength,
        _maker,
        _sizeAmount,
        _pelletSize,
      ]),
      builder: (context, _) {
        ref.watch(productsProvider);
        final match = _match();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (match != null) ...[
              const SizedBox(height: PasSpacing.comfortable),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: PasSpacing.page,
                ),
                child: _MatchBanner(
                  onSaveAsNew: () => setState(() => _asNew = true),
                ),
              ),
            ],
            FormSection(
              title: _places.length > 1 ? 'Locations' : 'Location',
              card: PlaceRows(
                places: _places,
                hint: (index) => index == _suggestedSlot ? 'next free' : null,
                placeholder: (index) =>
                    index == 0 && !_whereChosen && _places[0].locationId == null
                    ? 'Choose a location'
                    : null,
                onTap: (index) async {
                  final stock = _places[index];
                  final picked = await pickPlace(
                    context,
                    ref,
                    current: stock.locationId ?? _lastLocationId,
                  );
                  if (picked == null) return;
                  setState(() {
                    _places[index] = picked.withCount(stock.count);
                    if (_suggestedSlot == index) _suggestedSlot = null;
                    if (index == 0) _whereChosen = true;
                  });
                },
                onCount: (index, count) => setState(
                  () => _places[index] = _places[index].withCount(count),
                ),
                lastRow: AddRow(
                  key: const ValueKey('another-place'),
                  label: 'Another location',
                  onTap: () async {
                    final picked = await pickPlace(context, ref);
                    if (picked == null) return;
                    setState(() => _places = [..._places, picked]);
                  },
                ),
              ),
              // What the matching product already holds, where.
              footer: match == null
                  ? null
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final stock in match.places)
                          Text(
                            '${placeLabel(tree, stock)} · ${stock.count}',
                            style: PasTypography.bodySmall.copyWith(
                              color: colors.conclusionText,
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }

  static const _pelletForms = {'Pellets', 'Globules'};

  List<Widget> _moreRows() {
    final colors = context.pasColors;
    return [
      FormRow(
        label: 'Notes',
        child: RowTextField(
          key: const ValueKey('notes'),
          controller: _notes,
          placeholder: 'Optional',
          textCapitalization: TextCapitalization.sentences,
          minLines: 1,
          maxLines: 6,
        ),
      ),
      FormRow(
        key: const ValueKey('tags'),
        label: 'Tags',
        onTap: _editTags,
        child: RowValue(_tags.isEmpty ? null : _tags.join(', ')),
      ),
      if (!_showMore)
        InkWell(
          key: const ValueKey('more-details'),
          onTap: () => setState(() => _showMore = true),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: PasSpacing.comfortable,
              vertical: PasSpacing.standard,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'More details',
                    style: PasTypography.bodyLarge.copyWith(
                      color: colors.primaryAction,
                    ),
                  ),
                ),
                Icon(Icons.expand_more, color: colors.primaryAction),
              ],
            ),
          ),
        )
      else ...[
        // Only for pellets and globules (#10, #20), or when one is already
        // entered, so nothing saved is hidden.
        if (_pelletForms.contains(_form) || _pelletSize.text.trim().isNotEmpty)
          FormRow(
            label: 'Pellet size',
            child: RowTextField(
              key: const ValueKey('pellet-size'),
              controller: _pelletSize,
              placeholder: 'e.g. #10',
            ),
          ),
        FormRow(
          label: 'Barcode',
          // Fills only the barcode: what is already entered stays.
          trailing: IconButton(
            key: const ValueKey('scan-barcode-only'),
            tooltip: 'Scan barcode',
            icon: Icon(Icons.qr_code_scanner, color: colors.primaryAction),
            onPressed: _scanBarcodeOnly,
          ),
          child: RowTextField(
            key: const ValueKey('barcode'),
            controller: _barcode,
            placeholder: 'Optional',
            keyboardType: TextInputType.number,
          ),
        ),
      ],
    ];
  }

  /// Tags in a sheet: typed, or chosen from the ones already used.
  Future<void> _editTags() => showTagSheet(
    context,
    title: 'Tags',
    inputKey: const ValueKey('tag-input'),
    selected: () => _tags,
    suggestions: ref.read(allTagsProvider),
    hint: 'e.g. travel, first aid',
    onAdd: (tag) => setState(() => _tags = {..._tags, tag}.toList()),
    onRemove: (tag) =>
        setState(() => _tags = _tags.where((t) => t != tag).toList()),
  );
}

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

/// "You have this": what is being added matches a product already owned,
/// and saving adds to it. The user can save it as a new product instead.
class _MatchBanner extends StatelessWidget {
  const _MatchBanner({required this.onSaveAsNew});

  final VoidCallback onSaveAsNew;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: PasSpacing.comfortable),
      child: Container(
        key: const ValueKey('match-banner'),
        padding: const EdgeInsets.all(PasSpacing.standard),
        decoration: BoxDecoration(
          color: colors.systemTint,
          borderRadius: PasRadius.mediumRadius,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'You have this',
              style: PasTypography.bodyLarge.copyWith(
                color: colors.evidenceText,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              'Saving adds to it.',
              style: PasTypography.bodySmall.copyWith(
                color: colors.evidenceText,
              ),
            ),
            TextButton(
              key: const ValueKey('save-as-new'),
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: onSaveAsNew,
              child: const Text('Save as new product instead'),
            ),
          ],
        ),
      ),
    );
  }
}

/// The most used forms as chips, the selected one among them, and More…
/// for every other form or a new one.
/// Asks for a product's form from [choices], the [quick] ones (the most
/// used) first, or one typed in ("Other…"). Returns [_noForm] to clear it,
/// or null if dismissed.
Future<String?> _pickForm(
  BuildContext context, {
  required List<String> quick,
  required List<String> choices,
  required String? value,
}) async {
  final first = [...quick, if (value != null && !quick.contains(value)) value];
  final rest = [
    for (final form in choices)
      if (!first.contains(form)) form,
  ];
  final colors = context.pasColors;
  final picked = await showSheet<String>(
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
                  for (final (i, form) in [...first, ...rest].indexed) ...[
                    if (i == first.length && rest.isNotEmpty)
                      Divider(height: 1, color: colors.divider),
                    ListTile(
                      title: Text(form),
                      trailing: form == value
                          ? Icon(Icons.check, color: colors.primaryAction)
                          : null,
                      onTap: () => Navigator.pop(context, form),
                    ),
                  ],
                  ListTile(
                    key: const ValueKey('form-other'),
                    leading: Icon(Icons.add, color: colors.primaryAction),
                    title: const Text('Other…'),
                    onTap: () => Navigator.pop(context, _otherForm),
                  ),
                  if (value != null)
                    ListTile(
                      key: const ValueKey('form-none'),
                      title: const Text('None'),
                      onTap: () => Navigator.pop(context, _noForm),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
  if (picked == null || !context.mounted) return null;
  if (picked != _otherForm) return picked;
  final typed = await askText(
    context,
    title: 'Form',
    hint: 'e.g. Suppositories',
    action: 'Use',
  );
  if (typed == null || tidy(typed).isEmpty) return null;
  // Capitalised like the built-in forms: "Suppositories".
  final text = tidy(typed);
  return matchChoice(text[0].toUpperCase() + text.substring(1), choices);
}

const _noForm = '\u0000none';

/// A start for a new product (Scan barcode, Read label): a white tile.
class _StartTile extends StatelessWidget {
  const _StartTile({
    required this.icon,
    required this.label,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Material(
      color: colors.elevatedSurface,
      shape: RoundedRectangleBorder(
        borderRadius: PasRadius.mediumRadius,
        side: BorderSide(color: colors.divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        // The icon over its label, as the action buttons on a contact
        // card: three fit across, and the form starts no lower.
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: PasSpacing.compact,
            vertical: PasSpacing.standard,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22, color: colors.primaryAction),
              const SizedBox(height: PasSpacing.tight),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: PasTypography.bodySmall.copyWith(
                  color: colors.primaryAction,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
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
      final choices = known == null ? const <KnownCombination>[] : _fits(known);
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const ValueKey('make-combination'),
          onPressed: () async {
            if (choices.length < 2) return onCombination(known);
            // More than one formula in this form: the user's label says
            // which, by its NDC or its potencies. Never one picked for them.
            final picked = await pickOne<KnownCombination>(
              context,
              title: 'Which is on your label?',
              options: choices,
              keyOf: (c) => ValueKey('formula-${c.ndcs.firstOrNull}'),
              label: (c) => [
                if (c.forms.isNotEmpty) c.forms.join(', '),
                if (c.ndcs.isNotEmpty) 'NDC ${c.ndcs.join(', ')}',
                knownCombinationPotencies(c),
              ].join(' · '),
            );
            if (picked != null) onCombination(picked);
          },
          icon: const Icon(Icons.workspaces_outline),
          label: Text(
            known == null
                ? 'Combination remedy'
                : choices.length > 1
                ? "Fill in ${known.name}'s remedies"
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

  /// The formulas of [known]'s name that fit: in the chosen form, or,
  /// with none chosen, [known] and any other in a form it shares.
  List<KnownCombination> _fits(KnownCombination known) {
    final formulas = knownCombinationFormulas(
      known.name,
    ).where((c) => c.maker == known.maker).toList();
    final inForm = form == null
        ? const <KnownCombination>[]
        : formulas.where((c) => c.comesAs(form)).toList();
    if (inForm.isNotEmpty) return inForm;
    return [
      for (final c in formulas)
        if (identical(c, known) ||
            c.forms.isEmpty ||
            known.forms.isEmpty ||
            c.forms.any(known.forms.contains))
          c,
    ];
  }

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

/// The potencies in the user's products, most used first: offered first
/// as a combination's potencies are typed.
List<String> _ownPotencies(List<Product> products) {
  final uses = <String, int>{};
  for (final product in products) {
    for (final potency in [
      ?product.potency,
      for (final i in product.ingredients) ?i.potency,
    ]) {
      uses[potency.label] = (uses[potency.label] ?? 0) + 1;
    }
  }
  return uses.keys.toList()..sort((a, b) => uses[b]!.compareTo(uses[a]!));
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
