import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/guide.dart';
import '../../domain/protocol.dart';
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
    final protocols = ref.watch(protocolsProvider).value ?? const <Protocol>[];
    Widget tree(String? id) {
      if (id == null) {
        return const _Box(
          text: 'Not filled in yet',
          kind: MapKind.empty,
          onTap: null,
          keyName: 'map-empty',
        );
      }
      final node = g!.node(id);
      if (node == null) return const SizedBox.shrink();
      if (node is GuideEnding && !shown.add(id)) {
        return _Box(
          text: 'Same as ${endingName(node)}',
          kind: MapKind.linked,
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
              kind: MapKind.question,
              onTap: editing ? () => Navigator.pop(context, q.id) : null,
              keyName: 'map-${q.id}',
            ),
            Container(
              margin: const EdgeInsets.only(left: 12),
              padding: const EdgeInsets.only(left: 14),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(color: mapQuestionFill, width: 2),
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
                          color: colors.evidenceText,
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
          text: e.leadsToProtocols
              ? _protocolsLabel(
                  endingName(e.copyWith(title: () => null), protocols),
                )
              : e.remedies.isEmpty
              ? (e.note ?? 'A note')
              : e.remedies.map((r) => r.labelWithForm).join(' · '),
          kind: e.leadsToProtocols
              ? MapKind.protocols
              : e.remedies.isEmpty
              ? MapKind.note
              : MapKind.remedies,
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
          children: [
            const _Legend(),
            const SizedBox(height: PasSpacing.standard),
            tree(g.rootId),
          ],
        ),
      ),
    );
  }
}

/// The question boxes' colour, and their lines: the guides' indigo.
const mapQuestionFill = Color(0xFF4B4FA6);

/// What a box on the map is. Questions are square-cornered; endings are
/// round, coloured by kind and ringed, as nothing follows them. The same
/// fills in light and dark, each under white text (contrast tested).
enum MapKind {
  question(mapQuestionFill, 'Question'),
  remedies(Color(0xFF2A7348), 'Remedies'),
  protocols(Color(0xFF7B3A66), 'Protocols'),
  note(Color(0xFF6B675F), 'Note'),
  linked(Color(0xFF6B675F), 'Same as'),
  empty(Color(0x00000000), 'Not filled in');

  const MapKind(this.fill, this.name);
  final Color fill;
  final String name;

  bool get isEnd => this == remedies || this == protocols || this == note;
}

/// Which colour means what.
class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        for (final kind in [
          MapKind.question,
          MapKind.remedies,
          MapKind.protocols,
          MapKind.note,
        ])
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: kind.fill,
                  borderRadius: BorderRadius.circular(kind.isEnd ? 6 : 3),
                ),
              ),
              const SizedBox(width: 5),
              Text(
                kind.name,
                style: PasTypography.caption.copyWith(
                  color: colors.evidenceText,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({
    required this.text,
    required this.kind,
    required this.onTap,
    required this.keyName,
  });

  final String text;
  final MapKind kind;
  final VoidCallback? onTap;
  final String keyName;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final empty = kind == MapKind.empty;
    final radius = kind == MapKind.question
        ? BorderRadius.circular(8)
        : BorderRadius.circular(20);
    final box = Material(
      key: ValueKey(keyName),
      color: empty ? colors.elevatedSurface : kind.fill,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: empty
            ? BorderSide(color: colors.conclusionText)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (kind == MapKind.linked)
                const Padding(
                  padding: EdgeInsets.only(right: 4),
                  child: Icon(Icons.link, size: 16, color: Colors.white),
                ),
              Flexible(
                child: Text(
                  text,
                  style: PasTypography.bodySmall.copyWith(
                    color: empty ? colors.conclusionText : Colors.white,
                    fontWeight: FontWeight.w600,
                    fontStyle: empty ? FontStyle.italic : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!kind.isEnd) return box;
    // An end: a ring around it, a little apart.
    return Semantics(
      container: true,
      label: 'End',
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          border: Border.all(color: kind.fill, width: 1.5),
          borderRadius: BorderRadius.circular(23),
        ),
        child: box,
      ),
    );
  }
}

/// "Bruising protocols" already says what it is; "Croup, Chest cold" is
/// labelled "Protocols: Croup, Chest cold".
String _protocolsLabel(String name) =>
    name == 'Protocols' || name.endsWith(' protocols')
    ? name
    : 'Protocols: $name';
