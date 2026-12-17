import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/product.dart';
import '../../domain/product_draft.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_check.dart';
import '../../domain/protocol_search.dart';
import '../../domain/remedy_finder.dart';
import '../../domain/to_buy_item.dart';
import '../common/widgets.dart';
import '../product/product_form_screen.dart';
import 'protocol_editor.dart';
import 'protocol_sharing.dart';
import 'protocol_widgets.dart';
import 'protocols_screen.dart';
import 'step_cards.dart';

/// One protocol: its lines and steps, each remedy checked against the
/// inventory.
class ProtocolScreen extends ConsumerWidget {
  const ProtocolScreen({required this.protocolId, super.key});

  final String protocolId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final protocols = ref.watch(protocolsProvider).value;
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    final viewOnly = ref.watch(viewOnlyProvider);
    // What is on To Buy changes what the menu offers to add.
    ref.watch(toBuyItemsProvider);
    final protocol = protocols?.where((p) => p.id == protocolId).firstOrNull;

    if (protocol == null) {
      return Scaffold(
        backgroundColor: colors.pageGround,
        appBar: AppBar(),
        body: protocols == null
            ? const SizedBox.shrink()
            : Center(
                child: Text(
                  'This protocol was deleted.',
                  style: PasTypography.bodyStandard.copyWith(
                    color: colors.conclusionText,
                  ),
                ),
              ),
      );
    }
    final check = checkProtocol(protocol, products);
    final alsoCalled = alsoCalledFor(protocol, protocols!);
    RemedyCheck checkOf(StepRemedy remedy) =>
        check.remedies.firstWhere((c) => c.remedy.key == remedy.key);

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(
        actions: [
          if (!viewOnly) ...[
            IconButton(
              key: const ValueKey('favorite-protocol'),
              tooltip: protocol.favorite
                  ? 'Remove from Favorites'
                  : 'Add to Favorites',
              icon: Icon(
                protocol.favorite ? Icons.star : Icons.star_border,
                color: protocol.favorite ? colors.primaryAction : null,
              ),
              onPressed: () => ref
                  .read(protocolServiceProvider)
                  .save(protocol.copyWith(favorite: !protocol.favorite)),
            ),
            TextButton(
              key: const ValueKey('edit-protocol'),
              onPressed: () => context.push('/protocol/${protocol.id}/edit'),
              child: const Text('Edit'),
            ),
            IconButton(
              key: const ValueKey('protocol-menu'),
              tooltip: 'More',
              icon: const Icon(Icons.more_horiz),
              onPressed: () =>
                  _menu(context, ref, protocol, _notHeld(ref, check)),
            ),
          ],
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: PasSpacing.section),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PasSpacing.page,
              0,
              PasSpacing.page,
              PasSpacing.standard,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Small, above: what it is and where it came from.
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: context.aurum.protocols,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        ['Protocol', ?protocol.name].join(' · '),
                        key: const ValueKey('protocol-kicker'),
                        style: PasTypography.label.copyWith(
                          color: context.aurum.protocols,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Semantics(
                  header: true,
                  child: Text(
                    protocol.conditions.join(', '),
                    key: const ValueKey('protocol-title'),
                    style: PasTypography.display.copyWith(
                      color: colors.evidenceText,
                    ),
                  ),
                ),
                if (alsoCalled.isNotEmpty)
                  Padding(
                    key: const ValueKey('also-called'),
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'Also called ${alsoCalled.join(', ')}',
                      style: PasTypography.bodySmall.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                  ),
                if (protocol.tags.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: PasSpacing.compact),
                    child: Wrap(
                      spacing: PasSpacing.compact,
                      runSpacing: PasSpacing.compact,
                      children: [
                        for (final tag in protocol.tags)
                          ActionChip(
                            key: ValueKey('tag-$tag'),
                            label: Text(tag),
                            tooltip: 'Everything tagged $tag',
                            onPressed: () => context.push(
                              '/tag/${Uri.encodeComponent(tag)}',
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          _LineTabs(
            protocol: protocol,
            lineCard: (index) {
              final line = protocol.lines[index];
              // Steps as cards: Remedies, each If and each Later.
              if (!line.isWritten) {
                final heading = protocol.lineHeading(index);
                return Padding(
                  key: ValueKey('protocol-line-$index'),
                  padding: const EdgeInsets.fromLTRB(
                    PasSpacing.page,
                    PasSpacing.standard,
                    PasSpacing.page,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (heading != null)
                        Padding(
                          padding: const EdgeInsets.only(
                            bottom: PasSpacing.compact,
                          ),
                          child: Text(
                            heading,
                            style: PasTypography.bodyLarge.copyWith(
                              color: colors.evidenceText,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      StepCards(
                        line: line,
                        checkOf: checkOf,
                        onToBuy: (remedy) => _onToBuy(ref, remedy),
                        onTapRemedy: (check) => _tapRemedy(
                          context,
                          ref,
                          protocol,
                          check,
                          viewOnly: viewOnly,
                        ),
                      ),
                    ],
                  ),
                );
              }
              final card = Padding(
                // Under the Remedies heading, no gap of its own.
                padding: EdgeInsets.only(
                  top: protocol.isMultiLine || line.isWritten
                      ? PasSpacing.standard
                      : 0,
                ),
                child: CardList(
                  children: [
                    Padding(
                      key: ValueKey('protocol-line-$index'),
                      padding: const EdgeInsets.all(PasSpacing.comfortable),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (protocol.lineHeading(index) != null ||
                              (line.isWritten && line.note != null))
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: PasSpacing.compact,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text.rich(
                                      TextSpan(
                                        children: [
                                          if (protocol.lineHeading(index)
                                              case final heading?)
                                            TextSpan(
                                              text:
                                                  line.note == null ||
                                                      !line.isWritten
                                                  ? heading
                                                  : '$heading  ',
                                              style: PasTypography.bodyLarge
                                                  .copyWith(
                                                    color: colors.evidenceText,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                          if (line.isWritten &&
                                              line.note != null)
                                            TextSpan(
                                              text: line.note,
                                              style: PasTypography.bodySmall
                                                  .copyWith(
                                                    color:
                                                        colors.conclusionText,
                                                  ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (line.isWritten)
                            _WrittenLine(
                              index: index,
                              oneOfSeveral: protocol.lines.length > 1,
                              line: line,
                              checkOf: checkOf,
                              onTapRemedy: (c) => _tapRemedy(
                                context,
                                ref,
                                protocol,
                                c,
                                viewOnly: viewOnly,
                              ),
                              onAdd: viewOnly
                                  ? null
                                  : () => _addRemedy(
                                      context,
                                      ref,
                                      protocol,
                                      index,
                                    ),
                            )
                          else
                            LineStepsView(
                              line: line,
                              chipFor: (remedy) {
                                final check = checkOf(remedy);
                                return RemedyChip(
                                  key: ValueKey('chip-${remedy.key}'),
                                  check: check,
                                  onTap: () => _tapRemedy(
                                    context,
                                    ref,
                                    protocol,
                                    check,
                                    viewOnly: viewOnly,
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
              // One set of steps: headed like the editor. Multi-line ones
              // are headed by their lines; text as written has its own
              // Remedies under the text.
              return protocol.isMultiLine || line.isWritten
                  ? card
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [const SectionLabel('Remedies'), card],
                    );
            },
          ),
          if (_others(protocol, protocols) case final others
              when others.isNotEmpty) ...[
            SectionLabel('Also for ${protocol.condition}'),
            CardList(
              children: [
                for (final other in others)
                  CardRow(
                    key: ValueKey('also-for-${other.id}'),
                    title: protocolTitle(other),
                    icon: Icons.menu_book_outlined,
                    onTap: () => context.push('/protocol/${other.id}'),
                  ),
              ],
            ),
          ],
          if (protocol.notes != null) ...[
            const SectionLabel('Notes'),
            CardList(
              children: [
                Padding(
                  key: const ValueKey('protocol-notes-view'),
                  padding: const EdgeInsets.all(PasSpacing.comfortable),
                  child: SelectableText(
                    protocol.notes!,
                    style: PasTypography.bodyStandard.copyWith(
                      color: colors.evidenceText,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (protocol.source case final source?) ...[
            const SectionLabel('Source'),
            CardList(
              children: [
                Padding(
                  key: const ValueKey('protocol-source-view'),
                  padding: const EdgeInsets.all(PasSpacing.comfortable),
                  child: SelectableText(
                    source,
                    style: PasTypography.bodyStandard.copyWith(
                      color: colors.evidenceText,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// The user's other protocols for the same condition.
  static List<Protocol> _others(Protocol protocol, List<Protocol> all) => [
    for (final p in all)
      if (p.id != protocol.id && sameCondition(p, protocol)) p,
  ];

  static bool _onToBuy(WidgetRef ref, StepRemedy remedy) {
    final key = toBuyKey(remedy.name ?? remedy.writtenName, remedy.potency);
    return (ref.read(toBuyItemsProvider).value ?? const <ToBuyItem>[]).any(
      (item) => item.key == key,
    );
  }

  /// Settled remedies not on hand at their potency and not on To Buy yet.
  static List<StepRemedy> _notHeld(WidgetRef ref, ProtocolCheck check) => [
    for (final c in check.remedies)
      if ((c.holding == Holding.notOnHand ||
              c.holding == Holding.otherPotency) &&
          !_onToBuy(ref, c.remedy))
        c.remedy,
  ];

  /// Lets the user pick which remedies to buy: a protocol may list some only
  /// in case ("SOS if pain"), so none is ticked for them.
  Future<void> _chooseToBuy(
    BuildContext context,
    WidgetRef ref,
    List<StepRemedy> remedies,
  ) async {
    final picked = await showPasModalSheet<List<StepRemedy>>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        final chosen = <String>{};
        return StatefulBuilder(
          builder: (context, setState) => SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(PasSpacing.comfortable),
                    child: Text(
                      'Which to buy?',
                      style: PasTypography.title.copyWith(
                        color: context.pasColors.evidenceText,
                      ),
                    ),
                  ),
                  for (final remedy in remedies)
                    CheckboxListTile(
                      key: ValueKey('buy-pick-${remedy.key}'),
                      value: chosen.contains(remedy.key),
                      title: Text(remedy.label),
                      controlAffinity: ListTileControlAffinity.leading,
                      onChanged: (on) => setState(() {
                        if (on ?? false) {
                          chosen.add(remedy.key);
                        } else {
                          chosen.remove(remedy.key);
                        }
                      }),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(PasSpacing.comfortable),
                    child: FilledButton(
                      key: const ValueKey('buy-picked'),
                      onPressed: chosen.isEmpty
                          ? null
                          : () => Navigator.pop(context, [
                              for (final r in remedies)
                                if (chosen.contains(r.key)) r,
                            ]),
                      child: Text(
                        chosen.isEmpty
                            ? 'Add to To Buy'
                            : 'Add ${chosen.length} to To Buy',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (picked == null || picked.isEmpty) return;
    final service = ref.read(inventoryServiceProvider);
    for (final remedy in picked) {
      await service.addToBuy(remedy.name!, remedy.potency);
    }
    if (context.mounted) {
      showMessage(
        context,
        picked.length == 1
            ? 'Added ${picked.single.label} to To Buy'
            : 'Added ${picked.length} to To Buy',
      );
    }
  }

  Future<void> _menu(
    BuildContext context,
    WidgetRef ref,
    Protocol protocol,
    List<StepRemedy> notHeld,
  ) async {
    final choice = await showPasModalSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('add-another'),
              leading: const Icon(Icons.add),
              title: Text('Add another for ${protocol.condition}'),
              onTap: () => Navigator.pop(context, 'another'),
            ),
            // Every remedy missing at once; each chip also offers its own.
            if (notHeld.isNotEmpty)
              ListTile(
                key: const ValueKey('choose-to-buy'),
                leading: const Icon(Icons.shopping_basket_outlined),
                title: const Text('Add missing to To Buy…'),
                onTap: () => Navigator.pop(context, 'buy'),
              ),
            ListTile(
              key: const ValueKey('share-protocol'),
              leading: const Icon(Icons.ios_share),
              title: const Text('Share'),
              subtitle: const Text('As a file for someone with Aurum'),
              onTap: () => Navigator.pop(context, 'share'),
            ),
            ListTile(
              key: const ValueKey('delete-protocol'),
              leading: Icon(
                Icons.delete_outline,
                color: context.pasColors.error,
              ),
              title: Text(
                'Delete protocol',
                style: TextStyle(color: context.pasColors.error),
              ),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    if (choice == 'buy') {
      await _chooseToBuy(context, ref, notHeld);
      return;
    }
    if (choice == 'another') {
      await startNewProtocol(context, ref, condition: protocol.condition);
      return;
    }
    if (choice == 'share') {
      await shareProtocols([protocol]);
      return;
    }
    final sure = await confirm(
      context,
      title: 'Delete this protocol?',
      action: 'Delete',
      destructive: true,
    );
    if (!sure || !context.mounted) return;
    final service = ref.read(protocolServiceProvider);
    final repo = ref.read(repositoryProvider);
    await service.delete(protocol.id);
    if (!context.mounted) return;
    context.pop();
    showMessage(context, 'Deleted', onUndo: () => repo.saveProtocol(protocol));
  }

  Future<void> _tapRemedy(
    BuildContext context,
    WidgetRef ref,
    Protocol protocol,
    RemedyCheck check, {
    required bool viewOnly,
  }) async {
    final remedy = check.remedy;
    switch (check.holding) {
      case Holding.onHand:
        final products = check.products;
        await context.push(
          products.length == 1
              ? '/product/${products.single.id}'
              : '/remedy/${Uri.encodeComponent(remedy.name!)}',
        );
      case Holding.unclear:
        if (viewOnly) return;
        await _confirm(context, ref, protocol, remedy);
      case Holding.otherPotency || Holding.notOnHand:
        await _notOnHand(context, ref, protocol, check, viewOnly: viewOnly);
    }
  }

  Future<void> _notOnHand(
    BuildContext context,
    WidgetRef ref,
    Protocol protocol,
    RemedyCheck check, {
    required bool viewOnly,
  }) async {
    final remedy = check.remedy;
    final onList = _onToBuy(ref, remedy);
    final action = await showPasModalSheet<String>(
      context: context,
      builder: (context) {
        final colors = context.pasColors;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(PasSpacing.comfortable),
                child: Column(
                  children: [
                    Text(
                      remedy.label,
                      textAlign: TextAlign.center,
                      style: PasTypography.title.copyWith(
                        color: colors.evidenceText,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (check.holding == Holding.otherPotency)
                          '${youHave(check.held)}.'
                        else
                          'Not in your inventory.',
                        if (remedy.potencyFromNumber)
                          'Written as a number alone, read as '
                              '${remedy.potency!.label}.',
                      ].join(' '),
                      textAlign: TextAlign.center,
                      style: PasTypography.bodySmall.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                  ],
                ),
              ),
              if (!viewOnly && remedy.isSettled)
                ListTile(
                  key: const ValueKey('remedy-to-buy'),
                  leading: const Icon(Icons.shopping_basket_outlined),
                  title: Text(onList ? 'On To Buy' : 'Add to To Buy'),
                  enabled: !onList,
                  onTap: () => Navigator.pop(context, 'buy'),
                ),
              if (!viewOnly)
                ListTile(
                  key: const ValueKey('remedy-add-to-inventory'),
                  leading: const Icon(Icons.add),
                  title: const Text('Add to inventory…'),
                  onTap: () => Navigator.pop(context, 'add'),
                ),
              if (!viewOnly)
                ListTile(
                  key: const ValueKey('remedy-change'),
                  leading: const Icon(Icons.search),
                  title: const Text('Change remedy…'),
                  onTap: () => Navigator.pop(context, 'remedy'),
                ),
              if (!viewOnly)
                ListTile(
                  key: const ValueKey('remedy-potency'),
                  leading: const Icon(Icons.tune),
                  title: const Text('Change potency…'),
                  onTap: () => Navigator.pop(context, 'potency'),
                ),
              if (check.holding == Holding.otherPotency)
                ListTile(
                  key: const ValueKey('remedy-open'),
                  leading: const Icon(Icons.open_in_new),
                  title: Text('Open ${remedy.name}'),
                  onTap: () => Navigator.pop(context, 'open'),
                ),
            ],
          ),
        );
      },
    );
    if (!context.mounted) return;
    switch (action) {
      case 'remedy':
        final name = await pickRemedyName(
          context,
          ref,
          written: remedy.written,
        );
        if (name == null) return;
        await ref
            .read(protocolServiceProvider)
            .save(protocol.replaceRemedy(remedy, remedy.settle(name)));
      case 'potency':
        final changed = await askPotency(context, remedy);
        if (changed == null) return;
        await ref
            .read(protocolServiceProvider)
            .save(protocol.replaceRemedy(remedy, changed));
      case 'buy':
        await ref
            .read(inventoryServiceProvider)
            .addToBuy(remedy.name!, remedy.potency);
        if (context.mounted) showMessage(context, 'Added to To Buy');
      case 'add':
        await context.push(
          '/add',
          extra: AddRequest(
            draft: ProductDraft(
              kind: ProductKind.single,
              name: remedy.name ?? remedy.writtenName,
              potency: remedy.potency,
            ),
          ),
        );
      case 'open':
        await context.push('/remedy/${Uri.encodeComponent(remedy.name!)}');
    }
  }

  Future<void> _confirm(
    BuildContext context,
    WidgetRef ref,
    Protocol protocol,
    StepRemedy remedy,
  ) async {
    final confirmed = await confirmRemedy(
      context,
      ref,
      remedy,
      canRemove: true,
    );
    if (confirmed == null) return;
    await ref
        .read(protocolServiceProvider)
        .save(
          identical(confirmed, notARemedy)
              ? protocol.copyWith(
                  lines: [
                    for (final line in protocol.lines)
                      line.withoutRemedy(remedy),
                  ],
                )
              : protocol.replaceRemedy(remedy, confirmed),
        );
  }

  /// Adds a remedy the import did not find to line [index].
  Future<void> _addRemedy(
    BuildContext context,
    WidgetRef ref,
    Protocol protocol,
    int index,
  ) async {
    final remedy = await askNewRemedy(context, ref);
    if (remedy == null) return;
    await ref
        .read(protocolServiceProvider)
        .save(
          protocol.copyWith(
            lines: [
              for (final (i, line) in protocol.lines.indexed)
                i == index ? line.withRemedy(remedy) : line,
            ],
          ),
        );
  }
}

/// A line of the user's own text (imported): each piece exactly as
/// written, with the remedies found in it marked, then every remedy of the
/// line together at its end, where one the import missed can be added.
class _WrittenLine extends StatelessWidget {
  const _WrittenLine({
    required this.index,
    required this.oneOfSeveral,
    required this.line,
    required this.checkOf,
    required this.onTapRemedy,
    required this.onAdd,
  });

  final int index;
  final bool oneOfSeveral;
  final ProtocolLine line;
  final RemedyCheck Function(StepRemedy) checkOf;
  final void Function(RemedyCheck) onTapRemedy;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final base = PasTypography.bodyStandard.copyWith(
      color: colors.evidenceText,
      height: 1.45,
    );
    final remedies = line.remedies;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (s, step) in line.steps.indexed)
          if (step.text case final text?) ...[
            if (s > 0)
              Divider(height: PasSpacing.generous, color: colors.divider),
            Text.rich(
              key: ValueKey('written-$index-$s'),
              TextSpan(
                style: base,
                children: _marked(text, step.remedies, base, colors),
              ),
            ),
          ],
        if (remedies.isNotEmpty || onAdd != null) ...[
          Divider(height: PasSpacing.generous, color: colors.divider),
          Text(
            oneOfSeveral ? 'Remedies in this line' : 'Remedies',
            style: PasTypography.caption.copyWith(
              color: colors.conclusionText,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final remedy in remedies)
                Builder(
                  builder: (context) {
                    final check = checkOf(remedy);
                    return RemedyChip(
                      key: ValueKey('chip-${remedy.key}'),
                      check: check,
                      onTap: () => onTapRemedy(check),
                    );
                  },
                ),
              if (onAdd != null)
                ActionChip(
                  key: ValueKey('add-remedy-line-$index'),
                  avatar: const Icon(Icons.add, size: 16),
                  label: const Text('Add a remedy'),
                  onPressed: onAdd,
                ),
            ],
          ),
        ],
      ],
    );
  }

  /// [text] with where each remedy was written underlined with dots, so a
  /// chip can be traced to its words.
  static List<InlineSpan> _marked(
    String text,
    List<StepRemedy> remedies,
    TextStyle base,
    PasColorTokens colors,
  ) {
    final spans = remedySpans(text, remedies);
    final result = <InlineSpan>[];
    var at = 0;
    for (final (start, end) in spans) {
      if (start > at) result.add(TextSpan(text: text.substring(at, start)));
      result.add(
        TextSpan(
          text: text.substring(start, end),
          style: base.copyWith(
            decoration: TextDecoration.underline,
            decorationStyle: TextDecorationStyle.dotted,
            decorationColor: colors.conclusionText,
            decorationThickness: 2,
          ),
        ),
      );
      at = end;
    }
    if (at < text.length) result.add(TextSpan(text: text.substring(at)));
    return result;
  }
}

/// A protocol's lines. With two to four, tabs on top show one at a time
/// (1st line, 2nd line…); with more, or long names, a menu with ‹ › to
/// step. With one, just that line.
class _LineTabs extends StatefulWidget {
  const _LineTabs({required this.protocol, required this.lineCard});

  final Protocol protocol;
  final Widget Function(int index) lineCard;

  @override
  State<_LineTabs> createState() => _LineTabsState();
}

class _LineTabsState extends State<_LineTabs> {
  /// More lines than this, or a longer name, and a menu stands in for tabs.
  static const _maxTabs = 4;
  static const _maxTabLabel = 12;

  int _shown = 0;

  @override
  Widget build(BuildContext context) {
    final protocol = widget.protocol;
    final shown = [
      for (final (i, line) in protocol.lines.indexed)
        if (line.steps.isNotEmpty) i,
    ];
    if (shown.length < 2) {
      return Column(children: [for (final i in shown) widget.lineCard(i)]);
    }
    final selected = shown.contains(_shown) ? _shown : shown.first;
    final colors = context.pasColors;
    String label(int i) => protocol.lineHeading(i) ?? lineName(i);
    // Tabs while they fit across the screen: up to four, with short names.
    // Past that, a menu, so no line is ever scrolled out of sight.
    final asTabs =
        shown.length <= _maxTabs &&
        shown.every((i) => label(i).length <= _maxTabLabel);
    final position = shown.indexOf(selected);
    void show(int i) => setState(() => _shown = i);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
          child: asTabs
              ? SizedBox(
                  width: double.infinity,
                  child: CupertinoSlidingSegmentedControl<int>(
                    key: const ValueKey('line-tabs'),
                    groupValue: selected,
                    children: {
                      for (final i in shown)
                        i: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            label(i),
                            key: ValueKey('line-tab-$i'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    },
                    onValueChanged: (i) {
                      if (i != null) show(i);
                    },
                  ),
                )
              : Row(
                  children: [
                    Expanded(
                      child: Material(
                        color: colors.primarySurface,
                        borderRadius: BorderRadius.circular(10),
                        child: PopupMenuButton<int>(
                          key: const ValueKey('line-menu-button'),
                          tooltip: 'Choose a line',
                          initialValue: selected,
                          onSelected: show,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                          itemBuilder: (context) => [
                            for (final i in shown)
                              PopupMenuItem(
                                key: ValueKey('line-pick-$i'),
                                value: i,
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 24,
                                      child: i == selected
                                          ? Icon(
                                              Icons.check,
                                              size: 18,
                                              color: colors.primaryAction,
                                            )
                                          : null,
                                    ),
                                    Flexible(child: Text(label(i))),
                                  ],
                                ),
                              ),
                          ],
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    label(selected),
                                    overflow: TextOverflow.ellipsis,
                                    style: PasTypography.bodyLarge.copyWith(
                                      color: colors.evidenceText,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.unfold_more,
                                  color: colors.primaryAction,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('line-prev'),
                      tooltip: 'Line before',
                      icon: const Icon(Icons.chevron_left),
                      onPressed: position == 0
                          ? null
                          : () => show(shown[position - 1]),
                    ),
                    IconButton(
                      key: const ValueKey('line-next'),
                      tooltip: 'Next line',
                      icon: const Icon(Icons.chevron_right),
                      onPressed: position == shown.length - 1
                          ? null
                          : () => show(shown[position + 1]),
                    ),
                  ],
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            PasSpacing.page,
            PasSpacing.compact,
            PasSpacing.page,
            0,
          ),
          child: Text(
            asTabs
                ? 'Tried in order: the next if no change.'
                : '${position + 1} of ${shown.length} · Tried in order: the '
                      'next if no change.',
            style: PasTypography.caption.copyWith(color: colors.conclusionText),
          ),
        ),
        widget.lineCard(selected),
      ],
    );
  }
}
