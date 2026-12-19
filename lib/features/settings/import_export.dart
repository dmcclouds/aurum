import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../application/csv_import.dart';
import '../../domain/backup.dart';
import '../../domain/csv_codec.dart';
import '../../domain/free_limit.dart';
import '../../domain/product.dart';
import '../../domain/protocol_share.dart';
import '../../domain/protocol_text.dart';
import '../common/form_rows.dart';
import '../common/widgets.dart';
import '../paywall/paywall.dart';
import '../protocols/protocol_files.dart';
import 'backup_export.dart';

/// Writes the whole inventory to a CSV file and opens the share
/// sheet for it.
Future<void> exportInventory(BuildContext context, WidgetRef ref) async {
  final products = await ref.read(repositoryProvider).products();
  final csv = exportProductsCsv(
    products
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase())),
    ref.read(locationTreeProvider),
  );
  final directory = await getTemporaryDirectory();
  final now = DateTime.now();
  final stamp =
      '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  final file = File('${directory.path}/Aurum inventory $stamp.csv');
  // A byte-order mark so Excel opens accented names correctly.
  await file.writeAsString('﻿$csv', encoding: utf8);
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'text/csv')],
      subject: 'Aurum inventory',
    ),
  );
}

class ImportScreen extends ConsumerStatefulWidget {
  const ImportScreen({super.key});

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  CsvImportResult? _result;
  String? _fileName;
  bool _busy = false;

  /// What the import did, when it left notes to read.
  String? _summary;

  /// Protocols written as text that did not read cleanly: what to fix.
  ProtocolTextRead? _protocols;
  String? _text;
  bool _numbersAreC = false;

  /// Read from the clipboard, not a file.
  bool _pasted = false;

