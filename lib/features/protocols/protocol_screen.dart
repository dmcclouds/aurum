import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/product.dart';
import '../../domain/product_draft.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_check.dart';
import '../../domain/to_buy_item.dart';
import '../common/widgets.dart';
import '../product/product_form_screen.dart';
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
    RemedyCheck checkOf(StepRemedy remedy) =>
        check.remedies.firstWhere((c) => c.remedy.key == remedy.key);

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(
        actions: [
          if (!viewOnly) ...[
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
                  protocol.conditions.join(', '),
                  style: PasTypography.headline.copyWith(
                    color: colors.evidenceText,
                  ),
                ),
                if (protocol.name != null || protocol.source != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      [?protocol.name, ?protocol.source].join(' · '),
                      style: PasTypography.bodySmall.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                  ),
                if (protocol.tags.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: PasSpacing.compact),
                    child: Text(
                      protocol.tags.join(' · '),
                      style: PasTypography.caption.copyWith(
                        color: colors.conclusionText,
                        fontWeight: FontWeight.w600,
                      ),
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
                        check.allOnHand
                            ? 'All ${check.total} on hand'
                            : '${check.onHand} of ${check.total} on hand',
                        style: PasTypography.bodyLarge.copyWith(
                          color: colors.evidenceText,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (!check.allOnHand)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            _missingLine(check),
                            style: PasTypography.bodySmall.copyWith(
                              color: colors.conclusionText,
                            ),
                          ),
                        ),
                      if (!viewOnly && _missing(ref, check).isNotEmpty)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            key: const ValueKey('missing-to-buy'),
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                            ),
                            onPressed: () async {
                              final missing = _missing(ref, check);
                              final service = ref.read(
                                inventoryServiceProvider,
                              );
                              for (final remedy in missing) {
                                await service.addToBuy(
                                  remedy.name!,
                                  remedy.potency,
                                );
                              }
                              if (context.mounted) {
                                showMessage(
                                  context,
                                  missing.length == 1
                                      ? 'Added ${missing.single.label} to To Buy'
                                      : 'Added ${missing.length} to To Buy',
                                );
                              }
                            },
                            icon: const Icon(Icons.shopping_basket_outlined),
                            label: const Text('Add missing to To Buy'),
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
                          if (protocol.lineHeading(index) case final heading?)
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: PasSpacing.compact,
                              ),
                              child: Text.rich(
                                TextSpan(
                                  text: heading,
                                  style: PasTypography.bodyLarge.copyWith(
                                    color: colors.evidenceText,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  children: [
                                    if (line.note != null)
                                      TextSpan(
                                        text: '  ${line.note}',
                                        style: PasTypography.bodySmall.copyWith(
                                          color: colors.conclusionText,
                                          fontWeight: FontWeight.w400,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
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
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
              child: Text(
                protocol.notes!,
                style: PasTypography.bodyStandard.copyWith(
                  color: colors.evidenceText,
                ),
              ),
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
  static List<StepRemedy> _missing(WidgetRef ref, ProtocolCheck check) => [
    for (final c in check.remedies)
      if ((c.holding == Holding.notOnHand ||
              c.holding == Holding.otherPotency) &&
          !_onToBuy(ref, c.remedy))
        c.remedy,
  ];

  /// "Aconite: you have 30C, not 200C. Rhus tox: none."
  static String _missingLine(ProtocolCheck check) => [
    for (final c in check.remedies)
      switch (c.holding) {
        Holding.otherPotency =>
          '${c.remedy.name}: ${youHave(c.held).toLowerCase()}, not '
              '${c.remedy.potency?.label}.',
        Holding.notOnHand => '${c.remedy.label}: none.',
        Holding.unclear => '"${c.remedy.writtenName}": which remedy?',
        Holding.onHand => null,
      },
  ].nonNulls.join(' ');

  Future<void> _menu(
    BuildContext context,
    WidgetRef ref,
    Protocol protocol,
  ) async {
    final delete = await showPasModalSheet<bool>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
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
              onTap: () => Navigator.pop(context, true),
            ),
          ],
        ),
      ),
    );
    if (delete != true || !context.mounted) return;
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
        await _chooseName(context, ref, protocol, remedy);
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

  Future<void> _chooseName(
    BuildContext context,
    WidgetRef ref,
    Protocol protocol,
    StepRemedy remedy,
  ) async {
    final owned = ref.read(ownNamesProvider);
    final products = ref.read(productsProvider).value ?? const <Product>[];
    final choices = remedy.choices(owned: owned);
    const keep = '\u0000keep';
    final chosen = await showPasModalSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        final colors = context.pasColors;
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(PasSpacing.comfortable),
                  child: Text(
                    choices.isEmpty
                        ? '"${remedy.writtenName}" is not a remedy Aurum knows'
                        : '"${remedy.writtenName}" could be',
                    textAlign: TextAlign.center,
                    style: PasTypography.title.copyWith(
                      color: colors.evidenceText,
                    ),
                  ),
                ),
                for (final name in choices)
                  ListTile(
                    key: ValueKey('choose-$name'),
                    title: Text(name),
                    trailing: switch (checkRemedy(
                      remedy.settle(name),
                      products,
                    )) {
                      RemedyCheck(held: final held) when held.isNotEmpty =>
                        Text(
                          youHave(held),
                          style: PasTypography.caption.copyWith(
                            color: colors.conclusionText,
                          ),
                        ),
                      _ => null,
                    },
                    onTap: () => Navigator.pop(context, name),
                  ),
                ListTile(
                  key: const ValueKey('keep-as-written'),
                  title: const Text('Keep as written'),
                  subtitle: Text(remedy.writtenName),
                  onTap: () => Navigator.pop(context, keep),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (chosen == null) return;
    final settled = remedy.settle(chosen == keep ? remedy.writtenName : chosen);
    final updated = protocol.replaceRemedy(
      remedy,
      settled,
      onlyUnsettled: true,
    );
    await ref.read(protocolServiceProvider).save(updated);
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
    final join = step.taken == Taken.alternately
        ? '⇄ alternately'
        : '+ together';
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
