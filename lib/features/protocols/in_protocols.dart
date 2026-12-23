import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/theme.dart';
import '../../domain/protocol.dart';
import '../common/widgets.dart';

/// "In protocols": the protocols a remedy or product is in, one row each,
/// its condition and source, and [subtitle] under it when there is one (the
/// potency). Tap to open the protocol.
class InProtocols extends StatelessWidget {
  const InProtocols({required this.rows, super.key});

  final List<({Protocol protocol, String? subtitle})> rows;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionLabel('In protocols'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
          child: FlatCard(
            padding: EdgeInsets.zero,
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  for (final (i, row) in rows.indexed) ...[
                    if (i > 0) Divider(height: 1, color: colors.divider),
                    Container(
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(
                            color: context.aurum.protocols,
                            width: 5,
                          ),
                        ),
                      ),
                      child: ListTile(
                        key: ValueKey('in-protocol-${row.protocol.id}'),
                        title: Text(
                          [
                            row.protocol.conditions.join(', '),
                            ?row.protocol.source,
                          ].join(' · '),
                        ),
                        subtitle: row.subtitle == null
                            ? null
                            : Text(
                                row.subtitle!,
                                style: TextStyle(
                                  color: context.aurum.protocols,
                                ),
                              ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () =>
                            context.push('/protocol/${row.protocol.id}'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
