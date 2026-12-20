import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/theme.dart';
import '../../domain/potency.dart';
import 'widgets.dart';

/// A form in sections, as iOS Settings and Contacts lay one out: a small
/// heading over a card of rows. [footer] is a line under the card.
class FormSection extends StatelessWidget {
  const FormSection({
    this.rows = const [],
    this.card,
    this.title,
    this.footer,
    this.trailing,
    super.key,
  });

  final String? title;

  /// Beside the title, at the right: a small action such as Select all.
  final Widget? trailing;
  final List<Widget> rows;

  /// A card of its own in place of [rows]: one that is already a
  /// [CardList], such as a product's places.
  final Widget? card;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title case final title?)
          FormCaption(title, trailing: trailing)
        else
          const SizedBox(height: PasSpacing.comfortable),
        card ?? CardList(children: rows),
        if (footer case final footer?)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PasSpacing.page + PasSpacing.comfortable,
              PasSpacing.tight,
              PasSpacing.page,
              0,
            ),
            child: footer,
          ),
      ],
    );
  }
}

/// A [FormSection]'s heading, also used alone over chips: small capitals,
/// read as a heading by VoiceOver, with an action beside it if any.
class FormCaption extends StatelessWidget {
  const FormCaption(this.title, {this.trailing, super.key});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        PasSpacing.page + PasSpacing.comfortable,
        PasSpacing.comfortable,
        trailing == null
            ? PasSpacing.page
            : PasSpacing.page - PasSpacing.compact,
        PasSpacing.tight,
      ),
      child: Row(
        children: [
          Expanded(
            // A heading to VoiceOver, as iOS reads a group's title.
            child: Semantics(
              header: true,
              child: Text(
                title.toUpperCase(),
                style: PasTypography.caption.copyWith(
                  color: colors.conclusionText,
                  letterSpacing: 0.3,
                ),
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// A row in a [FormSection]: its label on the left, in one column so the
/// values line up, and the value (usually a [RowTextField]) on the right.
class FormRow extends StatelessWidget {
  const FormRow({
    required this.label,
    required this.child,
    this.trailing,
    this.onTap,
    super.key,
  });

  final String label;
  final Widget child;
  final Widget? trailing;

  /// For a row that opens a choice: the whole row is the button.
  final VoidCallback? onTap;

  /// Wide enough for "Pellet size" at the default text size.
  static const labelWidth = 104.0;

  /// Where a row's value starts: under it go a value's extras (the
  /// potency chips).
  static const valueInset = PasSpacing.comfortable + labelWidth;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: PasSpacing.comfortable),
        child: Row(
          children: [
            SizedBox(
              width: labelWidth,
              child: Text(
                label,
                style: PasTypography.bodyLarge.copyWith(
                  color: colors.evidenceText,
                ),
              ),
            ),
            Expanded(child: child),
            ?trailing,
          ],
        ),
      ),
    );
    return onTap == null ? row : InkWell(onTap: onTap, child: row);
  }
}

/// A value shown in a [FormRow] that opens a choice: the value, or a grey
/// placeholder, and a chevron.
class RowValue extends StatelessWidget {
  const RowValue(this.value, {this.placeholder = 'None', super.key});

  final String? value;
  final String placeholder;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Row(
      children: [
        Expanded(
          child: Text(
            value ?? placeholder,
            style: PasTypography.bodyLarge.copyWith(
              color: value == null
                  ? colors.conclusionText
                  : colors.evidenceText,
            ),
          ),
        ),
        Icon(Icons.chevron_right, color: colors.conclusionText),
      ],
    );
  }
}

/// A text field drawn as the value of a [FormRow]: no box of its own, as
/// the card is the box.
class RowTextField extends StatelessWidget {
  const RowTextField({
    required this.controller,
    this.placeholder,
    this.focusNode,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.autofocus = false,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.minLines,
    this.maxLines = 1,
    this.onChanged,
    this.onSubmitted,
    this.clearable = false,
    super.key,
  });

  /// Shows iOS's clear button (a grey ⓧ) while editing it with text in it.
  final bool clearable;

  final TextEditingController controller;
  final String? placeholder;
  final FocusNode? focusNode;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final bool autofocus;
  final bool autocorrect;
  final bool enableSuggestions;
  final int? minLines;
  final int maxLines;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return CupertinoTextField(
      controller: controller,
      focusNode: focusNode,
      placeholder: placeholder,
      placeholderStyle: PasTypography.bodyLarge.copyWith(
        color: colors.conclusionText,
      ),
      style: PasTypography.bodyLarge.copyWith(color: colors.evidenceText),
      cursorColor: colors.primaryAction,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      autofocus: autofocus,
      autocorrect: autocorrect,
      enableSuggestions: enableSuggestions,
      minLines: minLines,
      maxLines: maxLines,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      clearButtonMode: clearable
          ? OverlayVisibilityMode.editing
          : OverlayVisibilityMode.never,
      clearButtonSemanticLabel: 'Clear',
      padding: const EdgeInsets.symmetric(vertical: 13),
      decoration: null,
    );
  }
}

