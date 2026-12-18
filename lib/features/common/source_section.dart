import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../domain/reference_link.dart';
import 'widgets.dart';

/// The Source section of a protocol or guide: who or what it came from,
/// and under it exactly where. A Reference that is a web address opens in
/// Safari. Nothing when both are empty.
class SourceSection extends StatelessWidget {
  const SourceSection({
    required this.source,
    required this.reference,
    super.key,
  });

  final String? source;
  final String? reference;

  @override
  Widget build(BuildContext context) {
    final source = this.source;
    final reference = this.reference;
    if (source == null && reference == null) return const SizedBox.shrink();
    final colors = context.pasColors;
    final link = reference == null ? null : referenceLink(reference);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionLabel('Source'),
        CardList(
          children: [
            Padding(
              key: const ValueKey('source-view'),
              padding: const EdgeInsets.all(PasSpacing.comfortable),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (source != null)
                    SelectableText(
                      source,
                      key: const ValueKey('source-text'),
                      style: PasTypography.bodyStandard.copyWith(
                        color: colors.evidenceText,
                      ),
                    ),
                  if (source != null && reference != null)
                    const SizedBox(height: 4),
                  if (reference != null && link == null)
                    SelectableText(
                      reference,
                      key: const ValueKey('reference-text'),
                      style: PasTypography.bodySmall.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                  if (reference != null && link != null)
                    Semantics(
                      link: true,
                      child: InkWell(
                        key: const ValueKey('reference-link'),
                        onTap: () => launchUrl(
                          link,
                          mode: LaunchMode.externalApplication,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                reference,
                                style: PasTypography.bodySmall.copyWith(
                                  color: colors.primaryAction,
                                  decoration: TextDecoration.underline,
                                  decorationColor: colors.primaryAction,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.open_in_new,
                              size: 14,
                              color: colors.primaryAction,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
