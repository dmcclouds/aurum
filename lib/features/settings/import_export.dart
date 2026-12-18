import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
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
import '../common/form_rows.dart';
import '../common/widgets.dart';
import '../paywall/paywall.dart';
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

  Future<void> _pick() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['csv', 'txt', backupExtension],
    );
    final file = picked.singleOrNull;
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (file.name.toLowerCase().endsWith('.$backupExtension')) {
      if (mounted) await restoreBackup(context, ref, bytes);
      return;
    }
    var text = utf8.decode(bytes, allowMalformed: true);
    if (text.startsWith('﻿')) text = text.substring(1);
    setState(() {
      _fileName = file.name;
      _result = parseProductsCsv(text);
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
    final pro = ref.watch(isProProvider).value ?? true;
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
            // What it is for, then what it reads.
            const SizedBox(height: PasSpacing.compact),
            CardList(
              children: [
                Padding(
                  padding: const EdgeInsets.all(PasSpacing.generous),
                  child: Column(
                    children: [
                      IconTile.gold(
                        context,
                        Icons.file_download_outlined,
                        size: 52,
                      ),
                      const SizedBox(height: PasSpacing.standard),
                      Text(
                        'Products from a spreadsheet',
                        textAlign: TextAlign.center,
                        style: PasTypography.bodyLarge.copyWith(
                          color: colors.evidenceText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: PasSpacing.tight),
                      Text(
                        'Save it as a CSV file. Only a Name column is needed.',
                        textAlign: TextAlign.center,
                        style: PasTypography.bodyStandard.copyWith(
                          color: colors.conclusionText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            FormSection(
              key: const ValueKey('import-columns'),
              title: 'Columns Aurum reads',
              rows: [
                for (final (column, example) in _mainColumns)
                  FormRow(
                    label: column,
                    child: Text(
                      example,
                      style: PasTypography.bodyLarge.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                  ),
              ],
              footer: Text(
                'Also ${_otherColumns.join(', ')}. '
                'Export writes these same columns.',
                style: caption,
              ),
            ),
          ] else
            FormSection(
              title: 'File',
              rows: [
                _ImportRow(
                  leading: IconTile.gold(context, Icons.description_outlined),
                  title: _fileName!,
                  trailing: _summary != null
                      ? null
                      : TextButton(
                          key: const ValueKey('choose-file'),
                          onPressed: _busy ? null : _pick,
                          child: const Text('Change'),
                        ),
                ),
              ],
            ),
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
                ? MainButton(
                    key: const ValueKey('choose-file'),
                    onPressed: _busy ? null : _pick,
                    child: const Text('Choose file'),
                  )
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

  /// The columns worth naming, with what goes in each.
  static const _mainColumns = [
    ('Name', 'Required'),
    ('Potency', 'e.g. 30C'),
    ('Maker', 'e.g. Boiron'),
    ('Quantity', 'How many'),
    ('Location', 'e.g. Home > Kitchen'),
  ];

  static final _otherColumns = [
    for (final column in csvColumns)
      if (!_mainColumns.any((c) => c.$1 == column)) column,
  ];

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
