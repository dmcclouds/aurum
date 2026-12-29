import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/theme.dart';
import '../../domain/inventory_rules.dart';
import '../../domain/location.dart';
import '../../domain/potency.dart';
import '../../domain/product.dart';

/// Where [product] is, in a few words: its biggest place and how many
/// more, "Kitchen 4 · +4 more". A slot counts as its case. "Out" when none
/// are left.
String placesSummary(Product product, LocationTree locations) {
  final places = placesByCount(product);
  if (places.isEmpty) return 'Out';
  final first = places.first;
  final name = first.locationId == null
      ? 'No location'
      : locations[first.locationId]?.name ?? 'No location';
  return [
    first.count > 1 ? '$name ${first.count}' : name,
    if (places.length > 1) '+${places.length - 1} more',
  ].join(' · ');
}

/// Where an out product's place is kept, "Case A · Slot 14", or null when
/// none is (or its location was deleted).
String? keptPlaceLabel(Product product, LocationTree locations) {
  final kept = product.keptPlace;
  if (kept == null || locations[kept.locationId] == null) return null;
  return locations.label(kept.locationId, slot: kept.slot);
}

/// One product in a list: what it is, where it is, how full it is.
class ProductRow extends StatelessWidget {
  const ProductRow({
    required this.product,
    required this.locations,
    this.onTap,
    this.onLongPress,
    this.selected,
    this.showLocation = true,
    this.underRemedy = false,
    this.count,
    super.key,
  });

  final Product product;

  /// Shown under its remedy and potency (the remedy page), so the maker,
  /// form and size lead: they are what tells two 200Cs apart.
  final bool underRemedy;
  final LocationTree locations;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Non-null in selection mode.
  final bool? selected;
  final bool showLocation;