  /// Protocols copied from anywhere, such as an AI chat: read as a file of
  /// them would be. Only what is inside code blocks, when there are any.
  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = unwrapPastedText(data?.text ?? '').trim();
    if (text.isEmpty) {
      showMessage(context, 'Nothing to paste. Copy your protocols first.');
      return;
    }
    if (!looksLikeProtocolText(text)) {
      showMessage(context, 'That is not protocols. Each starts CONDITION:.');
      return;
    }
    _pasted = true;
    await _readProtocols('Pasted text', text);
  }

  /// Protocols as text: the instructions for an AI chat, or the template.
  Future<void> _protocolsAsText() async {
    final choice = await showSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('copy-ai-instructions'),
              leading: const Icon(Icons.auto_awesome_outlined),
              title: const Text('Copy instructions for AI'),
              subtitle: const Text(
                'Paste them into an AI chat, then your notes',
              ),
              onTap: () => Navigator.pop(context, 'ai'),
            ),
            ListTile(
              key: const ValueKey('get-template'),
              leading: const Icon(Icons.notes),
              title: const Text('Get the template'),
              subtitle: const Text('A filled-in example to change'),
              onTap: () => Navigator.pop(context, 'template'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'ai':
        await Clipboard.setData(
          const ClipboardData(text: protocolAiInstructions),
        );
        if (!mounted) return;
        showMessage(
          context,
          'Instructions copied. Paste them into an AI chat with your notes, '
          'then paste its reply here.',
        );
      case 'template':
        await shareProtocolTemplate();
    }
  }

  /// One button for every kind: the file says what it is.
  Future<void> _pick() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const [
        'csv',
        protocolTextExtension,
        backupExtension,
        sharedFileExtension,
      ],
    );
    final file = picked.singleOrNull;
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    final name = file.name.toLowerCase();
    if (name.endsWith('.$backupExtension')) {
      await restoreBackup(context, ref, bytes);
      return;
    }
    var text = utf8.decode(bytes, allowMalformed: true);
    if (text.startsWith('\uFEFF')) text = text.substring(1);
    if (name.endsWith('.$sharedFileExtension')) {
      await receiveAurumFile(context, ref, text);
      return;
    }
    if (name.endsWith('.$protocolTextExtension') &&
        looksLikeProtocolText(text)) {
      // Read "200" as 200C stays as the user set it, for the file fixed.
      _pasted = false;
      await _readProtocols(file.name, text);
      return;
    }
    setState(() {
      _pasted = false;
      _fileName = file.name;
      _result = parseProductsCsv(text);
      _summary = null;
      _protocols = null;
    });
  }

  /// Reads protocols written as text: when they read cleanly, on to
  /// choosing which to add. When only some do, on to choosing among those,
  /// with the others listed there to fix. When none do, or a potency is a
  /// number alone (the switch for that is here), every line to fix.
  Future<void> _readProtocols(String fileName, String text) async {
    if (!canAdd(context, ref)) return;
    final read = readProtocolsFile(ref, text, numbersAreC: _numbersAreC);
    if (read.ok) {
      if (read.protocols.isEmpty) {
        showMessage(
          context,
          _pasted
              ? 'That text has no protocols.'
              : 'That file has no protocols.',
        );
        return;
      }
      context.pushReplacement('/protocols-import', extra: read.protocols);
      return;
    }
    if (read.someReadable && read.numbersAlone == 0) {
      context.pushReplacement('/protocols-import', extra: read);
      return;
    }
    setState(() {
      _fileName = fileName;
      _text = text;
      _protocols = read;
      _result = null;
      _summary = null;
    });
  }

  Future<void> _import() async {
    final result = _result;
    if (result == null || result.rows.isEmpty) return;
    setState(() => _busy = true);
    try {
      final service = ref.read(inventoryServiceProvider);
      final repo = ref.read(repositoryProvider);
      final prepared = await prepareImport(
        result.rows,
        locations: result.locations,
        service: service,
        existingLocations: await repo.locations(),
        existingProducts: await repo.products(),
        now: ref.read(clockProvider)(),
      );
      final plan = planImport(prepared.products, await repo.products());
      if (!mounted) return;

      // Already in the inventory: a second import of the same file, or new
      // stock of things already there. Only the user knows which.
      var addToExisting = false;
      if (plan.matches.isNotEmpty) {
        final count = plan.matches.length;
        final choice = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog.adaptive(
            title: Text(
              count == 1
                  ? '1 is already in inventory'
                  : '$count are already in inventory',
            ),
            content: const Text(
              'Add the file’s quantities to them, or skip them?',
            ),
            actions: [
              TextButton(
                key: const ValueKey('import-skip-existing'),
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Skip'),
              ),
              TextButton(
                key: const ValueKey('import-add-existing'),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Add quantities'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
            ],
          ),
        );
        if (choice == null || !mounted) return;
        addToExisting = choice;
      }

      var added = const <Product>[];
      if (plan.newProducts.isNotEmpty) {
        final result = await addWithPaywall(
          context,
          ({partial = false}) =>
              service.addProducts(plan.newProducts, partial: partial),
        );
        if (!mounted) return;
        if (result == null) {
          showMessage(context, 'Nothing imported.');
          return;
        }
        added = result;
      }
      if (addToExisting) {
        for (final (incoming, existing) in plan.matches) {
          await service.addToExisting(existing, incoming.places);
        }
      }
      if (!mounted) return;

      final notes = [...result.skipped, ...prepared.notes];
      final matched = plan.matches.length;
      final summary = [
        added.length == 1
            ? 'Imported 1 product.'
            : 'Imported ${added.length} products.',
        if (matched > 0)
          addToExisting
              ? 'Added to $matched already there.'
              : 'Skipped $matched already there.',
      ].join(' ');
      if (notes.isEmpty) {
        showMessage(context, summary);
        context.pop();
      } else {
        // Stays open on the notes, to read before Done.
        setState(() {
          _result = CsvImportResult(const [], notes);
          _summary = summary;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final result = _result;
    final rows = result?.rows ?? const <ImportedRow>[];
    final notes = result?.skipped ?? const <String>[];
    final pro = ref.watch(proSourceProvider).value?.unlocked ?? true;
    final caption = PasTypography.bodySmall.copyWith(
      color: colors.conclusionText,
    );

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(bottom: largeTitle(context, 'Import')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: PasSpacing.section),
        children: [
          if (_fileName == null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                PasSpacing.page,
                PasSpacing.compact,
                PasSpacing.page,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MainButton(
                    key: const ValueKey('choose-file'),
                    onPressed: _busy ? null : _pick,
                    child: const Text('Choose a file'),
                  ),
                  const SizedBox(height: PasSpacing.tight),
                  Text(
                    'Aurum tells what kind it is.',
                    textAlign: TextAlign.center,
                    style: caption,
                  ),
                  const SizedBox(height: PasSpacing.compact),
                  TextButton(
                    key: const ValueKey('paste-protocols'),
                    onPressed: _busy ? null : _paste,
                    child: const Text('Paste protocols'),
                  ),
                ],
              ),
            ),
            FormSection(
              key: const ValueKey('import-kinds'),
              title: 'Aurum reads',
              rows: [
                PasListRow(
                  leading: IconTile.gold(context, Icons.restore),
                  title: 'Backups',
                  subtitle: 'Replace everything, after a warning',
                  showChevron: false,
                ),
                PasListRow(
                  leading: IconTile.plum(
                    context,
                    Icons.insert_drive_file_outlined,
                  ),
                  title: 'Aurum files',
                  subtitle: 'Protocols and guides sent to you',
                  showChevron: false,
                ),
                PasListRow(
                  key: const ValueKey('protocol-template'),
                  leading: IconTile.plum(context, Icons.notes),
                  title: 'Protocols as text',
                  subtitle: 'Template, or instructions for AI',
                  subtitleColor: colors.primaryAction,
                  onTap: _protocolsAsText,
                ),
                PasListRow(
                  leading: IconTile.teal(context, Icons.table_chart_outlined),
                  title: 'Products from a spreadsheet',
                  subtitle: 'CSV, with a Name column',
                  showChevron: false,
                ),
              ],
              footer: Text(
                'Help › Import and export says how each is written.',
                style: caption,
              ),
            ),
          ] else
            FormSection(
              title: _pasted ? 'Pasted' : 'File',
              rows: [
                _ImportRow(
                  leading: IconTile.gold(
                    context,
                    _pasted
                        ? Icons.content_paste_outlined
                        : Icons.description_outlined,
                  ),
                  title: _fileName!,
                  trailing: _summary != null
                      ? null
                      : _pasted
                      ? TextButton(
                          key: const ValueKey('paste-protocols'),
                          onPressed: _busy ? null : _paste,
                          child: const Text('Paste again'),
                        )
                      : TextButton(
                          key: const ValueKey('choose-file'),
                          onPressed: _busy ? null : _pick,
                          child: Text(
                            _protocols != null ? 'Choose again' : 'Change',
                          ),
                        ),
                ),
              ],
            ),
          if (_protocols case final read?) ...[
            FormSection(
              key: const ValueKey('protocol-issues'),
              title: read.issues.length == 1
                  ? '1 to fix'
                  : '${read.issues.length} to fix',
              rows: [
                for (final issue in read.issues)
                  _ImportRow(
                    title: 'Line ${issue.line}',
                    subtitle: issue.message,
                  ),
              ],
              footer: Text(
                _pasted
                    ? 'Fix them where you wrote them, then copy and paste '
                          'again. Nothing has been added.'
                    : 'Fix them in the file and choose it again. Nothing has '
                          'been added.',
                style: caption,
              ),
            ),
            if (read.numbersAlone > 0 || _numbersAreC)
              FormSection(
                title: 'Numbers alone',
                rows: [
                  PasListRow(
                    title: 'Read “200” as 200C',
                    showChevron: false,
                    trailing: Switch.adaptive(
                      key: const ValueKey('numbers-are-c'),
                      value: _numbersAreC,
                      onChanged: (on) {
                        _numbersAreC = on;
                        _readProtocols(_fileName!, _text!);
                      },
                    ),
                  ),
                ],
                footer: Text(
                  'Turn on if your file writes C potencies as numbers.',
                  style: caption,
                ),
              ),
          ],
          if (_summary case final summary?)
            FormSection(
              title: 'Imported',
              rows: [
                _ImportRow(
                  key: const ValueKey('import-summary'),
                  title: summary,
                ),
              ],
            )
          else if (result != null)
            FormSection(
              key: const ValueKey('import-rows'),
              title: switch (rows.length) {
                0 => 'In this file',
                1 => 'In this file · 1 product',
                final n => 'In this file · $n products',
              },
              rows: [
                if (rows.isEmpty)
                  const _ImportRow(title: 'No products to import.'),
                for (final row in rows.take(_shown))
                  _ImportRow(title: _title(row), subtitle: _details(row)),
                if (rows.length > _shown)
                  _ImportRow(
                    title: 'and ${rows.length - _shown} more',
                    muted: true,
                  ),
              ],
            ),
          if (notes.isNotEmpty)
            FormSection(
              key: const ValueKey('import-notes'),
              title: notes.length == 1 ? '1 note' : '${notes.length} notes',
              rows: [
                for (final note in notes)
                  _ImportRow(title: note, color: colors.warning),
              ],
            ),
          const SizedBox(height: PasSpacing.generous),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
            child: _summary != null
                ? MainButton(
                    key: const ValueKey('import-done'),
                    onPressed: () => context.pop(),
                    child: const Text('Done'),
                  )
                : _fileName == null
                ? const SizedBox.shrink()
                : _protocols != null
                ? const SizedBox.shrink()
                : rows.isEmpty
                ? const SizedBox.shrink()
                : MainButton(
                    key: const ValueKey('import'),
                    onPressed: _busy ? null : _import,
                    child: Text(
                      rows.length == 1
                          ? 'Import 1 product'
                          : 'Import ${rows.length} products',
                    ),
                  ),
          ),
          // Said before choosing a file, not only at the paywall after.
          if (!pro && _summary == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                PasSpacing.page,
                PasSpacing.compact,
                PasSpacing.page,
                0,
              ),
              child: Text(
                key: const ValueKey('import-free-limit'),
                'The free version holds $freeProductLimit products. Pro '
                'removes the limit.',
                textAlign: TextAlign.center,
                style: caption,
              ),
            ),
        ],
      ),
    );
  }

  /// Rows shown before "and N more".
  static const _shown = 4;

  String _title(ImportedRow row) => row.fields['name']! as String;

  /// "30C · Boiron · Home › Kitchen", or "Combination · 14 remedies".
  String? _details(ImportedRow row) {
    final f = row.fields;
    final ingredients = f['ingredients'];
    final slot = f['slot'];
    final parts = [
      if (f['kind'] == ProductKind.combination.name)
        ingredients is List && ingredients.isNotEmpty
            ? 'Combination · ${ingredients.length} '
                  '${ingredients.length == 1 ? 'remedy' : 'remedies'}'
            : 'Combination',
      if (f['potency'] case final String potency) potency,
      if (f['maker'] case final String maker) maker,
      if (row.locationPath.isNotEmpty) row.locationPath.join(' › '),
      if (slot != null) 'Slot $slot',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }
}

/// A plain row in the import's cards: text, with an icon or a button.
class _ImportRow extends StatelessWidget {
  const _ImportRow({
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.color,
    this.muted = false,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final Color? color;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: PasSpacing.comfortable,
          vertical: PasSpacing.compact,
        ),
        child: Row(
          children: [
            if (leading case final leading?) ...[
              leading,
              const SizedBox(width: PasSpacing.standard),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: PasTypography.bodyLarge.copyWith(
                      color:
                          color ??
                          (muted ? colors.conclusionText : colors.evidenceText),
                    ),
                  ),
                  if (subtitle case final subtitle?)
                    Text(
                      subtitle,
                      style: PasTypography.bodySmall.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
