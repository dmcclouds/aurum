import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/guide.dart';
import 'guide_widgets.dart';

/// A whole guide at a glance, to check it: each question with its answers
/// under it, and where each leads. Read-only; while [editing], tapping a
/// step returns its id so the editor opens it.
class GuideMapScreen extends ConsumerWidget {
  const GuideMapScreen({
    this.guide,
    this.guideId,
    this.editing = false,
    super.key,
  }) : assert(guide != null || guideId != null);

  final Guide? guide;
  final String? guideId;
  final bool editing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    var g = guide;
    if (g == null) {
      for (final x in ref.watch(guidesProvider).value ?? const <Guide>[]) {
        if (x.id == guideId) g = x;
      }
    }
    if (g == null) {
      return Scaffold(appBar: AppBar(title: const Text('Map')));
    }
    final shown = <String>{};
    Widget tree(String? id) {
      if (id == null) {
        return _Box(
          text: '+ Add what follows',
          empty: true,
          onTap: null,
          keyName: 'map-empty',
        );
      }
      final node = g!.node(id);
      if (node == null) return const SizedBox.shrink();
      if (node is GuideEnding && !shown.add(id)) {
        return _Box(
          text: 'Same as ${endingName(node)}',
          linked: true,
          onTap: editing ? () => Navigator.pop(context, id) : null,
          keyName: 'map-linked-$id',
        );
      }
      shown.add(id);
      return switch (node) {
        final GuideQuestion q => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Box(
              text: q.text.isEmpty ? 'A question' : q.text,
              onTap: editing ? () => Navigator.pop(context, q.id) : null,
              keyName: 'map-${q.id}',
            ),
            Container(
              margin: const EdgeInsets.only(left: 12),
              padding: const EdgeInsets.only(left: 14),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(color: colors.primaryAction, width: 2),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final a in q.answers) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 4),
                      child: Text(
                        a.label,
                        style: PasTypography.caption.copyWith(
                          color: colors.primaryAction,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    tree(a.next),
                  ],
                ],
              ),
            ),
          ],
        ),
        final GuideEnding e => _Box(
          text: e.condition != null
              ? 'Protocols: ${e.condition}'
              : e.remedies.isEmpty
              ? (e.note ?? 'A note')
              : e.remedies.map((r) => r.label).join(' · '),
          leaf: true,
          onTap: editing ? () => Navigator.pop(context, e.id) : null,
          keyName: 'map-${e.id}',
        ),
      };
    }

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(title: Text('Map: ${g.title}')),
      body: SafeArea(
        child: ListView(
          key: const ValueKey('guide-map'),
          padding: const EdgeInsets.all(PasSpacing.page),
          children: [tree(g.rootId)],
        ),
      ),
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({
    required this.text,
    required this.onTap,
    required this.keyName,
    this.leaf = false,
    this.empty = false,
    this.linked = false,
  });

  final String text;
  final VoidCallback? onTap;
  final String keyName;
  final bool leaf;
  final bool empty;
  final bool linked;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Material(
      key: ValueKey(keyName),
      color: leaf ? colors.systemTint : colors.elevatedSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: leaf || empty ? colors.primaryAction : colors.divider,
          width: 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (linked)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Icon(Icons.link, size: 16, color: colors.evidenceText),
                ),
              Flexible(
                child: Text(
                  text,
                  style: PasTypography.bodySmall.copyWith(
                    color: empty ? colors.primaryAction : colors.evidenceText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
