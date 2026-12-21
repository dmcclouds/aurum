import 'package:flutter/material.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../domain/protocol.dart';
import '../../domain/protocol_reimport.dart';
import '../common/widgets.dart';

/// Shows a protocol from a file as it would be saved, and beside it the
/// user's own protocols for the same condition, so they can see whether
/// it is one they want before importing it. Edit, when [onEdit] is given,
/// closes it and calls [onEdit].
Future<void> showImportPreview(
  BuildContext context,
  MatchedProtocol match, {
  VoidCallback? onEdit,
}) => showSheet<void>(
  context: context,
  builder: (context) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: 0.75,
    maxChildSize: 0.95,
    builder: (context, scroll) =>
        _Preview(match: match, scroll: scroll, onEdit: onEdit),
  ),
);

class _Preview extends StatelessWidget {
  const _Preview({required this.match, required this.scroll, this.onEdit});

  final MatchedProtocol match;
  final ScrollController scroll;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final yours = match.existing;
    return ListView(
      key: const ValueKey('import-preview'),
      controller: scroll,
      padding: const EdgeInsets.all(PasSpacing.comfortable),
      children: [
        if (onEdit case final edit?)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              key: const ValueKey('import-preview-edit'),
              style: TextButton.styleFrom(
                backgroundColor: colors.systemTint,
                shape: const StadiumBorder(),
              ),
              onPressed: () {
                Navigator.of(context).pop();
                edit();
              },
              child: const Text('Edit'),
            ),
          ),
        Text(
          match.heading,
          style: PasTypography.title.copyWith(color: colors.evidenceText),
        ),
        const SizedBox(height: PasSpacing.standard),
        _Card(
          protocol: match.protocol,
          badge: switch (match.kind) {
            ImportKind.same => 'Already in Aurum',
            _ => yours.isEmpty ? null : 'New',
          },
        ),
        if (yours.isNotEmpty) ...[
          const SizedBox(height: PasSpacing.comfortable),
          Text(
            yours.length == 1
                ? 'Yours for ${match.heading}'
                : 'Yours for ${match.heading} (${yours.length})',
            style: PasTypography.caption.copyWith(
              color: colors.conclusionText,
              fontWeight: FontWeight.w600,
            ),
          ),
          for (final p in yours) ...[
            const SizedBox(height: PasSpacing.standard),
            _Card(protocol: p),
          ],
        ],
      ],
    );
  }
}

/// A protocol written out in full: its name and source, each line with
/// its heading, and its Notes.
class _Card extends StatelessWidget {
  const _Card({required this.protocol, this.badge});

  final Protocol protocol;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final p = protocol;
    final body = PasTypography.bodyStandard.copyWith(
      color: colors.evidenceText,
      height: 1.4,
    );
    final small = PasTypography.bodySmall.copyWith(
      color: colors.conclusionText,
    );
    return Container(
      padding: const EdgeInsets.all(PasSpacing.comfortable),
      decoration: BoxDecoration(
        color: colors.elevatedSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: badge == 'New' ? colors.primaryAction : colors.divider,
          width: badge == 'New' ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  p.source ?? 'Protocol',
                  style: body.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              if (badge case final badge?)
                Text(
                  badge,
                  key: ValueKey('preview-badge-$badge'),
                  style: small.copyWith(fontWeight: FontWeight.w600),
                ),
            ],
          ),
          if (p.alsoCalled.isNotEmpty)
            Text('Also called ${p.alsoCalled.join(', ')}', style: small),
          for (final (i, line) in p.lines.indexed) ...[
            const SizedBox(height: PasSpacing.standard),
            if (p.lineHeading(i) case final heading?)
              Text(heading, style: small.copyWith(fontWeight: FontWeight.w600)),
            if (line.note case final note?) Text(note, style: small),
            for (final step in line.steps) Text(stepText(step), style: body),
          ],
          if (p.notes case final notes?) ...[
            const SizedBox(height: PasSpacing.standard),
            Text(
              'Protocol note',
              style: small.copyWith(fontWeight: FontWeight.w600),
            ),
            Text(notes, style: body),
          ],
        ],
      ),
    );
  }
}

/// A step as one line of text: its remedies and how. A group beside other
/// remedies is in brackets: "Thuja 30C ⇄ (Cantharis 200C + Arsenicum
/// album 200C)".
String stepText(ProtocolStep step) {
  String shown(StepRemedy r) {
    // Each remedy of a group with its own How often, beside it.
    final label = r.partsTimed
        ? [
            for (final p in r.parts)
              [p.isGroup ? '(${p.label})' : p.label, ?p.frequency].join(' '),
          ].join(groupJoin(r.groupTaken))
        : r.labelWithForm;
    return r.isGroup && step.remedies.length > 1 ? '($label)' : label;
  }

  return [
    ?step.after,
    step.remedies.map((r) => [shown(r), ?r.frequency].join(' ')).join(
      switch (step.taken) {
        Taken.alternately => ' ⇄ ',
        Taken.mixed => ' + ',
        Taken.together => ' and ',
        Taken.either => ' or ',
        Taken.unstated => ', ',
      },
    ),
    ?step.frequency,
    if (step.onlyIf case final onlyIf?) 'if $onlyIf',
  ].join(' · ');
}
