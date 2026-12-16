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
import '../../domain/remedy_finder.dart';
import '../../domain/to_buy_item.dart';
import '../common/widgets.dart';
import '../product/product_form_screen.dart';
import 'protocol_editor.dart';
import 'protocol_sharing.dart';
import 'protocol_widgets.dart';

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
    // What is on To Buy changes the summary's button.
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
                Text(
                  [protocol.conditions.join(', '), ?protocol.name].join(' · '),
                  key: const ValueKey('protocol-title'),
                  style: PasTypography.headline.copyWith(
                    color: colors.evidenceText,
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
          if (check.total > 0)
            CardList(
              children: [
                Padding(
                  key: const ValueKey('protocol-summary'),
                  padding: const EdgeInsets.all(PasSpacing.comfortable),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        check.heading,
                        style: PasTypography.bodyLarge.copyWith(
                          color: colors.evidenceText,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (!check.allOnHand)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            _notHeldLine(check),
                            style: PasTypography.bodySmall.copyWith(
                              color: colors.conclusionText,
                            ),
                          ),
                        ),
                      if (!viewOnly && _notHeld(ref, check).isNotEmpty)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            key: const ValueKey('choose-to-buy'),
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                            ),
                            onPressed: () => _chooseToBuy(
                              context,
                              ref,
                              _notHeld(ref, check),
                            ),
                            icon: const Icon(Icons.shopping_basket_outlined),
                            label: const Text('Add to To Buy…'),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          for (final (index, line) in protocol.lines.indexed)
            if (line.steps.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: PasSpacing.standard),
                child: CardList(
                  children: [
                    Padding(
                      key: ValueKey('protocol-line-$index'),
                      padding: const EdgeInsets.all(PasSpacing.comfortable),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (protocol.lineHeading(index) != null ||
                              line.note != null)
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
                                              text: line.note == null
                                                  ? heading
                                                  : '$heading  ',
                                              style: PasTypography.bodyLarge
                                                  .copyWith(
                                                    color: colors.evidenceText,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                          if (line.note != null)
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
                                  // Choose one: whether this option is on
                                  // hand, since only one is needed.
                                  if (protocol.chooseOne &&
                                      line.remedies.isNotEmpty)
                                    CheckPill(
                                      key: ValueKey('option-pill-$index'),
                                      check: ProtocolCheck([
                                        for (final r in line.remedies)
                                          checkOf(r),
                                      ]),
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
                            for (final (s, step) in line.steps.indexed) ...[
                              if (s > 0)
                                Divider(
                                  height: PasSpacing.generous,
                                  color: colors.divider,
                                ),
                              _StepView(
                                step: step,
                                checkOf: checkOf,
                                onTapRemedy: (c) => _tapRemedy(
                                  context,
                                  ref,
                                  protocol,
                                  c,
                                  viewOnly: viewOnly,
                                ),
                              ),
                            ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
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

  /// "Aconite: you have 30C, not 200C. Rhus tox: none."
  static String _notHeldLine(ProtocolCheck check) => [
    for (final c in check.remedies)
      switch (c.holding) {
        Holding.otherPotency =>
          '${c.remedy.name}: ${youHave(c.held).toLowerCase()}, not '
              '${c.remedy.potency?.label}.',
        Holding.notOnHand => '${c.remedy.label}: none.',
        Holding.unclear =>
          c.remedy.isSettled
              ? '${c.remedy.label}: which potency?'
              : '"${c.remedy.writtenName}": which remedy?',
        Holding.onHand => null,
      },
  ].nonNulls.join(' ');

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

class _StepView extends StatelessWidget {
  const _StepView({
    required this.step,
    required this.checkOf,
    required this.onTapRemedy,
  });

  final ProtocolStep step;
  final RemedyCheck Function(StepRemedy) checkOf;
  final void Function(RemedyCheck) onTapRemedy;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final join = switch (step.taken) {
      Taken.alternately => '⇄ alternately',
      Taken.together => '+ together',
      Taken.unstated => '·',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (step.onlyIf != null)
          Padding(
            padding: const EdgeInsets.only(bottom: PasSpacing.compact),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: colors.systemTint,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'Only if ${step.onlyIf}',
                style: PasTypography.caption.copyWith(
                  color: colors.evidenceText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final (i, remedy) in step.remedies.indexed) ...[
              if (i > 0)
                Text(
                  join,
                  style: PasTypography.caption.copyWith(
                    color: colors.conclusionText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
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
            ],
          ],
        ),
        if (step.frequency != null || step.dose != null)
          Padding(
            padding: const EdgeInsets.only(top: PasSpacing.compact),
            child: Text.rich(
              TextSpan(
                text: step.frequency ?? '',
                style: PasTypography.bodyStandard.copyWith(
                  color: colors.evidenceText,
                ),
                children: [
                  if (step.dose != null)
                    TextSpan(
                      text:
                          '${step.frequency == null ? '' : ' · '}${step.dose}',
                      style: TextStyle(color: colors.conclusionText),
                    ),
                ],
              ),
            ),
          ),
        if (step.note != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              step.note!,
              style: PasTypography.bodySmall.copyWith(
                color: colors.conclusionText,
              ),
            ),
          ),
      ],
    );
  }
}
