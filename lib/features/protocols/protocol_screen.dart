import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/product.dart';
import '../../domain/product_draft.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_check.dart';
import '../../domain/protocol_search.dart';
import '../../domain/shorthand.dart';
import '../../domain/to_buy_item.dart';
import '../common/source_section.dart';
import '../common/split_layout.dart';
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
        appBar: AppBar(automaticallyImplyLeading: showsBack(context)),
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
        automaticallyImplyLeading: showsBack(context),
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
              onPressed: () => openEditor(context, '/protocol/${protocol.id}'),
              child: const Text('Edit'),
            ),
            IconButton(
              key: const ValueKey('protocol-menu'),
              tooltip: 'More',
              icon: const Icon(Icons.more_horiz),
              onPressed: () => _menu(context, ref, protocol),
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
                Semantics(
                  header: true,
                  // Long-press to copy it, as in Notes.
                  child: SelectableText(
                    protocol.conditions.join(', '),
                    key: const ValueKey('protocol-title'),
                    contextMenuBuilder: titleCopyMenu,
                    style: PasTypography.display.copyWith(
                      color: colors.evidenceText,
                    ),
                  ),
                ),
                // Where it came from, under what it is for.
                if (protocol.source != null || protocol.reference != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: SourceLine(
                      source: protocol.source,
                      reference: protocol.reference,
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
            lineCard: (index, {required bool picked}) {
              final line = protocol.lines[index];
              // Its heading only where no tabs name it already.
              final heading = picked ? null : protocol.lineHeading(index);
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
            // Named for its level, as in the editor: a line has its own.
            const SectionLabel('Protocol note'),
            CardList(
              children: [
                Container(
                  key: const ValueKey('protocol-notes-view'),
                  width: double.infinity,
                  padding: const EdgeInsets.all(PasSpacing.comfortable),
                  // Read as written: from the left, full width.
                  child: SelectableText(
                    protocol.notes!,
                    textAlign: TextAlign.start,
                    style: PasTypography.bodyStandard.copyWith(
                      color: colors.evidenceText,
                    ),
                  ),
                ),
              ],
            ),
          ],
          // Its shorthand spelled out once, for anyone new to it.
          if (shorthandInProtocol(protocol) case final terms
              when terms.isNotEmpty) ...[
            const SectionLabel('Shorthand'),
            CardList(
              key: const ValueKey('shorthand-key'),
              children: [
                for (final term in terms)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: PasSpacing.comfortable,
                      vertical: PasSpacing.standard,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 72,
                          child: Text(
                            term.written,
                            style: PasTypography.bodyStandard.copyWith(
                              color: colors.evidenceText,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            term.meaning,
                            style: PasTypography.bodyStandard.copyWith(
                              color: colors.evidenceText,
                            ),
                          ),
                        ),
                      ],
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
    return anyOnToBuy(
      ref.read(toBuyItemsProvider).value ?? const <ToBuyItem>[],
      remedy.name ?? remedy.writtenName,
      remedy.potenciesThatDo,
    );
  }

  Future<void> _menu(
    BuildContext context,
    WidgetRef ref,
    Protocol protocol,
  ) async {
    final choice = await showSheet<String>(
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
            ListTile(
              key: const ValueKey('duplicate-protocol'),
              leading: const Icon(Icons.copy_outlined),
              title: const Text('Duplicate'),
              subtitle: const Text('A copy to change, saved when you tap Save'),
              onTap: () => Navigator.pop(context, 'duplicate'),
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
    if (choice == 'another') {
      await startNewProtocol(context, ref, condition: protocol.condition);
      return;
    }
    if (choice == 'share') {
      await shareProtocols([protocol]);
      return;
    }
    if (choice == 'duplicate') {
      await startNewProtocol(context, ref, copyOf: protocol.id);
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
    final action = await showSheet<String>(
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
                      remedy.labelWithForm,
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
        final buy = await potencyToGet(
          context,
          remedy,
          title: 'Which potency to buy?',
        );
        if (buy == null) return;
        // The form, when the protocol says one, as a note: any form will
        // do, but it is there to see when buying.
        await ref
            .read(inventoryServiceProvider)
            .addToBuy(remedy.name!, buy.$1, note: remedy.form?.toLowerCase());
        if (context.mounted) showMessage(context, 'Added to To Buy');
      case 'add':
        final add = await potencyToGet(
          context,
          remedy,
          title: 'Which potency to add?',
        );
        if (add == null || !context.mounted) return;
        await context.push(
          '/add',
          extra: AddRequest(
            draft: ProductDraft(
              kind: ProductKind.single,
              name: remedy.name ?? remedy.writtenName,
              potency: add.$1,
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
    final confirmed = await confirmRemedy(context, ref, remedy);
    if (confirmed == null) return;
    await ref
        .read(protocolServiceProvider)
        .save(protocol.replaceRemedy(remedy, confirmed));
  }
}

/// A protocol's lines. With two to four, tabs on top show one at a time
/// (1st line, 2nd line…); with more, or long names, a menu with ‹ › to
/// step. With one, just that line.
class _LineTabs extends StatefulWidget {
  const _LineTabs({required this.protocol, required this.lineCard});

  final Protocol protocol;

  /// A line's card; [picked] when tabs or a menu above name it.
  final Widget Function(int index, {required bool picked}) lineCard;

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
      return Column(
        children: [for (final i in shown) widget.lineCard(i, picked: false)],
      );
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
                        child: InkWell(
                          key: const ValueKey('line-menu-button'),
                          borderRadius: BorderRadius.circular(10),
                          onTap: () async {
                            final i = await pickOne(
                              context,
                              title: 'Choose a line',
                              options: shown,
                              selected: selected,
                              label: label,
                              keyOf: (i) => ValueKey('line-pick-$i'),
                            );
                            if (i != null) show(i);
                          },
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
        if (!asTabs)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PasSpacing.page,
              PasSpacing.compact,
              PasSpacing.page,
              0,
            ),
            child: Text(
              '${position + 1} of ${shown.length}',
              style: PasTypography.caption.copyWith(
                color: colors.conclusionText,
              ),
            ),
          ),
        widget.lineCard(selected, picked: true),
      ],
    );
  }
}