  /// How many to show in the pill: on a location's page, those kept
  /// there; elsewhere, every one.
  final int? count;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    // Out: where its place is kept, so the next bottle goes back there.
    final where = product.isOut
        ? keptPlaceLabel(product, locations) ?? ''
        : placesSummary(product, locations);
    final leadsWithDetails = underRemedy && product.detailLine.isNotEmpty;
    // Under its remedy and potency the title would only repeat them: with
    // no maker, form or size, where it is tells two 30Cs apart.
    final leadsWithPlace =
        underRemedy && !leadsWithDetails && showLocation && where.isNotEmpty;
    // Elsewhere a badge leads: the potency, COMBO or a bottle, so the
    // name follows without the potency.
    final badged = !underRemedy;
    final headline = leadsWithDetails
        ? product.detailLine
        : leadsWithPlace
        ? where
        : badged && product.kind == ProductKind.single
        ? product.name
        : product.title;
    final details = [
      if (product.detailLine.isNotEmpty && !leadsWithDetails)
        product.detailLine,
      // Each remedy once, however many potencies of it.
      if (product.kind == ProductKind.combination &&
          product.ingredients.isNotEmpty)
        switch (product.remedyNames.toSet().length) {
          1 => '1 remedy',
          final n => '$n remedies',
        },
    ].join(' · ');

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: PasSpacing.page,
          vertical: PasSpacing.standard,
        ),
        child: Row(
          children: [
            if (selected != null) ...[
              Icon(
                selected! ? Icons.check_circle : Icons.radio_button_unchecked,
                color: selected! ? colors.primaryAction : colors.divider,
              ),
              const SizedBox(width: PasSpacing.standard),
            ],
            if (badged) ...[
              ProductBadge(product: product),
              const SizedBox(width: PasSpacing.standard),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    headline,
                    style: PasTypography.bodyLarge.copyWith(
                      color: colors.evidenceText,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (details.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        details,
                        style: PasTypography.bodySmall.copyWith(
                          color: colors.conclusionText,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  if (showLocation && where.isNotEmpty && !leadsWithPlace)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(
                        children: [
                          // Under its remedy, in green: here, and where.
                          Icon(
                            Icons.place_outlined,
                            size: 14,
                            color: underRemedy
                                ? context.aurum.held
                                : colors.conclusionText,
                          ),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              where,
                              style: PasTypography.bodySmall.copyWith(
                                color: underRemedy
                                    ? context.aurum.held
                                    : colors.conclusionText,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: PasSpacing.compact),
            // Its state as pills: how many, or Out; To Buy.
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (product.isOut)
                  StatePill(
                    'Out',
                    key: const ValueKey('out-label'),
                    ink: context.aurum.empty,
                    tint: context.aurum.emptyTint,
                  )
                else
                  CountPill(count: count ?? product.quantity),
                if (product.reorder == ReorderState.needed) ...[
                  const SizedBox(height: 4),
                  StatePill(
                    'To Buy',
                    key: const ValueKey('to-buy-label'),
                    ink: context.aurum.toBuy,
                    tint: context.aurum.toBuyTint,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// What leads a product's row: its potency in a grey badge ("30C", "Ø"),
/// COMBO outlined in gold for a combination, or a bottle outlined in grey
/// for anything else (a vitamin). One width, so names line up.
class ProductBadge extends StatelessWidget {
  const ProductBadge({required this.product, super.key});

  final Product product;

  @override
  Widget build(BuildContext context) =>
      KindBadge(kind: product.kind, potency: product.potency);
}

/// The badge itself, for a kind and potency; [large] for a heading.
class KindBadge extends StatelessWidget {
  const KindBadge({
    required this.kind,
    this.potency,
    this.large = false,
    this.inCombination = false,
    this.solid = false,
    this.anyPotency = false,
    super.key,
  });

  final ProductKind kind;

  /// No potency means any will do, as for a remedy on To Buy: "Any", not a
  /// dash.
  final bool anyPotency;
  final Potency? potency;
  final bool large;

  /// Filled gold, for a potency's band on its remedy's page.
  final bool solid;

  /// A potency held only inside a combination: outlined in gold, with a
  /// diamond, as on the Remedies view.
  final bool inCombination;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final aurum = context.aurum;
    final tincture = potency?.scale == PotencyScale.motherTincture;
    final (String? text, String spoken) = switch (kind) {
      ProductKind.single when potency != null && inCombination => (
        '${tincture ? 'Ø' : potency!.label} ◆',
        '${tincture ? 'Mother tincture' : potency!.label}, in a combination',
      ),
      ProductKind.single when potency != null => (
        tincture ? 'Ø' : potency!.label,
        tincture ? 'Mother tincture' : potency!.label,
      ),
      ProductKind.single when anyPotency => ('Any', 'Any potency'),
      ProductKind.single => ('–', 'No potency'),
      ProductKind.combination => ('COMBO', 'Combination'),
      ProductKind.other => (null, 'Other product'),
    };
    final outlined = kind != ProductKind.single || inCombination;
    final filled = solid && !outlined;
    final ink = switch (kind) {
      _ when filled => aurum.onAccent,
      ProductKind.single when inCombination => colors.primaryAction,
      ProductKind.single => aurum.potencyInk,
      ProductKind.combination => colors.primaryAction,
      ProductKind.other => colors.conclusionText,
    };
    return Semantics(
      label: spoken,
      excludeSemantics: true,
      child: Container(
        // In a row, one width, so the names beside line up; a long potency
        // ("LM12") shrinks to fit. A heading grows with its potency.
        width: large ? null : 56,
        constraints: BoxConstraints(
          minWidth: large ? 58 : 0,
          minHeight: large ? 32 : 30,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: outlined
              ? null
              : filled
              ? colors.primaryAction
              : aurum.potencyTint,
          border: outlined ? Border.all(color: ink, width: 1.5) : null,
          borderRadius: BorderRadius.circular(8),
        ),
        child: text == null
            ? Icon(Icons.medication_liquid_outlined, size: 17, color: ink)
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  text,
                  maxLines: 1,
                  style: PasTypography.label.copyWith(
                    color: ink,
                    fontWeight: FontWeight.w700,
                    fontSize: kind == ProductKind.combination
                        ? 11
                        : large
                        ? 15
                        : 13,
                    letterSpacing: kind == ProductKind.combination ? 0.2 : 0,
                  ),
                ),
              ),
      ),
    );
  }
}

/// A section heading inside a scrolling page: bold and in sentence case,
/// as in iOS's own apps, so sections stand apart.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      PasSpacing.page,
      PasSpacing.generous,
      PasSpacing.page,
      PasSpacing.compact,
    ),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              text,
              style: PasTypography.title.copyWith(
                fontSize: 20,
                color: context.pasColors.evidenceText,
              ),
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// A tab's large title, on its own line under the bar's buttons, so it is
/// never cut short (iOS's large title). [below] is a line under it, such
/// as that the inventory is shared.
PreferredSizeWidget largeTitle(
  BuildContext context,
  String text, {
  Widget? below,
}) {
  // Grows with Dynamic Type, up to twice the size, as iOS large titles
  // do, so the largest sizes never clip it.
  final scaler = MediaQuery.textScalerOf(
    context,
  ).clamp(maxScaleFactor: largeTitleMaxScale);
  double line(TextStyle style) =>
      scaler.scale(style.fontSize ?? 14) * (style.height ?? 1.3);
  final title = line(PasTypography.display) + PasSpacing.tight + 1;
  final under = below == null ? 0.0 : line(PasTypography.bodyStandard) + 10;
  return PreferredSize(
    preferredSize: Size.fromHeight(
      math.max(below == null ? 46 : 74, title + under),
    ),
    child: MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: scaler),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            PasSpacing.page,
            0,
            PasSpacing.page,
            PasSpacing.tight,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PasTypography.display.copyWith(
                    color: context.pasColors.evidenceText,
                  ),
                ),
              ),
              ?below,
            ],
          ),
        ),
      ),
    ),
  );
}

