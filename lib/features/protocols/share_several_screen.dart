import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/condition_type.dart';
import '../../domain/guide.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_share.dart';
import '../common/widgets.dart';
import '../guides/guide_map_screen.dart';
import '../guides/guide_widgets.dart';
import 'protocol_sharing.dart';
import 'protocols_screen.dart';

/// Opens Select: share some or all protocols and guides in one file, or
/// delete them.
Future<void> openShareSeveral(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const ShareSeveralScreen(),
      ),
    );

/// Tap to choose; Share sends them all as one file. A guide brings the
/// protocols it opens, shown ticked beside their own.
class ShareSeveralScreen extends ConsumerStatefulWidget {
  const ShareSeveralScreen({super.key});

  @override
  ConsumerState<ShareSeveralScreen> createState() => _ShareSeveralState();
}

class _ShareSeveralState extends ConsumerState<ShareSeveralScreen> {
  final _protocols = <String>{};
  final _guides = <String>{};

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final protocols = ref.watch(protocolsProvider).value ?? const <Protocol>[];
    final guides = [...?ref.watch(guidesProvider).value]
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    final chosen = sharedSelection(
      protocols: [
        for (final p in protocols)
          if (_protocols.contains(p.id)) p,
      ],
      guides: [
        for (final g in guides)
          if (_guides.contains(g.id)) g,
      ],
      all: protocols,
      allGuides: guides,
    );
    final sent = {for (final p in chosen.protocols) p.id};
    final count = _protocols.length + _guides.length;
    final everything =
        _protocols.length == protocols.length &&
        _guides.length == guides.length;

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(
        leading: TextButton(
          key: const ValueKey('share-several-cancel'),
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        leadingWidth: 88,
        title: Text(count == 0 ? 'Select' : '$count selected'),
        actions: [
          TextButton(
            key: const ValueKey('share-several-all'),
            onPressed: () => setState(() {
              if (everything) {
                _protocols.clear();
                _guides.clear();
              } else {
                _protocols.addAll(protocols.map((p) => p.id));
                _guides.addAll(guides.map((g) => g.id));
              }
            }),
            child: Text(everything ? 'Select none' : 'Select all'),
          ),
        ],
      ),
      body: ListView(
        key: const ValueKey('share-several-list'),
        padding: const EdgeInsets.only(bottom: PasSpacing.section),
        children: [
          if (guides.isNotEmpty) ...[
            const SectionLabel('Guides'),
            CardList(
              children: [
                for (final g in guides)
                  _Pick(
                    key: ValueKey('pick-guide-${g.id}'),
                    title: g.title.isEmpty ? 'Untitled' : g.title,
                    detail: _questions(g),
                    icon: guideIcon,
                    fill: MapKind.question,
                    state: _guides.contains(g.id)
                        ? _PickState.on
                        : _PickState.off,
                    onTap: () => setState(
                      () => _guides.contains(g.id)
                          ? _guides.remove(g.id)
                          : _guides.add(g.id),
                    ),
                  ),
              ],
            ),
          ],
          for (final group in groupConditions(protocols, protocolTitle)) ...[
            SectionLabel(group.name),
            CardList(
              children: [
                for (final (protocol: p, :type) in group.entries)
                  _Pick(
                    key: ValueKey(
                      type == null
                          ? 'pick-${group.name.toLowerCase()}-${p.id}'
                          : 'pick-${group.name.toLowerCase()}-'
                                '${type.toLowerCase()}-${p.id}',
                    ),
                    title: type == null
                        ? protocolTitle(p)
                        : '$type · ${protocolTitle(p)}',
                    detail: _protocols.contains(p.id) || !sent.contains(p.id)
                        ? protocolShape(p)
                        : 'Shared with the guide, not deleted',
                    icon: Icons.menu_book_outlined,
                    fill: MapKind.protocols,
                    state: _protocols.contains(p.id)
                        ? _PickState.on
                        : sent.contains(p.id)
                        ? _PickState.brought
                        : _PickState.off,
                    onTap: () => setState(
                      () => _protocols.contains(p.id)
                          ? _protocols.remove(p.id)
                          : _protocols.add(p.id),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
      // As Inventory's Select: the actions side by side at the bottom.
      bottomNavigationBar: Material(
        key: const ValueKey('select-bar'),
        color: colors.elevatedSurface,
        elevation: 8,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  PasSpacing.page,
                  PasSpacing.compact,
                  PasSpacing.page,
                  0,
                ),
                child: Text(
                  _summary(chosen),
                  key: const ValueKey('share-several-summary'),
                  textAlign: TextAlign.center,
                  style: PasTypography.bodySmall.copyWith(
                    color: colors.conclusionText,
                  ),
                ),
              ),
              Row(
                children: [
                  _action(
                    context,
                    'Share',
                    Icons.ios_share,
                    key: const ValueKey('share-several-send'),
                    count == 0
                        ? null
                        : () async {
                            await ref.read(shareItemsProvider)(chosen);
                            if (context.mounted) Navigator.pop(context);
                          },
                  ),
                  if (!ref.watch(viewOnlyProvider))
                    _action(
                      context,
                      'Delete',
                      Icons.delete_outline,
                      key: const ValueKey('select-delete'),
                      count == 0
                          ? null
                          : () => _delete(
                              context,
                              [
                                for (final p in protocols)
                                  if (_protocols.contains(p.id)) p,
                              ],
                              [
                                for (final g in guides)
                                  if (_guides.contains(g.id)) g,
                              ],
                            ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// One action in the bar: its icon over its name, greyed while nothing
  /// is chosen.
  Widget _action(
    BuildContext context,
    String label,
    IconData icon,
    VoidCallback? onTap, {
    required Key key,
  }) {
    final colors = context.pasColors;
    final ink = onTap == null
        ? colors.conclusionText
        : label == 'Delete'
        ? colors.destructiveAction
        : colors.primaryAction;
    return Expanded(
      child: InkWell(
        key: key,
        onTap: onTap,
        child: Semantics(
          button: true,
          enabled: onTap != null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: PasSpacing.compact),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: ink),
                const SizedBox(height: 2),
                Text(label, style: PasTypography.caption.copyWith(color: ink)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Deletes only what is ticked, after asking: a guide's protocols that
  /// come with it when shared stay. One Undo brings them all back.
  Future<void> _delete(
    BuildContext context,
    List<Protocol> protocols,
    List<Guide> guides,
  ) async {
    final what = _summary((
      protocols: protocols,
      guides: guides,
    ), shares: false);
    final ok = await confirm(
      context,
      title: 'Delete $what?',
      message: guides.isEmpty
          ? 'Removes them on all devices.'
          : 'Removes them on all devices. The protocols a guide opens '
                'stay, unless ticked.',
      action: 'Delete',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final protocolService = ref.read(protocolServiceProvider);
    final guideService = ref.read(guideServiceProvider);
    final repo = ref.read(repositoryProvider);
    for (final p in protocols) {
      await protocolService.delete(p.id);
    }
    for (final g in guides) {
      await guideService.delete(g.id);
    }
    if (!context.mounted) return;
    // Shown on Protocols, once this closes.
    showMessage(
      context,
      'Deleted ${protocols.length + guides.length}.',
      onUndo: () async {
        for (final p in protocols) {
          await repo.saveProtocol(p);
        }
        for (final g in guides) {
          await repo.saveGuide(g);
        }
      },
    );
    Navigator.pop(context);
  }

  static String _questions(Guide g) {
    final n = g.questions.length;
    return n == 1 ? '1 question' : '$n questions';
  }

  /// "Share sends 1 guide, 3 protocols": what the file will hold; with
  /// [shares] false, "1 guide and 3 protocols".
  static String _summary(SharedItems items, {bool shares = true}) {
    final g = items.guides.length;
    final p = items.protocols.length;
    if (g == 0 && p == 0) return 'Tap to choose';
    final parts = [
      if (g > 0) g == 1 ? '1 guide' : '$g guides',
      if (p > 0) p == 1 ? '1 protocol' : '$p protocols',
    ];
    return shares ? 'Share sends ${parts.join(', ')}' : parts.join(' and ');
  }
}

enum _PickState { off, on, brought }

/// One row to tick: a round check, a coloured icon, its title and detail.
class _Pick extends StatelessWidget {
  const _Pick({
    required this.title,
    required this.detail,
    required this.icon,
    required this.fill,
    required this.state,
    required this.onTap,
    super.key,
  });

  final String title;
  final String detail;
  final IconData icon;
  final MapKind fill;
  final _PickState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final accent = colors.primaryAction;
    return Semantics(
      container: true,
      selected: state != _PickState.off,
      label: '$title, $detail',
      excludeSemantics: true,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: PasSpacing.comfortable,
            vertical: 10,
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: switch (state) {
                    _PickState.on => accent,
                    _PickState.brought => colors.systemTint,
                    _PickState.off => null,
                  },
                  border: state == _PickState.off
                      ? Border.all(color: colors.conclusionText, width: 1.5)
                      : null,
                ),
                child: state == _PickState.off
                    ? null
                    : Icon(
                        Icons.check,
                        size: 16,
                        color: state == _PickState.on
                            ? context.aurum.onAccent
                            : accent,
                      ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: fill.fill,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 18, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: PasTypography.bodyLarge.copyWith(
                        color: colors.evidenceText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      detail,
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
