import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/free_limit.dart';
import '../../domain/guide.dart';
import '../../domain/product.dart';
import '../../domain/product_draft.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_check.dart';
import '../../domain/protocol_reimport.dart';
import '../../domain/to_buy_item.dart';
import '../common/split_layout.dart';
import '../common/widgets.dart';
import '../paywall/paywall.dart';
import '../product/product_form_screen.dart';
import '../protocols/protocol_widgets.dart' show potencyToGet;
import '../protocols/step_cards.dart';

/// The mark a guide carries in lists: a route between two points.
const guideIcon = Icons.alt_route;

/// "5 questions"; for a guide of steps alone, "2 steps".
String guideSize(Guide g) {
  final q = g.questions.length;
  if (q > 0) return q == 1 ? '1 question' : '$q questions';
  final s = g.endings.length;
  return s == 1 ? '1 step' : '$s steps';
}

/// "5 questions · winter".
String guideShape(Guide g) => [guideSize(g), ...g.tags].join(' · ');

/// A guide in a list: its title, size and tags. Tapping runs it.
class GuideRow extends StatelessWidget {
  const GuideRow({required this.guide, super.key});

  final Guide guide;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return SplitSelected(
      path: '/guide/${guide.id}',
      row: true,
      child: InkWell(
        key: ValueKey('guide-${guide.id}'),
        onTap: () => openPage(context, '/guide/${guide.id}'),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: PasSpacing.comfortable,
            vertical: PasSpacing.standard,
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: context.aurum.heldTint,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(guideIcon, size: 20, color: colors.evidenceText),
              ),
              const SizedBox(width: PasSpacing.standard),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      guide.title,
                      style: PasTypography.bodyLarge.copyWith(
                        color: colors.evidenceText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      guideShape(guide),
                      style: PasTypography.bodySmall.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The guides' fill: indigo, the same in light and dark, under white text.
const guideFill = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF5257B4), Color(0xFF3F4391)],
);

/// A guide as a tile in a two-column grid: its mark, title (two lines at
/// most, then …) and size. Tapping runs it.
class GuideTile extends StatelessWidget {
  const GuideTile({required this.guide, super.key});

  final Guide guide;

