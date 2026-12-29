import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/guide.dart';
import '../../domain/protocol.dart';
import '../common/widgets.dart';
import 'guide_widgets.dart';

/// A whole guide at a glance, to check it: each question with its answers
/// under it, each step with its follow-ups, and where each leads. Every
/// node is drawn once, at its home (its first way in); anywhere else a
/// dashed Go to chip names it and where it is, and tapping the chip goes
/// to it, so a path that joins another or loops back stays readable. A link
/// to another guide is a chip too, which opens that guide's map.
/// Read-only; while [editing], tapping a box returns its id so the editor
/// opens it.
class GuideMapScreen extends ConsumerStatefulWidget {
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
  ConsumerState<GuideMapScreen> createState() => _GuideMapScreenState();
}

class _GuideMapScreenState extends ConsumerState<GuideMapScreen> {
  final _keys = <String, GlobalKey>{};

  /// The box just gone to from a chip, briefly marked.
  String? _marked;

  GlobalKey _keyFor(String id) => _keys.putIfAbsent(id, GlobalKey.new);

  Future<void> _goTo(String id) async {
    final target = _keys[id]?.currentContext;
    if (target == null) return;
    setState(() => _marked = id);
    await Scrollable.ensureVisible(
      target,
      alignment: 0.3,
      duration: const Duration(milliseconds: 300),
    );
    await Future<void>.delayed(const Duration(milliseconds: 1600));
    if (mounted && _marked == id) setState(() => _marked = null);
  }

  Future<void> _showUses(Guide g, String id, List<Protocol> protocols) =>
      showSheet<void>(
        context: context,
        builder: (context) {
          final colors = context.pasColors;
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.all(PasSpacing.comfortable),
                  child: Text(
                    'Reached from',
                    style: PasTypography.title.copyWith(
                      color: colors.evidenceText,
                    ),
                  ),
                ),
                for (final (n, i) in g.usesOf(id))
                  ListTile(
                    title: Text(exitLabel(n, i, protocols)),
                    subtitle: Text(
                      placeLabel(g, n.id, protocols: protocols),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final guides = ref.watch(guidesProvider).value ?? const <Guide>[];
    var g = widget.guide;
    if (g == null) {
      for (final x in guides) {
        if (x.id == widget.guideId) g = x;
      }
    }
    if (g == null) {
      return Scaffold(appBar: AppBar(title: const Text('Map')));
    }
    final guide = g;
    final protocols = ref.watch(protocolsProvider).value ?? const <Protocol>[];
    String? guideTitle(String id) {
      for (final x in guides) {
        if (x.id == id) return x.title;
      }
      return null;
    }

    String name(GuideNode node) => switch (node) {
      final GuideQuestion q => q.text.isEmpty ? 'A question' : q.text,
      final GuideEnding e => endingName(e, protocols),
      final GuideLink l => guideTitle(l.guideId) ?? 'A deleted guide',
    };

    VoidCallback? edit(String id) =>
        widget.editing ? () => Navigator.pop(context, id) : null;

    late final Widget Function(String? id, String? ownerId, int index) tree;

    /// Its exits, each label over what follows it.
    Widget exits(GuideNode node, Color line) => Container(
      margin: const EdgeInsets.only(left: 12),
      padding: const EdgeInsets.only(left: 14),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: line, width: 2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, a) in node.exits.indexed) ...[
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
            tree(a.next, node.id, i),
          ],
        ],
      ),
    );

    /// "Also from 2 places", under a node reached more than one way.
    Widget? alsoFrom(String id) {
      final others = guide.usesOf(id).length - 1;
      if (others < 1) return null;
      return TextButton(
        key: ValueKey('map-uses-$id'),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          minimumSize: const Size(0, kMinInteractiveDimension),
        ),
        onPressed: () => _showUses(guide, id, protocols),
        child: Text(
          others == 1 ? 'Also from 1 place' : 'Also from $others places',
        ),
      );
    }

    Widget marked(String id, Widget child) => AnimatedContainer(
      key: _keyFor(id),
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: _marked == id ? colors.primaryAction : Colors.transparent,
          width: 2,
        ),
      ),
      child: child,
    );

    tree = (id, ownerId, index) {
      if (id == null) {
        return const _Box(
          text: 'Not filled in yet',
          kind: MapKind.empty,
          onTap: null,
          keyName: 'map-empty',
        );
      }
      final node = guide.node(id);
      if (node == null) return const SizedBox.shrink();
      if (node is GuideLink) {
        final title = guideTitle(node.guideId);
        return _GoTo(
          keyName: 'map-guide-$id',
          icon: Icons.north_east,
          text: 'Go to ${title ?? 'a deleted guide'}',
          place: null,
          semantics: 'Go to the guide ${title ?? 'that was deleted'}',
          onTap: title == null
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => GuideMapScreen(guideId: node.guideId),
                  ),
                ),
        );
      }
      // Drawn at its home only; elsewhere, a chip to it.
      if (ownerId != null && !guide.isHome(ownerId, index)) {
        return _GoTo(
          keyName: 'map-goto-$id',
          icon: Icons.arrow_forward,
          text: 'Go to ${name(node)}',
          place: placeLabel(guide, id, protocols: protocols),
          semantics:
              'Go to ${name(node)}, at ${fullPlace(guide, id, protocols)}',
          onTap: () => _goTo(id),
        );
      }
      final also = alsoFrom(id);
      return switch (node) {
        final GuideQuestion q => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            marked(
              q.id,
              _Box(
                text: name(q),
                kind: MapKind.question,
                onTap: edit(q.id),
                keyName: 'map-${q.id}',
              ),
            ),
            ?also,
            exits(q, mapQuestionFill),
          ],
        ),
        final GuideEnding e => () {
          final kind = e.leadsToProtocols
              ? MapKind.protocols
              : e.remedies.isEmpty
              ? MapKind.note
              : MapKind.remedies;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              marked(
                e.id,
                _Box(
                  text: e.leadsToProtocols
                      ? _protocolsLabel(
                          endingName(e.copyWith(title: () => null), protocols),
                        )
                      : e.remedies.isEmpty
                      ? (e.note ?? 'A note')
                      : e.remedies.map((r) => r.labelWithForm).join(' · '),
                  kind: kind,
                  // Ringed only where the guide ends.
                  end: e.followUps.isEmpty,
                  onTap: edit(e.id),
                  keyName: 'map-${e.id}',
                ),
              ),
              ?also,
              if (e.followUps.isNotEmpty) exits(e, kind.fill),
            ],
          );
        }(),
        GuideLink() => const SizedBox.shrink(),
      };
    };

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(title: Text('Map: ${guide.title}')),
      body: SafeArea(
        child: ListView(
          key: const ValueKey('guide-map'),
          padding: const EdgeInsets.all(PasSpacing.page),
          children: [
            const _Legend(),
            const SizedBox(height: PasSpacing.standard),
            tree(guide.rootId, null, 0),
          ],
        ),
      ),
    );
  }
}

