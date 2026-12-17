import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/guide.dart';
import '../../domain/product.dart';
import '../../domain/protocol.dart';
import '../common/widgets.dart';
import '../protocols/protocol_preview_card.dart';
import '../protocols/protocol_sharing.dart';
import 'guide_widgets.dart';

/// Runs a guide: one question at a time, the author's answers as big
/// buttons, the answers so far above (tap one to go back to it), and where
/// it leads at the end. Also the guide's own page: its star, Edit and
/// Share are here.
///
/// [draft] runs a guide being edited ("Try it"), from [startAt], without
/// saving it.
class GuideRunScreen extends ConsumerStatefulWidget {
  const GuideRunScreen({
    required this.guideId,
    this.draft,
    this.startAt,
    super.key,
  });

  final String guideId;
  final Guide? draft;
  final String? startAt;

  @override
  ConsumerState<GuideRunScreen> createState() => _GuideRunScreenState();
}

class _GuideRunScreenState extends ConsumerState<GuideRunScreen> {
  /// The answers given so far: (question id, answer index).
  final _trail = <(String, int)>[];
  String? _at;

  Guide? _guide() {
    if (widget.draft case final draft?) return draft;
    final guides = ref.watch(guidesProvider).value;
    if (guides == null) return null;
    for (final g in guides) {
      if (g.id == widget.guideId) return g;
    }
    return null;
  }

  void _answer(GuideQuestion q, int index) {
    final next = q.answers[index].next;
    if (next == null) {
      showMessage(context, 'Nothing follows this answer yet.');
      return;
    }
    setState(() {
      _trail.add((q.id, index));
      _at = next;
    });
  }

  void _back() => setState(() {
    final (q, _) = _trail.removeLast();
    _at = q;
  });