/// How far a large title grows with Dynamic Type.
const largeTitleMaxScale = 2.0;

/// The menu a long-press on a title opens: Copy, always the whole title,
/// however much of it the long-press selected; Look Up and the like stay.
Widget titleCopyMenu(BuildContext context, EditableTextState state) {
  final items = [
    ContextMenuButtonItem(
      type: ContextMenuButtonType.copy,
      onPressed: () {
        unawaited(
          Clipboard.setData(ClipboardData(text: state.textEditingValue.text)),
        );
        state.hideToolbar();
      },
    ),
    for (final item in state.contextMenuButtonItems)
      if (item.type != ContextMenuButtonType.copy &&
          item.type != ContextMenuButtonType.selectAll)
        item,
  ];
  return AdaptiveTextSelectionToolbar.buttonItems(
    anchors: state.contextMenuAnchors,
    buttonItems: items,
  );
}

/// Shows a short message at the bottom of the screen, optionally with Undo.
/// How long a message stays. Long enough to reach Undo.
const messageDuration = Duration(seconds: 5);

/// A short message at the bottom, with Undo when [onUndo] is given, and
/// one more action when [actionLabel] is ("To Buy"). It always goes away
/// by itself: Flutter keeps a message with a button until it is tapped
/// unless told otherwise.
void showMessage(
  BuildContext context,
  String text, {
  VoidCallback? onUndo,
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: actionLabel == null || onAction == null
            ? Text(text)
            : Row(
                children: [
                  Expanded(child: Text(text)),
                  TextButton(
                    key: ValueKey('message-$actionLabel'),
                    // The colour of the Undo action beside it.
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(
                        context,
                      ).colorScheme.inversePrimary,
                    ),
                    onPressed: () {
                      messenger.hideCurrentSnackBar();
                      onAction();
                    },
                    child: Text(actionLabel),
                  ),
                ],
              ),
        behavior: SnackBarBehavior.floating,
        duration: messageDuration,
        persist: false,
        action: onUndo == null
            ? null
            : SnackBarAction(label: 'Undo', onPressed: onUndo),
      ),
    );
}

