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
import '../../domain/csv_codec.dart';
import '../../domain/product.dart';
import '../common/widgets.dart';
import '../paywall/paywall.dart';

/// Writes the whole inventory to a spreadsheet file and opens the share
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

  Future<void> _pick() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['csv', 'txt'],
    );
    final file = picked.singleOrNull;
    if (file == null) return;
    final bytes = await file.readAsBytes();
    var text = utf8.decode(bytes, allowMalformed: true);
    if (text.startsWith('﻿')) text = text.substring(1);
    setState(() {
      _fileName = file.name;
      _result = parseProductsCsv(text);
    });
  }

  Future<void> _import() async {
    final result = _result;
    if (result == null || result.rows.isEmpty) return;
    setState(() => _busy = true);
    try {
      final service = ref.read(inventoryServiceProvider);
      final prepared = await prepareImport(
        result.rows,
        service: service,
        existingLocations: await ref.read(repositoryProvider).locations(),
        now: ref.read(clockProvider)(),
      );
      if (!mounted) return;
      final added = await addWithPaywall(
        context,
        ({partial = false}) =>
            service.addProducts(prepared.products, partial: partial),
      );
      if (!mounted) return;
      if (added == null) {
        showMessage(context, 'Nothing was imported.');
        return;
      }
      final skipped = result.skipped.length + prepared.notes.length;
      showMessage(
        context,
        'Imported ${added.length} products.${skipped > 0 ? ' $skipped notes are on the import screen.' : ''}',
      );
      if (skipped == 0) {
        context.pop();
      } else {
        setState(
          () => _result = CsvImportResult(const [], [
            ...result.skipped,
            ...prepared.notes,
          ]),
        );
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

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(title: const Text('Import')),
      body: ListView(
        padding: const EdgeInsets.all(PasSpacing.page),
        children: [
          Text(
            'Choose a CSV file. It needs a Name column; Potency, Maker, Form, '
            'Location, Slot, Level, Expires and the rest are optional. Export '
            'from Aurum first to see every column.',
            style: PasTypography.bodyStandard.copyWith(
              color: colors.conclusionText,
            ),
          ),
          const SizedBox(height: PasSpacing.comfortable),
          PasOutlinedButton.icon(
            key: const ValueKey('choose-file'),
            onPressed: _busy ? null : _pick,
            icon: Icons.upload_file,
            label: _fileName ?? 'Choose file',
          ),
          if (result != null) ...[
            const SectionLabel('In this file'),
            Text(
              rows.isEmpty
                  ? 'No products to import.'
                  : rows.length == 1
                  ? '1 product, for example ${_preview(rows.first)}.'
                  : '${rows.length} products, for example ${_preview(rows.first)}.',
              style: PasTypography.bodyLarge.copyWith(
                color: colors.evidenceText,
              ),
            ),
            if (result.skipped.isNotEmpty) ...[
              const SizedBox(height: PasSpacing.standard),
              for (final note in result.skipped)
                Padding(
                  padding: const EdgeInsets.only(bottom: PasSpacing.tight),
                  child: Text(
                    note,
                    style: PasTypography.bodySmall.copyWith(
                      color: colors.warning,
                    ),
                  ),
                ),
            ],
            if (rows.isNotEmpty) ...[
              const SizedBox(height: PasSpacing.generous),
              PasButton(
                key: const ValueKey('import'),
                onPressed: _busy ? null : _import,
                child: Text(
                  rows.length == 1
                      ? 'Import 1 product'
                      : 'Import ${rows.length} products',
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  String _preview(ImportedRow row) {
    final potency = row.fields['potency'];
    final kind = row.fields['kind'];
    final name = row.fields['name']! as String;
    return kind == ProductKind.single.name && potency != null
        ? '$name $potency'
        : name;
  }
}
