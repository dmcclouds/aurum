import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/guide.dart';
import '../../domain/protocol.dart';
import '../common/source_section.dart';
import '../common/split_layout.dart';
import '../common/widgets.dart';
import '../protocols/protocol_sharing.dart';
import 'guide_widgets.dart';
import 'protocol_picker.dart';

/// Runs a guide: from its first question or step, the author's answers as big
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
  /// The answers and follow-ups taken so far: in which guide, from which
  /// node, which of its exits. A Go to another guide carries on there.
  final _trail = <({String guide, String node, int exit})>[];

  /// Where it is now: a guide (null: the one opened) and a node in it.
  String? _atGuide;
  String? _at;

  Guide? _guideById(String id) {
    if (widget.draft case final draft? when id == widget.guideId) return draft;
    final guides = ref.watch(guidesProvider).value;
    if (guides == null) return null;
    for (final g in guides) {
      if (g.id == id) return g;
    }
    return null;
  }

  /// Takes exit [index] of [owner] in [guide]: to what follows it, or, for
  /// a link, to the start of that guide.
  void _take(Guide guide, GuideNode owner, int index) {
    final next = owner.exits[index].next;
    final node = next == null ? null : guide.node(next);
    if (node == null) {
      showMessage(context, 'Nothing follows this answer yet.');
      return;
    }
    final taken = (guide: guide.id, node: owner.id, exit: index);
    if (node is GuideLink) {
      final target = _guideById(node.guideId);
      if (target == null) {
        showMessage(context, 'That guide was deleted.');
        return;
      }
      setState(() {
        _trail.add(taken);
        _atGuide = target.id;
        _at = target.rootId;
      });
      return;
    }
    setState(() {
      _trail.add(taken);
      _at = next;
    });
  }

  void _back() => _backTo(_trail.length - 1);

  /// Back to [index] of the trail, to answer it again.
  void _backTo(int index) => setState(() {
    final taken = _trail[index];
    _trail.removeRange(index, _trail.length);
    _atGuide = taken.guide;
    _at = taken.node;
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final guide = _guideById(_atGuide ?? widget.guideId);
    final protocols = ref.watch(protocolsProvider).value ?? const <Protocol>[];
    if (guide == null) {
      return Scaffold(
        appBar: AppBar(automaticallyImplyLeading: showsBack(context)),
        body: const Center(child: Text('This guide was deleted.')),
      );
    }
    final at =
        guide.node(
          _at ?? (_atGuide == null ? widget.startAt : null) ?? guide.rootId,
        ) ??
        guide.start;
    final trying = widget.draft != null;
    final viewOnly = ref.watch(viewOnlyProvider);

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(
        automaticallyImplyLeading: showsBack(context),
        // Beside the list on iPad, the first question has nothing to close.
        leading: _trail.isEmpty && !showsBack(context)
            ? null
            : _trail.isEmpty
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
                onPressed: () => openEditor(context, '/guide/${guide.id}'),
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
                    for (final (i, taken) in _trail.indexed)
                      if (_guideById(taken.guide) case final from?)
                        if (from.node(taken.node) case final owner?) ...[
                          ActionChip(
                            key: ValueKey('trail-$i'),
                            // A pencil: tap to change this answer.
                            avatar: Icon(
                              Icons.edit_outlined,
                              size: 15,
                              color: context.aurum.guides,
                            ),
                            label: Text(
                              exitLabel(owner, taken.exit, protocols),
                            ),
                            tooltip: 'Change this answer',
                            onPressed: () => _backTo(i),
                          ),
                          // Carried on in another guide: where it came from.
                          if ((i + 1 < _trail.length
                                  ? _trail[i + 1].guide
                                  : guide.id) !=
                              taken.guide)
                            ActionChip(
                              key: ValueKey('trail-from-$i'),
                              avatar: Icon(
                                Icons.undo,
                                size: 15,
                                color: context.aurum.guides,
                              ),
                              label: Text('From ${from.title}'),
                              tooltip: 'Back to ${from.title}',
                              onPressed: () => _backTo(i),
                            ),
                        ],
                  ],
                ),
              ),
            switch (at) {
              final GuideQuestion q => _question(guide, q),
              final GuideEnding e => _ending(guide, e),
              GuideLink() || null => const SizedBox.shrink(),
            },
            // Where it came from, on its first screen.
            if (at?.id == guide.rootId &&
                (_trail.isEmpty || _trail.last.guide != guide.id))
              SourceSection(source: guide.source, reference: guide.reference),
          ],
        ),
      ),
    );
  }

  /// How far along: a segment for each question of the longest path from
  /// here, those answered and this one filled.
  Widget _progress(Guide guide, GuideQuestion at) {
    // Questions answered, in any guide on the way; a step's follow-up is
    // not one.
    final answered = [
      for (final t in _trail)
        if (_guideById(t.guide)?.node(t.node) is GuideQuestion) t,
    ].length;
    final done = answered + 1;
    final total = answered + guide.depthFrom(at.id);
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

  Widget _question(Guide guide, GuideQuestion q) {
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
                onTap: () => _take(guide, q, i),
              ),
            ),
        ],
      ),
    );
  }

  Widget _ending(Guide guide, GuideEnding e) {
    final colors = context.pasColors;
    final all = ref.watch(protocolsProvider).value ?? const <Protocol>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // A note recommends nothing: it only says what the author wrote.
        if (e.isNote)
          const SizedBox(height: PasSpacing.comfortable)
        else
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
            endingName(e, all),
            key: const ValueKey('guide-ending-title'),
            style: PasTypography.title.copyWith(
              color: colors.evidenceText,
              fontSize: 26,
            ),
          ),
        ),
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
        // Each protocol as a card of its own, under its condition:
        // its title and shape. Its remedies, and which are on hand, show
        // on the protocol.
        if (e.chooseOne && endingProtocols(e, all).length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PasSpacing.page,
              PasSpacing.standard,
              PasSpacing.page,
              0,
            ),
            child: Text(
              'Choose one',
              key: const ValueKey('guide-choose-one'),
              style: PasTypography.bodyLarge.copyWith(
                color: colors.evidenceText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        if (e.leadsToProtocols)
          EndingProtocolCards(
            key: const ValueKey('guide-protocols'),
            ending: e,
            protocols: all,
            keyPrefix: 'guide-protocol',
            onOpen: (p) => context.push('/protocol/${p.id}'),
          ),
        // What may come next, each named by the author ("No better",
        // "Next"): no heading, as the names say when to tap them.
        if (e.followUps.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PasSpacing.page,
              PasSpacing.generous,
              PasSpacing.page,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, a) in e.followUps.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: PasSpacing.standard),
                    child: _AnswerButton(
                      key: ValueKey('follow-up-$i'),
                      label: a.label,
                      empty: a.next == null,
                      onTap: () => _take(guide, e, i),
                    ),
                  ),
              ],
            ),
          ),
        // Not on a first step: it is already the start.
        if (_trail.isNotEmpty)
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
                _atGuide = null;
                _at = null;
              }),
              child: const Text('Start over'),
            ),
          ),
      ],
    );
  }

  Future<void> _menu(Guide guide, {required bool viewOnly}) async {
    final choice = await showSheet<String>(
      context: context,
      // Scrolls at the largest text sizes, where it is taller than the
      // screen.
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                key: const ValueKey('guide-share'),
                leading: const Icon(Icons.ios_share),
                title: const Text('Share'),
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
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'share':
        final all = ref.read(protocolsProvider).value ?? const <Protocol>[];
        await shareGuide(
          guide,
          all,
          allGuides: ref.read(guidesProvider).value ?? const <Guide>[],
        );
      case 'map':
        await context.push('/guide/${guide.id}/map');
      case 'duplicate':
        await startGuideCopy(context, ref, guide);
      case 'delete':
        final goingTo = [
          for (final g in ref.read(guidesProvider).value ?? const <Guide>[])
            if (g.id != guide.id && g.linkedGuideIds.contains(guide.id))
              g.title,
        ];
        final sure = await confirm(
          context,
          title: 'Delete this guide?',
          message: goingTo.isEmpty
              ? null
              : '${goingTo.join(', ')} ${goingTo.length == 1 ? 'goes' : 'go'} '
                    'to it, and will show it as deleted.',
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
