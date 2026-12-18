import 'package:flutter/material.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/theme.dart';
import '../../domain/protocol.dart';
import 'protocols_screen.dart';

/// A protocol as a card of its own, in a protocol's plum: its name or
/// source and its shape, then Open protocol. Its remedies, and which you
/// have, show on the protocol itself: a part of them here would only look
/// like the whole. Where a guide leads, and in the guide's editor.
class ProtocolPreviewCard extends StatelessWidget {
  const ProtocolPreviewCard({
    required this.protocol,
    this.onTap,
    this.selected,
    this.openLabel = 'Open protocol',
    super.key,
  });

  final Protocol protocol;
  final VoidCallback? onTap;

  /// Non-null while choosing: ticked or not.
  final bool? selected;

  /// The footer's words; null for no footer.
  final String? openLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final aurum = context.aurum;
    // With no source, the title is its remedies: all of them here, where
    // nothing else tells two apart.
    final names = [for (final r in protocol.remedies) r.name ?? r.writtenName];
    final title =
        protocol.name ??
        protocol.source ??
        (names.isEmpty ? 'Protocol' : names.join(', '));
    final shape = protocolShape(protocol);
    final picking = selected != null;
    return Semantics(
      container: true,
      button: onTap != null,
      selected: selected,
      label: [
        title,
        shape,
        if (selected case final s?) s ? 'chosen' : 'not chosen',
      ].join(', '),
      child: Material(
        color: colors.primarySurface,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: aurum.protocolsTint,
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: aurum.protocols,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(
                        Icons.menu_book_outlined,
                        size: 18,
                        color: aurum.onAccent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ExcludeSemantics(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: PasTypography.bodyLarge.copyWith(
                                color: aurum.protocols,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              shape,
                              style: PasTypography.bodySmall.copyWith(
                                color: aurum.protocols,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (picking)
                      Icon(
                        selected! ? Icons.check_circle : Icons.circle_outlined,
                        key: ValueKey('pick-mark-${protocol.id}'),
                        color: selected!
                            ? colors.primaryAction
                            : colors.conclusionText,
                      ),
                  ],
                ),
              ),
              if (openLabel case final label? when !picking)
                Container(
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: colors.divider)),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: PasTypography.bodyStandard.copyWith(
                            color: aurum.protocols,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Icon(Icons.chevron_right, color: aurum.protocols),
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
