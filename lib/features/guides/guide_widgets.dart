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
import '../../domain/to_buy_item.dart';
import '../common/widgets.dart';
import '../paywall/paywall.dart';
import '../product/product_form_screen.dart';

/// The mark a guide carries in lists: a route between two points.
const guideIcon = Icons.alt_route;

/// "5 questions · winter".
String guideShape(Guide g) {
  final n = g.questions.length;
  return ['$n ${n == 1 ? 'question' : 'questions'}', ...g.tags].join(' · ');
}

/// A guide in a list: its title, size and tags. Tapping runs it.
class GuideRow extends StatelessWidget {
  const GuideRow({required this.guide, super.key});

  final Guide guide;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return InkWell(
      key: ValueKey('guide-${guide.id}'),
      onTap: () => context.push('/guide/${guide.id}'),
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
    );
  }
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
    hint: 'What it is for, e.g. Cough',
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
  final key = toBuyKey(remedy.name ?? remedy.writtenName, remedy.potency);
  final onList = (ref.read(toBuyItemsProvider).value ?? const <ToBuyItem>[])
      .any((item) => item.key == key);
  if (!context.mounted) return;
  final action = await showPasModalSheet<String>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(PasSpacing.comfortable),
            child: Text(
              remedy.label,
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
              title: const Text('Add to inventory…'),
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
      await ref
          .read(inventoryServiceProvider)
          .addToBuy(remedy.name ?? remedy.writtenName, remedy.potency);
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

/// One group of an ending's remedies, as run: the remedies with how they
/// go together, those taken If something applies, and how to take them.
class GuideGroupView extends ConsumerWidget {
  const GuideGroupView({
    required this.group,
    required this.chipFor,
    this.groupKey,
    super.key,
  });

  final ProtocolLine group;
  final Widget Function(StepRemedy) chipFor;
  final Key? groupKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final main = group.steps.isEmpty ? null : group.steps.first;
    final ifs = group.steps.skip(1).toList();
    return Container(
      key: groupKey,
      margin: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      decoration: BoxDecoration(
        color: colors.elevatedSurface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (main != null && main.remedies.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: PasSpacing.compact),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final (i, r) in main.remedies.indexed) ...[
                    if (i > 0) JoinLabel(main.taken),
                    chipFor(r),
                  ],
                ],
              ),
            ),
          for (final step in ifs)
            Container(
              padding: const EdgeInsets.symmetric(vertical: PasSpacing.compact),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: colors.divider)),
              ),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  IfTag(step.onlyIf ?? ''),
                  for (final r in step.remedies) chipFor(r),
                ],
              ),
            ),
          if (group.note case final note?)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: PasSpacing.compact),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: colors.divider)),
              ),
              child: Text(
                note,
                style: PasTypography.bodyStandard.copyWith(
                  color: colors.evidenceText,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// What shows between two remedies: "and", "mixed", "⇄ alternate".
class JoinLabel extends StatelessWidget {
  const JoinLabel(this.taken, {super.key, this.onTap});

  final Taken taken;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final text = takenJoin(taken);
    final label = Text(
      onTap == null ? text : '$text ▾',
      style: PasTypography.caption.copyWith(
        color: onTap == null ? colors.conclusionText : colors.primaryAction,
        fontWeight: FontWeight.w600,
      ),
    );
    if (onTap == null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: colors.systemTint,
          borderRadius: BorderRadius.circular(12),
        ),
        child: label,
      );
    }
    return Material(
      color: colors.elevatedSurface,
      shape: StadiumBorder(side: BorderSide(color: colors.primaryAction)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32, minWidth: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Center(widthFactor: 1, child: label),
          ),
        ),
      ),
    );
  }
}

/// "If pain".
class IfTag extends StatelessWidget {
  const IfTag(this.condition, {super.key});

  final String condition;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.systemTint,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        condition.isEmpty ? 'If' : 'If $condition',
        style: PasTypography.caption.copyWith(
          color: colors.evidenceText,
          fontWeight: FontWeight.w700,
        ),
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

/// What an ending is called: its title, else "Chest cold protocols", else
/// its first remedies, else "A note".
String endingName(GuideEnding e) {
  if (e.title case final title?) return title;
  if (e.condition case final c?) return '$c protocols';
  final names = [for (final r in e.remedies) r.label];
  if (names.isNotEmpty) {
    return names.length > 2 ? '${names.take(2).join(', ')}…' : names.join(', ');
  }
  return 'A note';
}

/// Guides someone sent: asks, then adds them (Pro first, past the free
/// limit). True when any were added.
Future<bool> receiveGuides(
  BuildContext context,
  WidgetRef ref,
  List<Guide> guides,
) async {
  final names = guides.map((g) => g.title).join(', ');
  final add = await confirm(
    context,
    title: guides.length == 1 ? 'Add the guide $names?' : 'Add these guides?',
    message: guides.length == 1 ? null : names,
    action: 'Add',
  );
  if (!add || !context.mounted) return false;
  final service = ref.read(guideServiceProvider);
  final existing = await ref.read(repositoryProvider).guideCount();
  final pro = ref.read(appServicesProvider).purchases.isPro;
  // All of them must fit, or Pro is offered first.
  if (!canAddGuide(currentCount: existing + guides.length - 1, unlocked: pro)) {
    if (!context.mounted) return false;
    final choice = await showPaywall(context);
    if (choice == PaywallResult.dismissed || !context.mounted) return false;
  }
  final saved = await service.addAll(guides);
  if (!context.mounted) return saved.isNotEmpty;
  showMessage(
    context,
    saved.isEmpty
        ? 'The free version keeps 1 guide.'
        : saved.length == 1
        ? 'Added ${saved.single.title}'
        : 'Added ${saved.length} guides',
  );
  return saved.isNotEmpty;
}