/// A Go to: dashed, as it continues elsewhere. "Go to Spongia 30C", and
/// under it where that is, on one line.
class _GoTo extends StatelessWidget {
  const _GoTo({
    required this.keyName,
    required this.icon,
    required this.text,
    required this.place,
    required this.semantics,
    required this.onTap,
  });

  final String keyName;
  final IconData icon;
  final String text;
  final String? place;
  final String semantics;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Semantics(
      button: onTap != null,
      label: semantics,
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey(keyName),
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: CustomPaint(
          painter: _Dashed(color: mapQuestionFill),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: mapQuestionFill),
                const SizedBox(width: 6),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: PasTypography.bodySmall.copyWith(
                          color: colors.evidenceText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (place case final place?)
                        Text(
                          place,
                          key: ValueKey('$keyName-place'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: PasTypography.caption.copyWith(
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
      ),
    );
  }
}

/// A dashed rounded outline.
class _Dashed extends CustomPainter {
  const _Dashed({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(20)),
      );
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 9) {
        canvas.drawPath(metric.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Dashed old) => old.color != color;
}

/// The question boxes' colour, and their lines: the guides' indigo.
const mapQuestionFill = Color(0xFF4B4FA6);

/// What a box on the map is. Questions are square-cornered; steps are
/// round and coloured by kind, ringed where the guide ends. The same
/// fills in light and dark, each under white text (contrast tested).
enum MapKind {
  question(mapQuestionFill, 'Question'),
  remedies(Color(0xFF2A7348), 'Remedies'),
  protocols(Color(0xFF7B3A66), 'Protocols'),
  note(Color(0xFF6B675F), 'Note'),
  linked(Color(0xFF6B675F), 'Go to'),
  guide(Color(0xFF3A3D85), 'Guide'),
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
    this.end = true,
  });

  final String text;
  final MapKind kind;

  /// A step where the guide ends: ringed. One with follow-ups is not.
  final bool end;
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
    if (!kind.isEnd || !end) return box;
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