/// Asks a yes/no question. Returns true only for the confirming answer.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String action,
  String? message,
  bool destructive = false,
  String cancelLabel = 'Cancel',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog.adaptive(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(
          key: const ValueKey('confirm-cancel'),
          onPressed: () => Navigator.pop(context, false),
          child: Text(cancelLabel),
        ),
        TextButton(
          key: const ValueKey('confirm-action'),
          onPressed: () => Navigator.pop(context, true),
          style: destructive
              ? TextButton.styleFrom(
                  foregroundColor: context.pasColors.destructiveAction,
                )
              : null,
          child: Text(action),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Asks for one line of text, such as a name.
Future<String?> askText(
  BuildContext context, {
  required String title,
  String initial = '',
  String action = 'Save',
  String? hint,
  TextInputType? keyboardType,
  bool allowEmpty = false,
}) async {
  final result = await showDialog<String>(
    context: context,
    builder: (context) => _AskTextDialog(
      title: title,
      initial: initial,
      action: action,
      hint: hint,
      keyboardType: keyboardType,
    ),
  );
  final trimmed = result?.trim();
  // With [allowEmpty], saving it empty returns '' (clear), not null.
  if (allowEmpty && trimmed != null) return trimmed;
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

/// Owns its controller, so the field outlives the dialog's closing
/// animation rather than being disposed while still on screen.
class _AskTextDialog extends StatefulWidget {
  const _AskTextDialog({
    required this.title,
    required this.initial,
    required this.action,
    this.hint,
    this.keyboardType,
  });

  final String title;
  final String initial;
  final String action;
  final String? hint;
  final TextInputType? keyboardType;

  @override
  State<_AskTextDialog> createState() => _AskTextDialogState();
}

class _AskTextDialogState extends State<_AskTextDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog.adaptive(
    title: Text(widget.title),
    content: Material(
      type: MaterialType.transparency,
      child: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: widget.keyboardType,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: widget.hint),
        onSubmitted: (value) => Navigator.pop(context, value),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context, _controller.text),
        child: Text(widget.action),
      ),
    ],
  );
}

