import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_domain/domain/sync/sync_transport.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/services.dart';
import '../../application/sync_engine.dart';
import '../../domain/free_limit.dart';
import '../common/widgets.dart';
import '../paywall/paywall.dart';
import 'import_export.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final isPro = ref.watch(isProProvider).value ?? false;
    final count = ref.watch(productsProvider).value?.length ?? 0;
    final sync = ref.watch(syncStateProvider).value;

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
        children: [
          const SizedBox(height: PasSpacing.compact),
          // First, where someone looking for help will see it.
          PasListSection(
            children: [
              PasListRow(
                key: const ValueKey('help-row'),
                title: 'Help',
                subtitle: 'How everything works',
                onTap: () => context.push('/settings/help'),
              ),
            ],
          ),
          const SizedBox(height: PasSpacing.generous),
          PasListSection(
            header: 'Aurum Pro',
            children: [
              if (isPro)
                const PasListRow(
                  title: 'Pro is unlocked',
                  subtitle: 'No limit on products',
                  showChevron: false,
                )
              else ...[
                PasListRow(
                  key: const ValueKey('unlock-pro'),
                  title: 'Unlock Pro',
                  subtitle: '$count of $freeProductLimit free products used',
                  onTap: () => showPaywall(context),
                ),
                PasListRow(
                  title: 'Restore purchase',
                  onTap: () async {
                    try {
                      final pro = await ref
                          .read(appServicesProvider)
                          .purchases
                          .restore();
                      if (context.mounted) {
                        showMessage(
                          context,
                          pro
                              ? 'Pro is unlocked.'
                              : 'No earlier purchase was found.',
                        );
                      }
                    } on Object {
                      if (context.mounted) {
                        showMessage(
                          context,
                          'The App Store could not be reached.',
                        );
                      }
                    }
                  },
                ),
              ],
            ],
          ),
          const SizedBox(height: PasSpacing.generous),
          const _RemindersSection(),
          const SizedBox(height: PasSpacing.generous),
          PasListSection(
            header: 'iCloud',
            children: [
              PasListRow(
                key: const ValueKey('sync-row'),
                title: _syncTitle(sync),
                subtitle: _syncDetail(sync),
                trailing: sync is SyncRunning
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator.adaptive(
                          strokeWidth: 2,
                        ),
                      )
                    : null,
                showChevron: false,
                onTap: sync is SyncRunning
                    ? null
                    : () => ref.read(appServicesProvider).sync.syncNow(),
              ),
            ],
          ),
          const SizedBox(height: PasSpacing.generous),
          PasListSection(
            header: 'Spreadsheet',
            children: [
              PasListRow(
                key: const ValueKey('import-row'),
                title: 'Import',
                subtitle: 'Add products from a CSV file',
                onTap: () => context.push('/settings/import'),
              ),
              PasListRow(
                title: 'Export',
                subtitle: 'Everything, as a CSV file',
                onTap: () => exportInventory(context, ref),
              ),
            ],
          ),
          const SizedBox(height: PasSpacing.generous),
          Text(
            'Aurum Apothecary keeps track of what you have. It does not give '
            'medical advice.',
            textAlign: TextAlign.center,
            style: PasTypography.caption.copyWith(color: colors.conclusionText),
          ),
          const _CustomerId(),
          const SizedBox(height: PasSpacing.section),
        ],
      ),
    );
  }

  String _syncTitle(SyncState? state) => switch (state) {
    SyncRunning() => 'Syncing…',
    SyncUnavailable(status: CloudKitAccountStatus.noAccount) =>
      'Not signed in to iCloud',
    SyncUnavailable(status: CloudKitAccountStatus.restricted) =>
      'iCloud is restricted',
    SyncUnavailable() => 'iCloud is not available',
    SyncFailed() => 'Last sync did not finish',
    SyncIdle(lastSuccess: null) || null => 'Not synced yet',
    SyncIdle() => 'Up to date',
  };

  String? _syncDetail(SyncState? state) => switch (state) {
    SyncUnavailable() =>
      'Everything is kept on this device until iCloud is available.',
    SyncFailed(:final lastSuccess) =>
      'Changes are kept and sent next time.${lastSuccess == null ? '' : ' Last synced ${_ago(lastSuccess)}.'}',
    SyncIdle(:final lastSuccess?) =>
      'Last synced ${_ago(lastSuccess)}. Tap to sync now.',
    _ => null,
  };

  String _ago(DateTime time) {
    final minutes = DateTime.now().toUtc().difference(time.toUtc()).inMinutes;
    if (minutes < 1) return 'just now';
    if (minutes < 60) return '$minutes min ago';
    final hours = minutes ~/ 60;
    if (hours < 24) return hours == 1 ? '1 hour ago' : '$hours hours ago';
    final days = hours ~/ 24;
    return days == 1 ? 'yesterday' : '$days days ago';
  }
}

/// The purchase record's ID, for support: kept small at the very bottom,
/// where it is out of the way but can be found and copied when someone
/// needs help with their purchase.
class _CustomerId extends ConsumerWidget {
  const _CustomerId();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    return FutureBuilder<String?>(
      future: ref.watch(appServicesProvider).purchases.customerId(),
      builder: (context, snapshot) {
        final id = snapshot.data;
        if (id == null || id.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: PasSpacing.generous),
          child: Semantics(
            button: true,
            label: 'Customer ID $id. Copy',
            excludeSemantics: true,
            child: GestureDetector(
              key: const ValueKey('customer-id'),
              behavior: HitTestBehavior.opaque,
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: id));
                if (context.mounted) showMessage(context, 'Customer ID copied');
              },
              child: Column(
                children: [
                  Text(
                    'Customer ID',
                    style: PasTypography.caption.copyWith(
                      color: colors.conclusionText,
                    ),
                  ),
                  const SizedBox(height: PasSpacing.extraTight),
                  Text(
                    id,
                    textAlign: TextAlign.center,
                    style: PasTypography.caption.copyWith(
                      color: colors.conclusionText,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Expiry reminders: off by default, since many people keep remedies well
/// past the printed date. Turning them on asks iOS for permission first.
class _RemindersSection extends ConsumerWidget {
  const _RemindersSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(expiryRemindersOnProvider).value ?? false;
    Future<void> turn(bool value) async {
      final services = ref.read(appServicesProvider);
      if (value && !await services.reminders.requestPermission()) {
        if (context.mounted) {
          showMessage(
            context,
            'Allow notifications for Aurum in the Settings app.',
          );
        }
        return;
      }
      await services.repository.setSetting(
        AppServices.expiryRemindersKey,
        value ? 'true' : null,
      );
      await services.updateReminders();
    }

    return PasListSection(
      header: 'Reminders',
      children: [
        PasListRow(
          key: const ValueKey('expiry-reminders'),
          title: 'Expiry reminders',
          subtitle: 'On the 1st of a month, for what expires that month',
          showChevron: false,
          trailing: Switch.adaptive(
            key: const ValueKey('expiry-reminders-switch'),
            value: on,
            onChanged: turn,
          ),
          onTap: () => turn(!on),
        ),
      ],
    );
  }
}