  @override
  Widget build(BuildContext context) {
    final size = guideSize(guide);
    return Semantics(
      button: true,
      label: '${guide.title}, guide, $size',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            gradient: guideFill,
            borderRadius: BorderRadius.circular(14),
          ),
          child: InkWell(
            key: ValueKey('guide-${guide.id}'),
            borderRadius: BorderRadius.circular(14),
            onTap: () => openPage(context, '/guide/${guide.id}'),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 96),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(guideIcon, size: 22, color: Colors.white),
                    const SizedBox(height: PasSpacing.compact),
                    Text(
                      guide.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: PasTypography.bodyLarge.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                    // The count sits at the foot, level across a row.
                    const Spacer(),
                    Text(
                      size,
                      style: PasTypography.caption.copyWith(
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Guides as a grid of two columns; one, at the accessibility text sizes,
/// where two would break words.
class GuideGrid extends StatelessWidget {
  const GuideGrid({required this.guides, super.key});

  final List<Guide> guides;

  /// Past this text size a tile has a row to itself.
  static const oneColumnFrom = 1.6;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
    child: LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
        final perRow = scale >= oneColumnFrom ? 1 : 2;
        final width = (constraints.maxWidth - gap * (perRow - 1)) / perRow;
        // Two to a row, both as tall as the taller: a long title never
        // leaves a ragged row.
        return Column(
          children: [
            for (var i = 0; i < guides.length; i += perRow) ...[
              if (i > 0) const SizedBox(height: gap),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = i; j < i + perRow; j++) ...[
                      if (j > i) const SizedBox(width: gap),
                      SizedBox(
                        width: width,
                        child: j < guides.length
                            ? GuideTile(guide: guides[j])
                            : null,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    ),
  );
}

/// Opens the editor on a copy of [guide], saved only on Save: the paywall
/// first if the free version holds one already.
Future<void> startGuideCopy(
  BuildContext context,
  WidgetRef ref,
  Guide guide,
) async {
  final service = ref.read(guideServiceProvider);
  if (!await service.canAddOne()) {
    if (!context.mounted) return;
    final choice = await showPaywall(context);
    if (choice != PaywallResult.unlocked || !context.mounted) return;
  }
  if (!context.mounted) return;
  await context.push('/guide-new?copy=${Uri.encodeQueryComponent(guide.id)}');
}

/// Starts a new guide: the paywall first if the free version holds one
/// already, then its title, then the editor.
Future<void> startNewGuide(BuildContext context, WidgetRef ref) async {
  final service = ref.read(guideServiceProvider);
  if (!await service.canAddOne()) {
    if (!context.mounted) return;
    final choice = await showPaywall(context);
    if (choice != PaywallResult.unlocked || !context.mounted) return;
  }
  if (!context.mounted) return;
  final title = await askText(
    context,
    title: 'New guide',
    hint: 'e.g. Cough',
    action: 'Next',
  );
  if (title == null || title.trim().isEmpty || !context.mounted) return;
  await context.push(
    '/guide-new?title=${Uri.encodeQueryComponent(title.trim())}',
  );
}

/// Names of the remedies the user has, which count as clear when reading
/// what was typed.
List<String> ownedNames(WidgetRef ref) => [
  for (final p in ref.read(productsProvider).value ?? const <Product>[]) p.name,
];

/// What happens on tapping a remedy in a guide: one on hand opens; one
/// not on hand (or at another potency) offers To Buy and adding it.
Future<void> tapGuideRemedy(
  BuildContext context,
  WidgetRef ref,
  RemedyCheck check,
) async {
  final remedy = check.remedy;
  final viewOnly = ref.read(viewOnlyProvider);
  switch (check.holding) {
    case Holding.onHand:
      final products = check.products;
      await context.push(
        products.length == 1
            ? '/product/${products.single.id}'
            : '/remedy/${Uri.encodeComponent(remedy.name!)}',
      );
      return;
    case Holding.unclear:
      showMessage(
        context,
        viewOnly
            ? 'Which remedy this is is still to confirm.'
            : 'Confirm which remedy this is in Edit.',
      );
      return;
    case Holding.otherPotency || Holding.notOnHand:
      break;
  }
  final onList = anyOnToBuy(
    ref.read(toBuyItemsProvider).value ?? const <ToBuyItem>[],
    remedy.name ?? remedy.writtenName,
    remedy.potenciesThatDo,
  );
  if (!context.mounted) return;
  final action = await showSheet<String>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(PasSpacing.comfortable),
            child: Text(
              remedy.labelWithForm,
              textAlign: TextAlign.center,
              style: PasTypography.title.copyWith(
                color: context.pasColors.evidenceText,
              ),
            ),
          ),
          if (!viewOnly)
            ListTile(
              key: const ValueKey('guide-remedy-to-buy'),
              leading: const Icon(Icons.shopping_basket_outlined),
              title: Text(onList ? 'On To Buy' : 'Add to To Buy'),
              enabled: !onList,
              onTap: () => Navigator.pop(context, 'buy'),
            ),
          if (!viewOnly)
            ListTile(
              key: const ValueKey('guide-remedy-add'),
              leading: const Icon(Icons.add),
              title: const Text('Add to inventory'),
              onTap: () => Navigator.pop(context, 'add'),
            ),
          if (check.holding == Holding.otherPotency)
            ListTile(
              key: const ValueKey('guide-remedy-open'),
              leading: const Icon(Icons.open_in_new),
              title: Text('Open ${remedy.name}'),
              onTap: () => Navigator.pop(context, 'open'),
            ),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  switch (action) {
    case 'buy':
      final buy = await potencyToGet(
        context,
        remedy,
        title: 'Which potency to buy?',
      );
      if (buy == null) return;
      await ref
          .read(inventoryServiceProvider)
          .addToBuy(
            remedy.name ?? remedy.writtenName,
            buy.$1,
            note: remedy.form?.toLowerCase(),
          );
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

/// One group of an ending's remedies, as run: the remedies with how they
/// go together, those taken If something applies, and how to take them.
class GuideGroupView extends ConsumerWidget {
  const GuideGroupView({required this.group, this.groupKey, super.key});

  final ProtocolLine group;
  final Key? groupKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    final toBuy = ref.watch(toBuyItemsProvider).value ?? const <ToBuyItem>[];
    // The same cards as a protocol's page: Remedies, each If and Later.
    return Padding(
      key: groupKey,
      padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
      child: StepCards(
        line: group,
        checkOf: (r) => checkRemedy(r, products),
        onTapRemedy: (check) => tapGuideRemedy(context, ref, check),
        onToBuy: (r) =>
            anyOnToBuy(toBuy, r.name ?? r.writtenName, r.potenciesThatDo),
      ),
    );
  }
}

/// A divider reading "or", between groups that are alternatives.
class OrDivider extends StatelessWidget {
  const OrDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: PasSpacing.section,
        vertical: PasSpacing.compact,
      ),
      child: Row(
        children: [
          Expanded(child: Divider(color: colors.divider)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: PasSpacing.compact),
            child: Text(
              'or',
              style: PasTypography.caption.copyWith(
                color: colors.conclusionText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(child: Divider(color: colors.divider)),
        ],
      ),
    );
  }
}

/// What an ending is called: its title, else "Chest cold protocols" (or
/// "Croup, Chest cold" for more than one condition, with [protocols] to
/// name those chosen one by one), else its first remedies, else "A note".
String endingName(GuideEnding e, [List<Protocol> protocols = const []]) {
  if (e.title case final title?) return title;
  if (e.leadsToProtocols) {
    final names = [
      for (final (c, _) in endingSections(e, protocols))
        if (c.isNotEmpty) c,
    ];
    return switch (names) {
      [] => 'Protocols',
      [final one] => '$one protocols',
      _ => names.join(', '),
    };
  }
  final names = [for (final r in e.remedies) r.label];
  if (names.isNotEmpty) {
    return names.length > 2 ? '${names.take(2).join(', ')}…' : names.join(', ');
  }
  return 'A note';
}

/// What an answer or follow-up says in a trail: "Dry and barking", "After
/// midnight: Yes" for a Yes or No answer (which says nothing on its own),
/// "Belladonna 30C: No better" for a step's follow-up.
String exitLabel(
  GuideNode owner,
  int index, [
  List<Protocol> protocols = const [],
]) {
  final label = owner.exits[index].label;
  return switch (owner) {
    final GuideEnding e => '${endingName(e, protocols)}: $label',
    final GuideQuestion q
        when q.text.isNotEmpty && {'yes', 'no'}.contains(label.toLowerCase()) =>
      '${q.text.replaceAll(RegExp(r'[?.:]+$'), '')}: $label',
    _ => label,
  };
}

/// Where [nodeId] is in [guide], on one line: its way in, the last parts
/// kept ("… › Within 24 hours: Yes › Aconite 30C: Next"), each part at
/// most [part] characters, as the start is the same for every step.
String placeLabel(
  Guide guide,
  String nodeId, {
  List<Protocol> protocols = const [],
  int keep = 2,
  int part = 24,
}) {
  final path = guide.pathTo(nodeId) ?? const [];
  if (path.isEmpty) return 'The start';
  String cap(String text) =>
      text.length <= part ? text : '${text.substring(0, part - 1).trim()}…';
  final parts = [for (final (n, i) in path) cap(exitLabel(n, i, protocols))];
  return parts.length <= keep
      ? parts.join(' › ')
      : '… › ${parts.sublist(parts.length - keep).join(' › ')}';
}

/// The whole way to [nodeId], uncut: for VoiceOver.
String fullPlace(
  Guide guide,
  String nodeId, [
  List<Protocol> protocols = const [],
]) {
  final path = guide.pathTo(nodeId) ?? const [];
  if (path.isEmpty) return 'The start';
  return [for (final (n, i) in path) exitLabel(n, i, protocols)].join(', ');
}

/// Guides someone sent, with the [protocols] they open: asks, then adds
/// them all (Pro first, past a free limit), as a guide without its
/// protocols leads nowhere. Protocols the user has word for word are not
/// added twice. True when the guides were added.
Future<bool> receiveGuides(
  BuildContext context,
  WidgetRef ref,
  List<Guide> guides, {
  List<Protocol> protocols = const [],
}) async {
  final repo = ref.read(repositoryProvider);
  final incoming = protocols;
  final kept = await repo.protocols();
  final matched = matchExisting(incoming, kept);
  final fresh = [
    for (final m in matched)
      if (m.kind != ImportKind.same) m.protocol,
  ];
  // One the user has word for word is not added again: the guide opens
  // theirs.
  final theirs = {
    for (final m in matched)
      if (m.same case final kept?) m.protocol.id: kept.id,
  };
  guides = [for (final g in guides) g.withProtocolIds(theirs)];
  if (!context.mounted) return false;
  final names = guides.map((g) => g.title).join(', ');
  final includes = switch (incoming.length) {
    0 => null,
    1 => 'Includes 1 protocol.',
    final count => 'Includes $count protocols.',
  };
  final add = await confirm(
    context,
    title: guides.length == 1 ? 'Add the guide $names?' : 'Add these guides?',
    message: guides.length == 1 ? includes : [names, ?includes].join('\n'),
    action: 'Add',
  );
  if (!add || !context.mounted) return false;
  final pro = ref.read(appServicesProvider).pro.unlocked;
  final guideCount = await repo.guideCount();
  // Everything must fit, or Pro is offered first: never a guide without
  // its protocols.
  final fits =
      canAddGuide(
        currentCount: guideCount + guides.length - 1,
        unlocked: pro,
      ) &&
      protocolsAllowedToAdd(
            currentCount: kept.length,
            requested: fresh.length,
            unlocked: pro,
          ) ==
          fresh.length;
  if (!fits) {
    if (!context.mounted) return false;
    final choice = await showPaywall(context);
    if (choice != PaywallResult.unlocked || !context.mounted) return false;
  }
  final saved = await ref.read(guideServiceProvider).addAll(guides);
  if (saved.isEmpty) {
    if (context.mounted) {
      showMessage(context, 'The free version keeps 1 guide.');
    }
    return false;
  }
  final added = fresh.isEmpty
      ? const <Protocol>[]
      : await ref.read(protocolServiceProvider).addAll(fresh, partial: true);
  if (saved.isNotEmpty || added.isNotEmpty) {
    await repo.setSetting(protocolsOnKey, 'true');
  }
  if (!context.mounted) return true;
  final what = saved.length == 1
      ? saved.single.title
      : '${saved.length} guides';
  showMessage(context, switch (added.length) {
    0 => 'Added $what',
    1 => 'Added $what and 1 protocol',
    final count => 'Added $what and $count protocols',
  });
  return true;
}
