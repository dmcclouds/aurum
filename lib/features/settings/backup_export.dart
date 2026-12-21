import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../application/sharing.dart';
import '../../domain/backup.dart';
import '../common/form_rows.dart';
import '../common/widgets.dart';
import '../protocols/protocol_files.dart';
import 'import_export.dart';

/// Settings › Backup & Export: everything in one file, or the inventory
/// as a spreadsheet.
class BackupExportScreen extends ConsumerWidget {
  const BackupExportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final caption = PasTypography.bodySmall.copyWith(
      color: colors.conclusionText,
    );
    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(bottom: largeTitle(context, 'Backup & Export')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: PasSpacing.section),
        children: [
          FormSection(
            title: 'Backup',
            rows: [
              Padding(
                padding: const EdgeInsets.all(PasSpacing.generous),
                child: Column(
                  children: [
                    IconTile.gold(
                      context,
                      Icons.inventory_2_outlined,
                      size: 52,
                    ),
                    const SizedBox(height: PasSpacing.standard),
                    Text(
                      'Everything in Aurum, in one file',
                      textAlign: TextAlign.center,
                      style: PasTypography.bodyLarge.copyWith(
                        color: colors.evidenceText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: PasSpacing.standard),
                    MainButton(
                      key: const ValueKey('back-up'),
                      onPressed: () => backUp(context, ref),
                      child: const Text('Back up'),
                    ),
                  ],
                ),
              ),
            ],
            footer: Text('To restore it, choose it in Import.', style: caption),
          ),
          FormSection(
            title: 'Export',
            rows: [
              PasListRow(
                key: const ValueKey('export-inventory'),
                leading: IconTile.gold(context, Icons.table_chart_outlined),
                title: 'Inventory',
                subtitle: 'CSV, for spreadsheets',
                onTap: () => exportInventory(context, ref),
              ),
              if (ref.watch(protocolsOnProvider).value ?? true)
                PasListRow(
                  key: const ValueKey('export-protocols'),
                  leading: IconTile.plum(context, Icons.notes),
                  title: 'Protocols',
                  subtitle: 'Text, to read or change anywhere',
                  onTap: () => exportProtocolsText(context, ref),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Writes everything to an Aurum backup and opens the share sheet for it,
/// to save in Files or send anywhere.
Future<void> backUp(BuildContext context, WidgetRef ref) async {
  final service = ref.read(backupServiceProvider);
  final bytes = service.encode(await service.current());
  final directory = await getTemporaryDirectory();
  final stamp = DateFormat('yyyy-MM-dd').format(DateTime.now());
  final file = File('${directory.path}/Aurum backup $stamp.$backupExtension');
  await file.writeAsBytes(bytes);
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'application/x-aurum-backup')],
      subject: 'Aurum backup',
    ),
  );
}

/// Restores a backup's [bytes] after asking: everything in Aurum is
/// replaced, on every device. Only in the user's own inventory.
Future<void> restoreBackup(
  BuildContext context,
  WidgetRef ref,
  List<int> bytes,
) async {
  // What is stored, not what has loaded: just after launch (a backup
  // file that opened Aurum) the screen may not know yet.
  if (await ref.read(membershipProvider.future) != null ||
      ref.read(viewOnlyProvider)) {
    if (!context.mounted) return;
    showMessage(
      context,
      'A backup can be restored only in your own inventory.',
    );
    return;
  }
  if (!context.mounted) return;
  final service = ref.read(backupServiceProvider);
  final Backup backup;
  try {
    backup = service.decode(bytes);
  } on BackupTooNew {
    showMessage(
      context,
      'This backup is from a newer Aurum. Update to restore it.',
    );
    return;
  } on BackupUnreadable {
    showMessage(context, "That file isn't a backup Aurum can read.");
    return;
  }
  final ok = await confirm(
    context,
    title: 'Replace everything?',
    message:
        '${backupContents(backup)}\n\n'
        'Everything in Aurum now is deleted, on every device.',
    action: 'Replace',
    destructive: true,
  );
  if (!ok || !context.mounted) return;
  try {
    await service.restore(backup);
  } on OwnInventoryOnly {
    if (context.mounted) {
      showMessage(
        context,
        'A backup can be restored only in your own inventory.',
      );
    }
    return;
  }
  // A filter on a location the backup doesn't have would show nothing.
  ref.read(inventoryViewProvider.notifier).clear();
  if (context.mounted) showMessage(context, 'Backup restored');
}

/// "Backup from 18 Dec 2026: 42 products, 12 protocols, 2 guides."
String backupContents(Backup backup) {
  String count(String kind, String one, String many) =>
      switch (backup.count(kind)) {
        1 => '1 $one',
        final n => '$n $many',
      };
  final date = DateFormat.yMMMd().format(backup.created.toLocal());
  final parts = [
    count('product', 'product', 'products'),
    if (backup.count('protocol') > 0)
      count('protocol', 'protocol', 'protocols'),
    if (backup.count('guide') > 0) count('guide', 'guide', 'guides'),
  ];
  return 'Backup from $date: ${parts.join(', ')}.';
}