/// A [RowTextField] offering what it may hold as the user types: their own
/// [suggestions] (all of them on focus, when empty), then matches from
/// [catalog]. Typing something new is fine: it only suggests.
class RowAutocomplete extends StatefulWidget {
  const RowAutocomplete({
    required this.controller,
    required this.suggestions,
    this.catalog = const [],
    this.placeholder,
    this.maxOptions = 8,
    super.key,
  });

  final TextEditingController controller;
  final List<String> suggestions;
  final List<String> catalog;
  final String? placeholder;
  final int maxOptions;

  @override
  State<RowAutocomplete> createState() => _RowAutocompleteState();
}

class _RowAutocompleteState extends State<RowAutocomplete> {
  final _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_showAllOnEmptyFocus);
  }

  /// Focusing an empty field lists the user's own: a change of text is
  /// what asks the options again, so it makes one and takes it back.
  void _showAllOnEmptyFocus() {
    final controller = widget.controller;
    if (!_focusNode.hasFocus || controller.text.isNotEmpty) return;
    controller.value = const TextEditingValue(
      text: ' ',
      selection: TextSelection.collapsed(offset: 1),
    );
    controller.value = const TextEditingValue(
      text: '',
      selection: TextSelection.collapsed(offset: 0),
    );
  }

  @override
  void dispose() {
    _focusNode.removeListener(_showAllOnEmptyFocus);
    _focusNode.dispose();
    super.dispose();
  }

  List<String> _options(String text) {
    final query = text.trim().toLowerCase();
    if (query.isEmpty) {
      return widget.suggestions.take(widget.maxOptions).toList();
    }
    final seen = <String>{};
    final own = [
      for (final s in widget.suggestions)
        if (s.toLowerCase().contains(query) && seen.add(s.toLowerCase())) s,
    ];
    final prefix = <String>[];
    final contains = <String>[];
    for (final entry in widget.catalog) {
      final lower = entry.toLowerCase();
      if (!lower.contains(query) || !seen.add(lower)) continue;
      (lower.startsWith(query) ? prefix : contains).add(entry);
    }
    final all = [...own, ...prefix, ...contains];
    // What is typed exactly needs no suggesting.
    if (all.length == 1 && all.single.toLowerCase() == query) return const [];
    return all.take(widget.maxOptions).toList();
  }

  @override
  Widget build(BuildContext context) {
    // A tap anywhere but a text field or the suggestions ends editing, so
    // they close: iOS keeps the focus on a tap elsewhere (a row that opens
    // a sheet, a chip, a scroll), which left them open over the form.
    return TextFieldTapRegion(
      onTapOutside: (_) => _focusNode.unfocus(),
      child: RawAutocomplete<String>(
        textEditingController: widget.controller,
        focusNode: _focusNode,
        optionsBuilder: (value) => _options(value.text),
        fieldViewBuilder: (context, controller, focusNode, onSubmitted) =>
            RowTextField(
              controller: controller,
              focusNode: focusNode,
              placeholder: widget.placeholder,
              textCapitalization: TextCapitalization.words,
              onSubmitted: (_) => onSubmitted(),
            ),
        optionsViewBuilder: (context, onSelected, options) =>
            RowOptions(options: options.toList(), onSelected: onSelected),
      ),
    );
  }
}

/// A potency field that offers potencies as they are typed: the user's own
/// first ([own]), then the usual ones. Several potencies, separated by
/// commas ("4X, 30X"), are offered one at a time. Anything else can be
/// typed.
class PotencyAutocomplete extends StatefulWidget {
  const PotencyAutocomplete({
    required this.controller,
    this.own = const [],
    this.placeholder = 'Potency',
    super.key,
  });

  final TextEditingController controller;
  final List<String> own;
  final String placeholder;

  @override
  State<PotencyAutocomplete> createState() => _PotencyAutocompleteState();
}

class _PotencyAutocompleteState extends State<PotencyAutocomplete> {
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  /// Whole field values: what is before the last comma, then a potency
  /// for the part being typed.
  List<String> _options(String text) {
    final cut = text.lastIndexOf(',');
    final before = cut < 0 ? '' : '${text.substring(0, cut).trim()}, ';
    final typed = (cut < 0 ? text : text.substring(cut + 1))
        .trim()
        .replaceAll(' ', '')
        .toUpperCase();
    if (typed.isEmpty) return const [];
    final seen = <String>{};
    final prefix = <String>[];
    final contains = <String>[];
    for (final label in [...widget.own, ...commonPotencies]) {
      final key = label.toUpperCase();
      if (!seen.add(key)) continue;
      if (key.startsWith(typed)) {
        prefix.add(label);
      } else if (key.contains(typed)) {
        contains.add(label);
      }
    }
    final all = [...prefix, ...contains];
    if (all.length == 1 && all.single.toUpperCase() == typed) return const [];
    return [for (final label in all.take(8)) '$before$label'];
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return TextFieldTapRegion(
      onTapOutside: (_) => _focusNode.unfocus(),
      child: RawAutocomplete<String>(
        textEditingController: widget.controller,
        focusNode: _focusNode,
        optionsBuilder: (value) => _options(value.text),
        fieldViewBuilder: (context, controller, focusNode, onSubmitted) =>
            RowTextField(
              controller: controller,
              focusNode: focusNode,
              placeholder: widget.placeholder,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.characters,
              onSubmitted: (_) => onSubmitted(),
            ),
        optionsViewBuilder: (context, onSelected, options) => RowOptions(
          options: options.toList(),
          onSelected: onSelected,
          // Only the potency being chosen, not the ones before it.
          row: (option) => Text(
            option.split(',').last.trim(),
            key: ValueKey('potency-option-${option.split(',').last.trim()}'),
            style: PasTypography.bodyStandard.copyWith(
              color: colors.evidenceText,
            ),
          ),
        ),
      ),
    );
  }
}

