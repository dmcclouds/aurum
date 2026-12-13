import 'package:flutter/material.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../domain/product_draft.dart';
import '../../domain/quick_entry.dart';
import '../../domain/remedy_catalog.dart';

/// One suggestion: a remedy name, or a whole quick entry ("Arnica montana
/// 200C · Boiron") when the typed text held more than a name.
class NameSuggestion {
  const NameSuggestion.name(this.name) : draft = null;
  const NameSuggestion.entry(ProductDraft this.draft) : name = '';

  final String name;
  final ProductDraft? draft;

  String get label {
    final d = draft;
    if (d == null) return name;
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
    this.ownNames = const [],
    this.makers = knownMakers,
    this.label = 'Remedy',
    this.hint = 'Name or abbreviation, e.g. arn 200',
    this.autofocus = false,
    this.quickEntry = true,
    super.key,
  });

  final TextEditingController controller;

  /// Called when a whole quick entry is chosen, so the form can fill the
  /// potency and maker as well as the name.
  final ValueChanged<ProductDraft> onDraft;
  final List<String> ownNames;
  final List<String> makers;
  final String label;
  final String hint;
  final bool autofocus;
  final bool quickEntry;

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
    final result = <NameSuggestion>[];
    if (widget.quickEntry && query.contains(' ')) {
      final draft = parseQuickEntry(
        query,
        makers: widget.makers,
        ownedNames: widget.ownNames,
      );
      if (draft.potency != null || draft.maker != null) {
        result.add(NameSuggestion.entry(draft));
      }
    }
    final names = searchRemedyNames(
      query,
      extraNames: widget.ownNames,
      preferred: widget.ownNames.toSet(),
      limit: 8,
    );
    for (final name in names) {
      if (name != query) result.add(NameSuggestion.name(name));
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return RawAutocomplete<NameSuggestion>(
      textEditingController: widget.controller,
      focusNode: _focusNode,
      displayStringForOption: (option) => option.draft?.name ?? option.name,
      optionsBuilder: (value) => _options(value.text),
      onSelected: (option) {
        final draft = option.draft;
        if (draft != null) widget.onDraft(draft);
      },
      fieldViewBuilder: (context, textController, focusNode, onSubmitted) =>
          PasTextField(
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
                              Icons.bolt,
                              size: 18,
                              color: colors.primaryAction,
                            ),
                            const SizedBox(width: PasSpacing.compact),
                          ],
                          Expanded(
                            child: Text(
                              option.label,
                              style: PasTypography.bodyStandard.copyWith(
                                color: colors.evidenceText,
                                fontWeight: option.draft != null
                                    ? FontWeight.w600
                                    : null,
                              ),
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
    );
  }
}
