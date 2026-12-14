import 'package:flutter/material.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import 'help_content.dart';

/// The guide: a contents list that jumps to each section, then the sections.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  final _keys = [for (final _ in helpSections) GlobalKey()];

  Future<void> _jumpTo(int index) async {
    final target = _keys[index].currentContext;
    if (target == null) return;
    await Scrollable.ensureVisible(
      target,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(title: const Text('Help')),
      // A Column, not a lazy list, so every section exists to jump to.
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          PasSpacing.page,
          PasSpacing.compact,
          PasSpacing.page,
          PasSpacing.section,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PasCard(
              padding: const EdgeInsets.symmetric(vertical: PasSpacing.compact),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, section) in helpSections.indexed)
                    InkWell(
                      key: ValueKey('help-contents-$i'),
                      onTap: () => _jumpTo(i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: PasSpacing.comfortable,
                          vertical: PasSpacing.compact,
                        ),
                        child: Text(
                          section.title,
                          style: PasTypography.bodyStandard.copyWith(
                            color: colors.primaryAction,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            for (final (i, section) in helpSections.indexed) ...[
              const SizedBox(height: PasSpacing.generous),
              Text(
                section.title,
                key: _keys[i],
                style: PasTypography.title.copyWith(color: colors.evidenceText),
              ),
              for (final paragraph in section.paragraphs)
                Padding(
                  padding: const EdgeInsets.only(top: PasSpacing.compact),
                  child: Text(
                    paragraph,
                    style: PasTypography.bodyStandard.copyWith(
                      color: colors.evidenceText,
                      height: 1.45,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