/// How many: − 3 +. Never below [min]. Tapping the number lets a large
/// count be typed. [id] tells apart the steppers on one screen in tests.
class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.id = '',
    this.label = 'Quantity',
    super.key,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final String id;

  /// What the count is of, for VoiceOver: "Kitchen".
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.outlined(
          key: ValueKey('quantity-minus$id'),
          tooltip: 'One fewer',
          onPressed: value > min ? () => onChanged(value - 1) : null,
          icon: const Icon(Icons.remove),
        ),
        Semantics(
          button: true,
          label: '$label $value. Type a number',
          excludeSemantics: true,
          child: InkWell(
            borderRadius: PasRadius.pillRadius,
            onTap: () async {
              final typed = await askText(
                context,
                title: 'Quantity',
                initial: '$value',
                action: 'Set',
                keyboardType: TextInputType.number,
              );
              final number = int.tryParse(typed?.trim() ?? '');
              if (number != null && number >= min) onChanged(number);
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              child: Center(
                child: Text(
                  '$value',
                  key: ValueKey('quantity-value$id'),
                  style: PasTypography.title.copyWith(
                    color: colors.evidenceText,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
        ),
        IconButton.outlined(
          key: ValueKey('quantity-plus$id'),
          tooltip: 'One more',
          onPressed: () => onChanged(value + 1),
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }
}

/// Rows in one rounded card with hairlines between them: the list style of
/// the whole app (remedy pages, places).
class CardList extends StatelessWidget {
  const CardList({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
    child: FlatCard(
      padding: EdgeInsets.zero,
      // Rows' tints and ripples keep to the card's corners.
      child: ClipRRect(
        // Inside the card's 1-point border, so a tint meets it at the corners.
        borderRadius: BorderRadius.circular(PasRadius.large - 1),
        child: Column(
          children: [
            for (final (i, child) in children.indexed) ...[
              if (i > 0) Divider(height: 1, color: context.pasColors.divider),
              child,
            ],
          ],
        ),
      ),
    ),
  );
}

/// A row in a [CardList]: an icon, a title, a line under it, and a chevron
/// when it opens something.
class CardRow extends StatelessWidget {
  const CardRow({
    required this.title,
    this.subtitle,
    this.icon,
    this.onTap,
    this.onLongPress,
    super.key,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: PasSpacing.comfortable,
          vertical: PasSpacing.standard,
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, color: colors.primaryAction),
              const SizedBox(width: PasSpacing.standard),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: PasTypography.bodyLarge.copyWith(
                      color: colors.evidenceText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: PasTypography.bodySmall.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (onTap != null)
              Icon(Icons.chevron_right, color: colors.conclusionText),
          ],
        ),
      ),
    );
  }
}

/// The label colour for text on [background]: white where it meets WCAG AA,
/// otherwise charcoal.
Color labelOn(Color background) {
  double lum(Color c) => c.computeLuminance();
  final white = (1.05) / (lum(background) + 0.05);
  return white >= 4.5 ? const Color(0xFFFFFFFF) : const Color(0xFF1E1E20);
}

/// A row that slides left to show one action button, as in iOS Mail. Tapping
/// the button is the confirmation; a swipe never acts by itself. Tapping the
/// row or sliding it back closes it.
class SwipeAction extends StatefulWidget {
  const SwipeAction({
    required this.child,
    required this.label,
    required this.onAction,
    this.destructive = true,
    this.enabled = true,
    this.actionKey,
    this.extraLabel,
    this.onExtra,
    this.extraKey,
    super.key,
  });

  final Widget child;
  final String label;
  final VoidCallback onAction;
  final bool destructive;
  final bool enabled;
  final Key? actionKey;

  /// A second, grey action before the main one ("Note"), when given.
  final String? extraLabel;
  final VoidCallback? onExtra;
  final Key? extraKey;

  @override
  State<SwipeAction> createState() => _SwipeActionState();
}

class _SwipeActionState extends State<SwipeAction>
    with SingleTickerProviderStateMixin {
  static const _width = 88.0;
  // Made in initState, not lazily: dispose must never be the first use.
  late final AnimationController _open;

  @override
  void initState() {
    super.initState();
    _open = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    );
  }

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  void _close() => _open.animateTo(0, curve: Curves.easeOut);

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final colors = context.pasColors;
    final background = widget.destructive
        ? colors.destructiveAction
        : colors.primaryAction;
    final extra = widget.extraLabel != null && widget.onExtra != null;
    final width = extra ? _width * 2 : _width;
    Widget button(String label, Color fill, Key? key, VoidCallback onTap) =>
        Expanded(
          child: Material(
            color: fill,
            child: InkWell(
              key: key,
              onTap: () {
                _open.value = 0;
                onTap();
              },
              child: Center(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  style: PasTypography.bodyStandard.copyWith(
                    color: labelOn(fill),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        );
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (details) =>
          _open.value -= (details.primaryDelta ?? 0) / width,
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        final opening =
            velocity < -300 || (velocity <= 300 && _open.value > 0.5);
        _open.animateTo(opening ? 1 : 0, curve: Curves.easeOut);
      },
      child: ClipRect(
        child: AnimatedBuilder(
          animation: _open,
          builder: (context, child) => Stack(
            children: [
              if (_open.value > 0)
                Positioned.fill(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: SizedBox(
                      width: width * _open.value,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (extra)
                            button(
                              widget.extraLabel!,
                              colors.secondaryAction,
                              widget.extraKey,
                              widget.onExtra!,
                            ),
                          button(
                            widget.label,
                            background,
                            widget.actionKey,
                            widget.onAction,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              Transform.translate(
                offset: Offset(-width * _open.value, 0),
                child: _open.value > 0
                    // While open, a tap on the row closes it rather than
                    // opening the product.
                    ? GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _close,
                        child: IgnorePointer(child: child),
                      )
                    : child,
              ),
            ],
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// The main action of a screen: filled gold, with the theme's onAccent
/// label. Used instead of the shared PasButton, whose
/// label on a light fill takes the text colour, which is near white in
/// dark mode, on dark mode's light gold.
class MainButton extends StatelessWidget {
  const MainButton({
    required this.onPressed,
    required Widget this.child,
    super.key,
  }) : icon = null,
       label = null;

  const MainButton.icon({
    required this.onPressed,
    required IconData this.icon,
    required String this.label,
    super.key,
  }) : child = null;

  final VoidCallback? onPressed;
  final Widget? child;
  final IconData? icon;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final fill = context.pasColors.primaryAction;
    // AA on primaryAction in both themes: theme_contrast_test.
    final ink = context.aurum.onAccent;
    final content =
        child ??
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: ink),
            const SizedBox(width: PasSpacing.tight),
            Text(label!),
          ],
        );
    if (isApplePlatform) {
      return CupertinoButton.filled(
        onPressed: onPressed,
        color: fill,
        foregroundColor: ink,
        borderRadius: PasRadius.mediumRadius,
        child: content,
      );
    }
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: fill,
        foregroundColor: ink,
      ),
      child: content,
    );
  }
}

/// Opens a sheet over the whole screen, tab bar included, as iOS does: a
/// sheet opened inside a tab sat under that tab's messages, which covered
/// its last option. Every sheet in Aurum opens through this.
///
/// A sheet never reaches the status bar, so its content drops the top
/// inset: otherwise a sheet's own `SafeArea` left a status bar's height of
/// empty space above its title.
Future<T?> showSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
}) => showPasModalSheet<T>(
  context: context,
  builder: (context) => MediaQuery.removePadding(
    context: context,
    removeTop: true,
    child: Builder(builder: builder),
  ),
  isScrollControlled: isScrollControlled,
  useRootNavigator: true,
);

/// Picks one of [options] from an iOS action sheet, the current one
/// ticked; null when cancelled. In place of a drop-down menu.
Future<T?> pickOne<T>(
  BuildContext context, {
  required List<T> options,
  required String Function(T) label,
  T? selected,
  String? title,
  Key Function(T)? keyOf,
}) => showCupertinoModalPopup<T>(
  context: context,
  builder: (context) => CupertinoActionSheet(
    title: title == null ? null : Text(title),
    actions: [
      for (final option in options)
        CupertinoActionSheetAction(
          key: keyOf?.call(option),
          isDefaultAction: option == selected,
          onPressed: () => Navigator.pop(context, option),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (option == selected) ...[
                const Icon(CupertinoIcons.check_mark, size: 18),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(label(option), overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        ),
    ],
    cancelButton: CupertinoActionSheetAction(
      onPressed: () => Navigator.pop(context),
      child: const Text('Cancel'),
    ),
  ),
);

/// A value that opens [pickOne] when tapped: its label and ⌃⌄, as iOS
/// shows a pop-up button.
class PickButton extends StatelessWidget {
  const PickButton({required this.label, required this.onTap, super.key});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: PasTypography.bodyStandard.copyWith(
                      color: colors.primaryAction,
                    ),
                  ),
                ),
                Icon(Icons.unfold_more, size: 18, color: colors.primaryAction),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A short state on a row, in its colour: "Out", "To Buy".
class StatePill extends StatelessWidget {
  const StatePill(
    this.text, {
    required this.ink,
    required this.tint,
    super.key,
  });

  final String text;
  final Color ink;
  final Color tint;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 24),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: tint,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      text,
      style: PasTypography.caption.copyWith(
        color: ink,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// How many, as a green pill: "×2".
class CountPill extends StatelessWidget {
  const CountPill({required this.count, super.key});

  final int count;

  @override
  Widget build(BuildContext context) {
    final aurum = context.aurum;
    return Container(
      key: const ValueKey('count-pill'),
      constraints: const BoxConstraints(minWidth: 36, minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: aurum.heldTint,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        '×$count',
        semanticsLabel: count == 1 ? '1 of it' : '$count of them',
        style: PasTypography.label.copyWith(
          color: aurum.held,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// A card with a band across the top in the inventory's light gold
/// (its heading) and rows under it, as on the remedy and product pages.
class BandedCard extends StatelessWidget {
  const BandedCard({
    required this.band,
    required this.children,
    this.outlined = false,
    super.key,
  });

  final Widget band;
  final List<Widget> children;

  /// Only in combinations: a white band with a dashed-looking rule.
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
      child: _CardEdge(
        radius: 16,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Ink(
              color: outlined
                  ? colors.primarySurface
                  : context.aurum.inventoryTint,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: band,
            ),
            if (outlined) Divider(height: 1, color: colors.divider),
            for (final (i, child) in children.indexed) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  indent: PasSpacing.page,
                  color: colors.divider,
                ),
              child,
            ],
          ],
        ),
      ),
    );
  }
}

/// The top of the remedy and product pages: a gold [tile], the name and a
/// line under it on a light gold band, then counts side by side.
class PageHeaderCard extends StatelessWidget {
  const PageHeaderCard({
    required this.tile,
    required this.title,
    this.subtitle,
    this.stats = const [],
    this.band,
    super.key,
  });

  final Widget tile;
  final String title;
  final String? subtitle;

  /// Behind the tile and title: the gold wash of the inventory unless
  /// given (a location's page is teal).
  final Color? band;

  /// ("4", "products"), each a column.
  final List<(String, String)> stats;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final aurum = context.aurum;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
      child: _CardEdge(
        radius: 18,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: band ?? aurum.inventoryTint,
              padding: const EdgeInsets.all(PasSpacing.standard),
              child: Row(
                children: [
                  tile,
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Long-press to copy it, as in Notes.
                        PageTitleText(
                          title,
                          textKey: const ValueKey('page-title'),
                          style: PasTypography.title.copyWith(
                            color: colors.evidenceText,
                            fontSize: 26,
                          ),
                        ),
                        if (subtitle case final line?) ...[
                          const SizedBox(height: 3),
                          Text(
                            line,
                            style: PasTypography.bodyStandard.copyWith(
                              color: colors.conclusionText,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (stats.isNotEmpty)
              IntrinsicHeight(
                child: Row(
                  children: [
                    for (final (i, (value, label)) in stats.indexed) ...[
                      if (i > 0)
                        VerticalDivider(width: 1, color: colors.divider),
                      Expanded(
                        child: Semantics(
                          key: ValueKey('stat-$label'),
                          label: '$value $label',
                          excludeSemantics: true,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Column(
                              children: [
                                Text(
                                  value,
                                  style: PasTypography.bodyLarge.copyWith(
                                    color: colors.evidenceText,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 18,
                                  ),
                                ),
                                Text(
                                  label,
                                  style: PasTypography.caption.copyWith(
                                    color: colors.conclusionText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The gold square at the top of a page: solid for a product (its potency,
/// "30C", or a bottle), COMBO outlined, or [tinted] for a remedy: a gold
/// bottle on white, like a card on the band, so a remedy's page and a
/// product's are told apart at a glance.
class PageTile extends StatelessWidget {
  const PageTile({
    this.text,
    this.outlined = false,
    this.tinted = false,
    super.key,
  });

  final String? text;
  final bool outlined;
  final bool tinted;

  @override
  Widget build(BuildContext context) {
    final gold = context.pasColors.primaryAction;
    final ink = outlined || tinted ? gold : context.aurum.onAccent;
    return Container(
      width: 64,
      height: 64,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: outlined
            ? null
            : tinted
            ? context.pasColors.primarySurface
            : gold,
        border: outlined
            ? Border.all(color: gold, width: 2)
            : tinted
            ? Border.all(color: context.pasColors.divider)
            : null,
        borderRadius: BorderRadius.circular(16),
      ),
      child: text == null
          ? Icon(Icons.medication_liquid_outlined, size: 32, color: ink)
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                text!,
                style: PasTypography.title.copyWith(
                  color: ink,
                  fontWeight: FontWeight.w800,
                  fontSize: outlined ? 13 : 20,
                ),
              ),
            ),
    );
  }
}

/// A card's edge as every other card in the app has it ([FlatCard]): a
/// hairline border, flat as an iOS grouped list. Material inside, for taps.
class _CardEdge extends StatelessWidget {
  const _CardEdge({required this.radius, required this.child});

  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.primarySurface,
        borderRadius: shape,
        border: Border.all(color: colors.divider),
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: Material(type: MaterialType.transparency, child: child),
      ),
    );
  }
}

/// A letter over the list items filed under it ("A"), in the inventory's
/// gold: the same in the Remedies and Products views.
class LetterHeading extends StatelessWidget {
  const LetterHeading(this.letter, {super.key});

  final String letter;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      PasSpacing.page + 4,
      PasSpacing.tight,
      PasSpacing.page,
      PasSpacing.tight,
    ),
    child: Semantics(
      header: true,
      child: Text(
        letter,
        key: ValueKey('letter-$letter'),
        style: PasTypography.bodyLarge.copyWith(
          color: context.pasColors.primaryAction,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

/// A white card on the page, flat as an iOS grouped list: a hairline edge
/// and no shadow, the warm grey page around it setting it apart. As
/// [PasCard] otherwise: tappable when given [onTap], pressing in a little
/// on iOS.
class FlatCard extends StatefulWidget {
  const FlatCard({
    required this.child,
    this.padding = const EdgeInsets.all(PasSpacing.comfortable),
    this.onTap,
    this.onLongPress,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  State<FlatCard> createState() => _FlatCardState();
}

class _FlatCardState extends State<FlatCard> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final shape = RoundedRectangleBorder(
      borderRadius: PasRadius.largeRadius,
      side: BorderSide(color: colors.divider),
    );
    if (!isApplePlatform) {
      return Material(
        color: colors.elevatedSurface,
        shape: shape,
        child: InkWell(
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          borderRadius: PasRadius.largeRadius,
          child: Padding(padding: widget.padding, child: widget.child),
        ),
      );
    }
    final card = DecoratedBox(
      decoration: ShapeDecoration(color: colors.elevatedSurface, shape: shape),
      child: Padding(padding: widget.padding, child: widget.child),
    );
    if (widget.onTap == null && widget.onLongPress == null) return card;
    return GestureDetector(
      onTapDown: (_) => _setPressed(true),
      onTapUp: (_) => _setPressed(false),
      onTapCancel: () => _setPressed(false),
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _pressed ? 0.98 : 1.0,
        duration: PasMotion.immediate,
        curve: Curves.easeOut,
        child: card,
      ),
    );
  }
}

/// A page's title, large: copyable with a press and hold ([titleCopyMenu]),
/// and never broken inside a word. With large text, when its longest word
/// would not fit the width, the whole title shrinks until it does
/// ("Anaphylaxis" at 200%), as iOS shrinks a title that will not fit.
class PageTitleText extends StatelessWidget {
  const PageTitleText(
    this.text, {
    required this.style,
    this.textKey,
    super.key,
  });

  final String text;
  final TextStyle style;

  /// The key of the text itself, for finding it.
  final Key? textKey;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        var fitted = style;
        final drawn = DefaultTextStyle.of(context).style.merge(style);
        if (constraints.hasBoundedWidth) {
          var widest = 0.0;
          for (final word in text.split(RegExp(r'\s+'))) {
            if (word.isEmpty) continue;
            final painter = TextPainter(
              text: TextSpan(text: word, style: drawn),
              textScaler: scaler,
              textDirection: direction,
              maxLines: 1,
            )..layout();
            if (painter.width > widest) widest = painter.width;
            painter.dispose();
          }
          // A little room, so rounding never pushes a letter over.
          final room = constraints.maxWidth - 2;
          if (widest > room && widest > 0) {
            final size = drawn.fontSize ?? 14;
            fitted = style.copyWith(fontSize: size * room / widest);
          }
        }
        return SelectableText(
          text,
          key: textKey,
          contextMenuBuilder: titleCopyMenu,
          style: fitted,
        );
      },
    );
  }
}

/// A condition's types on one quiet line, as many as fit, then how many
/// more: "Abdominal · Back · Chest and 12 more". Never wraps, and never
/// cuts a type in two; VoiceOver reads them all.
class TypesPreview extends StatelessWidget {
  const TypesPreview(this.types, {required this.style, super.key});

  final List<String> types;
  final TextStyle style;

  static String _line(List<String> types, int shown) {
    final head = types.take(shown).join(' · ');
    final more = types.length - shown;
    return more == 0 ? head : '$head and $more more';
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        var shown = types.length;
        // Measured as it is drawn: in the text style around it.
        final drawn = DefaultTextStyle.of(context).style.merge(style);
        if (constraints.hasBoundedWidth) {
          bool fits(int n) {
            final painter = TextPainter(
              text: TextSpan(text: _line(types, n), style: drawn),
              textScaler: scaler,
              textDirection: direction,
              maxLines: 1,
            )..layout(maxWidth: constraints.maxWidth);
            final over = painter.didExceedMaxLines;
            painter.dispose();
            return !over;
          }

          while (shown > 1 && !fits(shown)) {
            shown--;
          }
        }
        return Semantics(
          label: types.join(', '),
          excludeSemantics: true,
          child: Text(
            _line(types, shown),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        );
      },
    );
  }
}

/// "48 protocols", or "12 of 48 protocols" while some are hidden.
String countOf(int shown, int total, String one, String many) {
  final label = '$total ${total == 1 ? one : many}';
  return shown == total ? label : '$shown of $label';
}

/// How many a list holds, in one quiet line under its search and Filter:
/// the same on Inventory and Protocols.
class CountLine extends StatelessWidget {
  const CountLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      PasSpacing.page,
      PasSpacing.tight,
      PasSpacing.page,
      PasSpacing.tight,
    ),
    child: Text(
      key: const ValueKey('count-line'),
      text,
      style: PasTypography.caption.copyWith(
        color: context.pasColors.conclusionText,
      ),
    ),
  );
}