/// The suggestions under a field in a [FormRow].
class RowOptions<T extends Object> extends StatelessWidget {
  const RowOptions({
    required this.options,
    required this.onSelected,
    this.row,
    super.key,
  });

  final List<T> options;
  final ValueChanged<T> onSelected;

  /// How an option shows; by default its text.
  final Widget Function(T option)? row;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Align(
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
                    child:
                        row?.call(option) ??
                        Text(
                          '$option',
                          style: PasTypography.bodyStandard.copyWith(
                            color: colors.evidenceText,
                          ),
                        ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tags, or names like them, edited in a sheet opened from a [FormRow]:
/// typed, or chosen from [suggestions]. [selected] reads the current list,
/// as each change is passed on at once through [onAdd] and [onRemove].
Future<void> showTagSheet(
  BuildContext context, {
  required String title,
  required List<String> Function() selected,
  required ValueChanged<String> onAdd,
  required ValueChanged<String> onRemove,
  List<String> suggestions = const [],
  String? hint,
  String? label,
  String? submitTooltip,
  Key? inputKey,
  WidgetBuilder? footer,
  ChipThemeData? chips,
}) => showSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (context) => StatefulBuilder(
    builder: (context, setSheet) {
      Widget input = PasTagInput(
        key: inputKey,
        selected: selected(),
        suggestions: suggestions,
        hintText: hint,
        label: label ?? 'Add a tag',
        submitTooltip: submitTooltip ?? 'Add tag',
        onAdd: (value) {
          onAdd(value);
          setSheet(() {});
        },
        onRemove: (value) {
          onRemove(value);
          setSheet(() {});
        },
      );
      if (chips != null) input = ChipTheme(data: chips, child: input);
      return SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PasSheetHeader(
                title: title,
                trailingLabel: 'Done',
                onTrailing: () => Navigator.pop(context),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  PasSpacing.page,
                  0,
                  PasSpacing.page,
                  PasSpacing.generous,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [input, ?footer?.call(context)],
                ),
              ),
            ],
          ),
        ),
      );
    },
  ),
);

/// The last row of a section that adds one more: "+ Another location".
class AddRow extends StatelessWidget {
  const AddRow({
    required this.label,
    required this.onTap,
    this.inset = PasSpacing.comfortable,
    this.icon = Icons.add,
    super.key,
  });

  final String label;
  final VoidCallback onTap;

  /// Its symbol: + to add, or another for another action ("Group…").
  final IconData icon;

  /// Its left and right padding: none inside a card that pads its own.
  final double inset;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: inset,
          vertical: PasSpacing.standard,
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: colors.primaryAction),
            const SizedBox(width: PasSpacing.compact),
            Text(
              label,
              style: PasTypography.bodyLarge.copyWith(
                color: colors.primaryAction,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A row's icon on a small tile in its area's colour, as in iOS Settings:
/// gold for the inventory, Pro and data, teal for places and iCloud, plum
/// for protocols, grey for the rest.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, this.color, this.tint, {this.size = 30, super.key});

  IconTile.gold(
    BuildContext context,
    IconData icon, {
    double size = 30,
    Key? key,
  }) : this(
         icon,
         context.pasColors.primaryAction,
         context.aurum.inventoryTint,
         size: size,
         key: key,
       );

  IconTile.teal(
    BuildContext context,
    IconData icon, {
    double size = 30,
    Key? key,
  }) : this(
         icon,
         context.aurum.places,
         context.aurum.placesTint,
         size: size,
         key: key,
       );

  IconTile.plum(
    BuildContext context,
    IconData icon, {
    double size = 30,
    Key? key,
  }) : this(
         icon,
         context.aurum.protocols,
         context.aurum.protocolsTint,
         size: size,
         key: key,
       );

  IconTile.grey(
    BuildContext context,
    IconData icon, {
    double size = 30,
    Key? key,
  }) : this(
         icon,
         context.pasColors.conclusionText,
         context.pasColors.secondarySurface,
         size: size,
         key: key,
       );

  final IconData icon;
  final Color color;
  final Color tint;

  /// 30 beside a row; larger to head a card.
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: tint,
      borderRadius: BorderRadius.circular(size * 0.27),
    ),
    child: Icon(icon, size: size * 0.6, color: color),
  );
}
