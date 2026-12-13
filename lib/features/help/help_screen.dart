import 'package:flutter/material.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import 'help_content.dart';

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(title: const Text('Help')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          PasSpacing.page,
          0,
          PasSpacing.page,
          PasSpacing.section,
        ),
        children: [
          for (final section in helpSections) ...[
            const SizedBox(height: PasSpacing.generous),
            Text(
              section.title,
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
    );
  }
}
