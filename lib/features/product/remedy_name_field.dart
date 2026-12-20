import 'package:flutter/material.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../domain/combination_directory.dart';
import '../../domain/product.dart';
import '../../domain/product_draft.dart';
import '../../domain/quick_entry.dart';
import '../../domain/remedy_catalog.dart';
import '../common/form_rows.dart';

/// One suggestion: a remedy name, or a whole quick entry ("Arnica montana
/// 200C · Boiron") when the typed text held more than a name.
class NameSuggestion {
  const NameSuggestion.name(this.name) : draft = null, tag = null;
  const NameSuggestion.entry(ProductDraft this.draft, {this.tag}) : name = '';

  final String name;
  final ProductDraft? draft;

  /// What tells this combination from another of its name in the same
  /// form: its NDC, as printed on the label.
  final String? tag;

  bool get isCombination => draft?.kind == ProductKind.combination;

  String get label {
    final d = draft;
    if (d == null) return name;
    if (d.kind == ProductKind.combination) {
      // The form only where it changes the formula: HemCalm Ointment.
      final byForm = knownCombinationFormulas(d.name).length > 1;
      return [
        d.name,
        ?d.maker,
        if (byForm) ?d.form,
        '${d.ingredients.length} remedies',
        ?tag,
      ].join(' · ');
    }
    return [
      if (d.potency == null) d.name else '${d.name} ${d.potency!.label}',
      ?d.maker,
    ].join(' · ');
  }
}

/// A remedy name field that understands abbreviations ("nux-v", "arn") and
/// quick entry ("arn 200 boi"), and suggests the user's own names first.
class RemedyNameField extends StatefulWidget {
  const RemedyNameField({
    required this.controller,
    required this.onDraft,
    this.onName,
    this.markOwned = false,
    this.ownNames = const [],
    this.combinationNames = const {},
    this.makers = knownMakers,
    this.label = 'Remedy',
    this.hint = 'Name or abbreviation, e.g. arn 200',
    this.autofocus = false,
    this.quickEntry = true,
    this.remedies = true,
    this.combinations = false,
    this.inRow = false,
    super.key,
  });

  final TextEditingController controller;

  /// Called when a whole quick entry is chosen, so the form can fill the
  /// potency and maker as well as the name.
  final ValueChanged<ProductDraft> onDraft;

  /// Called when a remedy name alone is chosen; without it, choosing a name
  /// only fills the field.
  final ValueChanged<String>? onName;

  /// Ticks the names the user already has.
  final bool markOwned;
  final List<String> ownNames;

  /// Which of [ownNames] are the user's combination products: suggested
  /// after the single remedies, as the combinations Aurum knows are.
  final Set<String> combinationNames;
  final List<String> makers;
  final String label;
  final String hint;
  final bool autofocus;
  final bool quickEntry;

  /// Whether to suggest remedy names.
  final bool remedies;

  /// Whether to suggest known combination products (ColdCalm, Traumeel),
  /// which fill in their remedies when chosen.
  final bool combinations;

  /// Drawn as the value of a [FormRow], with no box of its own: the row
  /// says what it is, and [hint] shows while it is empty.
  final bool inRow;

  @override
  State<RemedyNameField> createState() => _RemedyNameFieldState();
}

class _RemedyNameFieldState extends State<RemedyNameField> {
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  List<NameSuggestion> _options(String text) {
    final query = text.trim();
    if (query.isEmpty) return const [];
    // Single remedies first, then combination products: "arni" offers
    // Arnica montana before Arnicare.
    final combinations = <NameSuggestion>[
      if (widget.combinations)
        for (final combination in searchKnownCombinations(query))
          NameSuggestion.entry(
            combination.draft,
            tag: knownCombinationTag(combination),
          ),
    ];
    if (!widget.remedies) return combinations;
    final singles = <NameSuggestion>[];
    if (widget.quickEntry && query.contains(' ')) {
      final draft = parseQuickEntry(
        query,
        makers: widget.makers,
        ownedNames: widget.ownNames,
        combinationNames: widget.combinationNames,
      );
      if (draft.potency != null || draft.maker != null) {
        singles.add(NameSuggestion.entry(draft));
      }
    }
    final names = searchRemedyNames(
      query,
      extraNames: widget.ownNames,
      preferred: widget.ownNames.toSet(),
      combinations: widget.combinationNames,
      limit: 8,
    );
    final offered = {for (final c in combinations) c.draft!.name.toLowerCase()};
    for (final name in names) {
      if (name == query) continue;
      final isCombination =
          widget.combinationNames.contains(name) ||
          knownCombinationWritten(name) != null;
      if (!isCombination) {
        singles.add(NameSuggestion.name(name));
      } else if (offered.add(name.toLowerCase())) {
        combinations.add(NameSuggestion.name(name));
      }
    }
    return [...singles, ...combinations];
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    // A tap anywhere but a text field or the suggestions closes them (see
    // RowAutocomplete).
    return TextFieldTapRegion(
      onTapOutside: (_) => _focusNode.unfocus(),
      child: RawAutocomplete<NameSuggestion>(
        textEditingController: widget.controller,
        focusNode: _focusNode,
        displayStringForOption: (option) => option.draft?.name ?? option.name,
        optionsBuilder: (value) => _options(value.text),
        onSelected: (option) {
          final draft = option.draft;
          if (draft != null) {
            widget.onDraft(draft);
          } else {
            widget.onName?.call(option.name);
          }
        },
        fieldViewBuilder: (context, textController, focusNode, onSubmitted) =>
            widget.inRow
            ? RowTextField(
                controller: textController,
                focusNode: focusNode,
                placeholder: widget.hint,
                autofocus: widget.autofocus,
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: TextCapitalization.sentences,
                onSubmitted: (_) => onSubmitted(),
              )
            : PasTextField(
                controller: textController,
                focusNode: focusNode,
                label: widget.label,
                hintText: widget.hint,
                autofocus: widget.autofocus,
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: TextCapitalization.sentences,
                onSubmitted: (_) => onSubmitted(),
              ),
        optionsViewBuilder: (context, onSelected, options) => Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 6,
            color: colors.elevatedSurface,
            borderRadius: PasRadius.mediumRadius,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280, maxWidth: 520),
              child: ListView(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                children: [
                  for (final option in options)
                    InkWell(
                      onTap: () => onSelected(option),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: PasSpacing.comfortable,
                          vertical: PasSpacing.standard,
                        ),
                        child: Row(
                          children: [
                            if (option.draft != null) ...[
                              Icon(
                                option.isCombination
                                    ? Icons.workspaces_outline
                                    : Icons.bolt,
                                size: 18,
                                color: colors.primaryAction,
                              ),
                              const SizedBox(width: PasSpacing.compact),
                            ],
                            Expanded(
                              child: Text(
                                option.label,
                                key: ValueKey('suggestion-${option.label}'),
                                style: PasTypography.bodyStandard.copyWith(
                                  color: colors.evidenceText,
                                  fontWeight: option.draft != null
                                      ? FontWeight.w600
                                      : null,
                                ),
                              ),
                            ),
                            if (widget.markOwned &&
                                option.draft == null &&
                                widget.ownNames.contains(option.name))
                              Text(
                                'You have it',
                                style: PasTypography.caption.copyWith(
                                  color: colors.primaryAction,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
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
  }
}