  /// Back to [index] of the trail, to answer it again.
  void _backTo(int index) => setState(() {
    final (q, _) = _trail[index];
    _trail.removeRange(index, _trail.length);
    _at = q;
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final guide = _guide();
    if (guide == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This guide was deleted.')),
      );
    }
    final at = guide.node(_at ?? widget.startAt ?? guide.rootId) ?? guide.root;
    final trying = widget.draft != null;
    final viewOnly = ref.watch(viewOnlyProvider);

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(
        leading: _trail.isEmpty
            ? IconButton(
                key: const ValueKey('guide-close'),
                tooltip: 'Close',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).maybePop(),
              )
            : IconButton(
                key: const ValueKey('guide-back'),
                tooltip: 'Back',
                icon: const Icon(Icons.arrow_back_ios_new),
                onPressed: _back,
              ),
        title: Text(trying ? 'Try: ${guide.title}' : guide.title),
        actions: [
          if (!trying) ...[
            if (!viewOnly)
              IconButton(
                key: const ValueKey('guide-favorite'),
                tooltip: guide.favorite ? 'Remove from Favorites' : 'Favorite',
                icon: Icon(guide.favorite ? Icons.star : Icons.star_border),
                onPressed: () => ref
                    .read(guideServiceProvider)
                    .save(guide.copyWith(favorite: !guide.favorite)),
              ),
            if (!viewOnly)
              TextButton(
                key: const ValueKey('guide-edit'),
                onPressed: () => context.push('/guide/${guide.id}/edit'),
                child: const Text('Edit'),
              ),
            IconButton(
              key: const ValueKey('guide-menu'),
              tooltip: 'More',
              icon: const Icon(Icons.more_horiz),
              onPressed: () => _menu(guide, viewOnly: viewOnly),
            ),
          ],
        ],
      ),
      body: SafeArea(
        child: ListView(
          key: const ValueKey('guide-run'),
          padding: const EdgeInsets.only(bottom: PasSpacing.section),
          children: [
            if (at is GuideQuestion) _progress(guide, at),
            if (_trail.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  PasSpacing.page,
                  PasSpacing.compact,
                  PasSpacing.page,
                  PasSpacing.compact,
                ),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final (i, (qid, a)) in _trail.indexed)
                      if (guide.node(qid) case final GuideQuestion q)
                        ActionChip(
                          key: ValueKey('trail-$i'),
                          // A pencil: tap to change this answer.
                          avatar: Icon(
                            Icons.edit_outlined,
                            size: 15,
                            color: context.aurum.guides,
                          ),
                          label: Text(_trailLabel(q, a)),
                          tooltip: 'Change this answer',
                          onPressed: () => _backTo(i),
                        ),
                  ],
                ),
              ),
            switch (at) {
              final GuideQuestion q => _question(q),
              final GuideEnding e => _ending(guide, e),
              null => const SizedBox.shrink(),
            },
          ],
        ),
      ),
    );
  }

  /// How far along: a segment for each question of the longest path from
  /// here, those answered and this one filled.
  Widget _progress(Guide guide, GuideQuestion at) {
    final done = _trail.length + 1;
    final total = _trail.length + guide.depthFrom(at.id);
    final colors = context.pasColors;
    final ink = context.aurum.guides;
    return Semantics(
      key: const ValueKey('guide-progress'),
      label: 'Question $done of up to $total',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          PasSpacing.page,
          PasSpacing.tight,
          PasSpacing.page,
          0,
        ),
        child: Row(
          children: [
            for (var i = 0; i < total; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: i < done ? ink : colors.divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// "Dry and barking", or "After midnight: Yes" for a Yes or No answer,
  /// which says nothing on its own.
  static String _trailLabel(GuideQuestion q, int index) {
    final label = q.answers[index].label;
    final yesNo = {'yes', 'no'}.contains(label.toLowerCase());
    if (!yesNo || q.text.isEmpty) return label;
    final short = q.text.replaceAll(RegExp(r'[?.:]+$'), '');
    return '$short: $label';
  }

  Widget _question(GuideQuestion q) {
    final colors = context.pasColors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: PasSpacing.comfortable),
          Text(
            q.text.isEmpty ? 'Question' : q.text,
            key: const ValueKey('guide-question'),
            style: PasTypography.title.copyWith(
              color: colors.evidenceText,
              fontSize: 28,
              height: 1.2,
            ),
          ),
          if (q.hint case final hint?) ...[
            const SizedBox(height: PasSpacing.compact),
            Text(
              hint,
              style: PasTypography.bodyStandard.copyWith(
                color: colors.conclusionText,
              ),
            ),
          ],
          const SizedBox(height: PasSpacing.generous),
          for (final (i, a) in q.answers.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: PasSpacing.standard),
              child: _AnswerButton(
                key: ValueKey('answer-$i'),
                label: a.label,
                empty: a.next == null,
                onTap: () => _answer(q, i),
              ),
            ),
        ],
      ),
    );
  }

  Widget _ending(Guide guide, GuideEnding e) {
    final colors = context.pasColors;
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    final protocols = endingProtocols(
      e,
      ref.watch(protocolsProvider).value ?? const <Protocol>[],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            PasSpacing.page,
            PasSpacing.comfortable,
            PasSpacing.page,
            0,
          ),
          child: Text(
            'YOUR GUIDE RECOMMENDS',
            style: PasTypography.caption.copyWith(
              color: colors.primaryAction,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            PasSpacing.page,
            2,
            PasSpacing.page,
            PasSpacing.standard,
          ),
          child: Text(
            endingName(e),
            key: const ValueKey('guide-ending-title'),
            style: PasTypography.title.copyWith(
              color: colors.evidenceText,
              fontSize: 26,
            ),
          ),
        ),
        if (e.condition case final condition? when protocols.isEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PasSpacing.page,
              0,
              PasSpacing.page,
              PasSpacing.standard,
            ),
            child: Text(
              'No protocols for $condition yet',
              style: PasTypography.bodyStandard.copyWith(
                color: colors.conclusionText,
              ),
            ),
          ),
        ],
        for (final (i, group) in e.groups.indexed) ...[
          if (i > 0) const OrDivider(),
          GuideGroupView(groupKey: ValueKey('guide-group-$i'), group: group),
        ],
        if (e.note case final note?) ...[
          const SizedBox(height: PasSpacing.standard),
          CardList(
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  note,
                  key: const ValueKey('guide-ending-note'),
                  style: PasTypography.bodyStandard.copyWith(
                    color: colors.evidenceText,
                  ),
                ),
              ),
            ],
          ),
        ],
        // Each protocol as a card of its own: what it holds and whether
        // you have it, before opening it.
        if (protocols.isNotEmpty)
          Column(
            key: const ValueKey('guide-protocols'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final p in protocols)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    PasSpacing.page,
                    PasSpacing.standard,
                    PasSpacing.page,
                    0,
                  ),
                  child: ProtocolPreviewCard(
                    key: ValueKey('guide-protocol-${p.id}'),
                    protocol: p,
                    products: products,
                    onTap: () => context.push('/protocol/${p.id}'),
                  ),
                ),
            ],
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            PasSpacing.page,
            PasSpacing.standard,
            PasSpacing.page,
            0,
          ),
          child: OutlinedButton(
            key: const ValueKey('guide-start-over'),
            onPressed: () => setState(() {
              _trail.clear();
              _at = null;
            }),
            child: const Text('Start over'),
          ),
        ),
      ],
    );
  }

  Future<void> _menu(Guide guide, {required bool viewOnly}) async {
    final choice = await showPasModalSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('guide-share'),
              leading: const Icon(Icons.ios_share),
              title: const Text('Share…'),
              onTap: () => Navigator.pop(context, 'share'),
            ),
            if (!viewOnly)
              ListTile(
                key: const ValueKey('guide-duplicate'),
                leading: const Icon(Icons.copy_outlined),
                title: const Text('Duplicate'),
                subtitle: const Text(
                  'A copy to change, saved when you tap Save',
                ),
                onTap: () => Navigator.pop(context, 'duplicate'),
              ),
            ListTile(
              key: const ValueKey('guide-map'),
              leading: const Icon(Icons.account_tree_outlined),
              title: const Text('Map'),
              onTap: () => Navigator.pop(context, 'map'),
            ),
            if (!viewOnly)
              ListTile(
                key: const ValueKey('guide-delete'),
                leading: const Icon(Icons.delete_outline),
                title: const Text('Delete'),
                onTap: () => Navigator.pop(context, 'delete'),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'share':
        final all = ref.read(protocolsProvider).value ?? const <Protocol>[];
        await shareGuide(guide, all);
      case 'map':
        await context.push('/guide/${guide.id}/map');
      case 'duplicate':
        await startGuideCopy(context, ref, guide);
      case 'delete':
        final sure = await confirm(
          context,
          title: 'Delete this guide?',
          action: 'Delete',
          destructive: true,
        );
        if (!sure || !mounted) return;
        final repo = ref.read(repositoryProvider);
        await ref.read(guideServiceProvider).delete(guide.id);
        if (!mounted) return;
        context.pop();
        showMessage(context, 'Deleted', onUndo: () => repo.saveGuide(guide));
    }
  }
}

/// The protocols for [condition] (one of their conditions, any case).
List<Protocol> protocolsFor(String condition, Iterable<Protocol> protocols) =>
    protocolsForCondition(condition, protocols);

class _AnswerButton extends StatelessWidget {
  const _AnswerButton({
    required this.label,
    required this.empty,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool empty;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Material(
      color: colors.elevatedSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: empty ? colors.divider : colors.primaryAction,
          width: 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: PasTypography.bodyLarge.copyWith(
                      color: colors.evidenceText,
                      fontWeight: FontWeight.w600,
                      fontSize: 17,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right, color: colors.primaryAction),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
