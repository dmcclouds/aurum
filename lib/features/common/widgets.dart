import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/theme.dart';
import '../../domain/location.dart';
import '../../domain/product.dart';

/// A product's level as a small coloured pill with its name, so level is
/// never shown by colour alone.
class LevelBadge extends StatelessWidget {
  const LevelBadge(this.level, {super.key});

  final StockLevel level;

  @override
  Widget build(BuildContext context) {
    final aurum = context.aurum;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: aurum.levelTint(level),
        borderRadius: PasRadius.pillRadius,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          LevelGauge(level, size: 10),
          const SizedBox(width: 5),
          Text(
            levelLabel(level),
            style: PasTypography.caption.copyWith(
              color: aurum.level(level),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// A tiny vial filled to the product's level.
class LevelGauge extends StatelessWidget {
  const LevelGauge(this.level, {super.key, this.size = 14});

  final StockLevel level;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = context.aurum.level(level);
    final fill = switch (level) {
      StockLevel.full => 1.0,
      StockLevel.half => 0.55,
      StockLevel.low => 0.25,
      StockLevel.empty => 0.0,
    };
    return Container(
      width: size * 0.62,
      height: size,
      decoration: BoxDecoration(
        border: Border.all(color: color, width: 1.4),
        borderRadius: BorderRadius.circular(size * 0.2),
      ),
      alignment: Alignment.bottomCenter,
      child: FractionallySizedBox(
        heightFactor: fill,
        widthFactor: 1,
        child: ColoredBox(color: color),
      ),
    );
  }
}

/// Four buttons for Full, Half, Low and Empty: one tap sets the level, and
/// tapping the chosen one again clears it. Nothing is chosen until the user
/// chooses.
class LevelPicker extends StatelessWidget {
  const LevelPicker({required this.value, required this.onChanged, super.key});

  final StockLevel? value;
  final ValueChanged<StockLevel?> onChanged;

  @override
  Widget build(BuildContext context) {
    final aurum = context.aurum;
    final colors = context.pasColors;
    return Row(
      children: [
        for (final level in StockLevel.values) ...[
          if (level != StockLevel.full)
            const SizedBox(width: PasSpacing.compact),
          Expanded(
            child: Semantics(
              button: true,
              selected: level == value,
              label: 'Level ${levelLabel(level)}',
              excludeSemantics: true,
              child: InkWell(
                key: ValueKey('level-${level.name}'),
                borderRadius: PasRadius.mediumRadius,
                onTap: () => onChanged(level == value ? null : level),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                    vertical: PasSpacing.standard,
                  ),
                  decoration: BoxDecoration(
                    color: level == value
                        ? aurum.levelTint(level)
                        : colors.secondarySurface,
                    borderRadius: PasRadius.mediumRadius,
                    border: Border.all(
                      color: level == value
                          ? aurum.level(level)
                          : Colors.transparent,
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    children: [
                      LevelGauge(level, size: 18),
                      const SizedBox(height: PasSpacing.tight),
                      Text(
                        levelLabel(level),
                        style: PasTypography.label.copyWith(
                          color: level == value
                              ? aurum.level(level)
                              : colors.conclusionText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// One product in a list: what it is, where it is, how full it is.
class ProductRow extends StatelessWidget {
  const ProductRow({
    required this.product,
    required this.locations,
    required this.now,
    this.onTap,
    this.onLongPress,
    this.selected,
    this.showLocation = true,
    this.underRemedy = false,
    super.key,
  });

  final Product product;

  /// Shown under its remedy and potency (the remedy page), so the maker,
  /// form and size lead: they are what tells two 200Cs apart.
  final bool underRemedy;
  final LocationTree locations;
  final DateTime now;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Non-null in selection mode.
  final bool? selected;
  final bool showLocation;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final where = locations.label(product.locationId, slot: product.slot);
    final leadsWithDetails = underRemedy && product.detailLine.isNotEmpty;
    // Under its remedy and potency the title would only repeat them: with
    // no maker, form or size, where it is tells two 30Cs apart.
    final leadsWithPlace =
        underRemedy && !leadsWithDetails && showLocation && where.isNotEmpty;
    final headline = leadsWithDetails
        ? product.detailLine
        : leadsWithPlace
        ? where
        : product.title;
    final details = [
      if (product.detailLine.isNotEmpty && !leadsWithDetails)
        product.detailLine,
      if (product.kind == ProductKind.combination &&
          product.ingredients.isNotEmpty)
        product.ingredients.length == 1
            ? '1 remedy'
            : '${product.ingredients.length} remedies',
    ].join(' · ');
    final expiry = product.expiryStatus(now);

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
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      text: headline,
                      children: [
                        if (product.quantity > 1)
                          TextSpan(
                            text: '  ×${product.quantity}',
                            semanticsLabel: ', ${product.quantity} of them',
                            style: TextStyle(color: colors.conclusionText),
                          ),
                      ],
                    ),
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
                          Icon(
                            Icons.place_outlined,
                            size: 14,
                            color: colors.conclusionText,
                          ),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              where,
                              style: PasTypography.bodySmall.copyWith(
                                color: colors.conclusionText,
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
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (product.level != null) LevelBadge(product.level!),
                if (product.reorder != ReorderState.none ||
                    expiry == ExpiryStatus.expired ||
                    expiry == ExpiryStatus.soon)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      switch ((product.reorder, expiry)) {
                        (_, ExpiryStatus.expired) => 'Expired',
                        (ReorderState.ordered, _) => 'Ordered',
                        (ReorderState.needed, _) => 'To buy',
                        _ => 'Expires soon',
                      },
                      style: PasTypography.caption.copyWith(
                        color: expiry == ExpiryStatus.expired
                            ? context.aurum.empty
                            : colors.conclusionText,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A plain section heading inside a scrolling page.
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
          child: Text(
            text.toUpperCase(),
            style: PasTypography.caption.copyWith(
              color: context.pasColors.conclusionText,
              letterSpacing: 0.8,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Shows a short message at the bottom of the screen, optionally with Undo.
/// How long a message stays. Long enough to reach Undo.
const messageDuration = Duration(seconds: 5);

/// A short message at the bottom, with Undo when [onUndo] is given. It
/// always goes away by itself: Flutter keeps a message with a button until
/// it is tapped unless told otherwise.
void showMessage(BuildContext context, String text, {VoidCallback? onUndo}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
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
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog.adaptive(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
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

/// The add button: metallic gold, like the app icon, with a charcoal +.
class GoldFab extends StatelessWidget {
  const GoldFab({required this.tooltip, required this.onPressed, super.key});

  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FloatingActionButton(
    // Several screens with this button stay alive under one route (each
    // tab keeps its stack), so the default shared hero tag would clash
    // when the Add screen opens. The button needs no hero flight.
    heroTag: null,
    tooltip: tooltip,
    onPressed: onPressed,
    shape: const CircleBorder(),
    clipBehavior: Clip.antiAlias,
    backgroundColor: AurumColors.goldDeepest,
    foregroundColor: AurumColors.onGold,
    child: Ink(
      decoration: const BoxDecoration(gradient: AurumColors.goldGradient),
      child: const SizedBox.expand(child: Icon(Icons.add, size: 28)),
    ),
  );
}

/// How many of a product: − 3 +. Never below 1; delete the product to have
/// none. Tapping the number lets a large count be typed.
class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    required this.value,
    required this.onChanged,
    super.key,
  });

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.outlined(
          key: const ValueKey('quantity-minus'),
          tooltip: 'One fewer',
          onPressed: value > 1 ? () => onChanged(value - 1) : null,
          icon: const Icon(Icons.remove),
        ),
        Semantics(
          button: true,
          label: 'Quantity $value. Type a number',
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
              if (number != null && number >= 1) onChanged(number);
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 56, minHeight: 44),
              child: Center(
                child: Text(
                  '$value',
                  key: const ValueKey('quantity-value'),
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
          key: const ValueKey('quantity-plus'),
          tooltip: 'One more',
          onPressed: () => onChanged(value + 1),
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }
}

/// Rows in one rounded card with hairlines between them: the list style of
/// the whole app (remedy pages, places, templates).
class CardList extends StatelessWidget {
  const CardList({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
    child: PasCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) Divider(height: 1, color: context.pasColors.divider),
            child,
          ],
        ],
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
    super.key,
  });

  final Widget child;
  final String label;
  final VoidCallback onAction;
  final bool destructive;
  final bool enabled;
  final Key? actionKey;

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
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (details) =>
          _open.value -= (details.primaryDelta ?? 0) / _width,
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
                      width: _width * _open.value,
                      child: Material(
                        color: background,
                        child: InkWell(
                          key: widget.actionKey,
                          onTap: () {
                            _open.value = 0;
                            widget.onAction();
                          },
                          child: Center(
                            child: Text(
                              widget.label,
                              maxLines: 1,
                              overflow: TextOverflow.clip,
                              style: PasTypography.bodyStandard.copyWith(
                                color: labelOn(background),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Transform.translate(
                offset: Offset(-_width * _open.value, 0),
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
