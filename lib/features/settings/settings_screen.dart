import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:veralume_domain/domain/sync/sync_transport.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../application/pro_access.dart';
import '../../application/sharing.dart';
import '../../application/sync_engine.dart';
import '../../domain/free_limit.dart';
import '../common/form_rows.dart';
import '../common/widgets.dart';
import '../paywall/paywall.dart';

/// Aurum's privacy policy on its website, opened in the browser.
final privacyPolicyUrl = Uri.parse('https://xaleth.com/aurum-privacy');

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pasColors;
    final isPro = ref.watch(isProProvider);
    final source = ref.watch(proSourceProvider).value;
    final count = ref.watch(productsProvider).value?.length ?? 0;
    final sync = ref.watch(syncStateProvider).value;
    final member = ref.watch(membershipProvider).value;
    final owner = member?.ownerDisplayName;
    final viewOnly = ref.watch(viewOnlyProvider);
    final shareEnded = ref.watch(shareEndedProvider).value ?? false;
    final customerId = ref.watch(customerIdProvider).value;

    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(bottom: largeTitle(context, 'Settings')),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: PasSpacing.page),
        children: [
          const SizedBox(height: PasSpacing.compact),
          // First, where someone looking for help will see it.
          PasListSection(
            backgroundColor: context.pasColors.pageGround,
            children: [
              PasListRow(
                key: const ValueKey('help-row'),
                leading: IconTile.grey(context, Icons.help_outline),
                title: 'Help',
                onTap: () => context.push('/settings/help'),
              ),
              PasListRow(
                key: const ValueKey('privacy-row'),
                leading: IconTile.grey(context, Icons.lock_outline),
                title: 'Privacy Policy',
                onTap: () => launchUrl(
                  privacyPolicyUrl,
                  mode: LaunchMode.externalApplication,
                ),
              ),
            ],
          ),
          const SizedBox(height: PasSpacing.generous),
          PasListSection(
            backgroundColor: context.pasColors.pageGround,
            header: 'Aurum Pro',
            children: [
              // In a shared inventory its owner's Pro decides.
              if (source == ProSource.owner)
                PasListRow(
                  key: const ValueKey('pro-from-owner'),
                  leading: IconTile.gold(context, Icons.star_outline),
                  title: 'Pro unlocked',
                  subtitle: "Covered by ${owner ?? 'the owner'}'s Pro",
                  showChevron: false,
                )
              else if (source == ProSource.ownerFree)
                PasListRow(
                  key: const ValueKey('pro-owner-free'),
                  leading: IconTile.gold(context, Icons.star_outline),
                  title: 'Free version',
                  subtitle: owner == null
                      ? "In a shared inventory, its owner's Pro decides"
                      : "In $owner's inventory, their Pro decides",
                  showChevron: false,
                )
              else if (isPro)
                PasListRow(
                  leading: IconTile.gold(context, Icons.star_outline),
                  title: 'Pro unlocked',
                  subtitle: 'No limit on products',
                  showChevron: false,
                )
              else ...[
                PasListRow(
                  key: const ValueKey('unlock-pro'),
                  leading: IconTile.gold(context, Icons.star_outline),
                  title: 'Unlock Pro',
                  subtitle: '$count of $freeProductLimit free products used',
                  onTap: () => showPaywall(context),
                ),
                PasListRow(
                  leading: IconTile.gold(context, Icons.restore),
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
                          pro ? 'Pro unlocked' : 'No purchase found',
                        );
                      }
                    } on Object {
                      if (context.mounted) {
                        showMessage(context, "Can't reach the App Store.");
                      }
                    }
                  },
                ),
              ],
              // The purchase record's ID, for help with a purchase. Copied,
              // never shown: it is long and means nothing to read.
              if (customerId != null && customerId.isNotEmpty)
                PasListRow(
                  key: const ValueKey('copy-id'),
                  leading: IconTile.gold(context, Icons.copy_outlined),
                  title: 'Copy ID',
                  subtitle: 'For help with a purchase',
                  showChevron: false,
                  onTap: () async {
                    await Clipboard.setData(ClipboardData(text: customerId));
                    if (context.mounted) showMessage(context, 'ID copied');
                  },
                ),
            ],
          ),
          const SizedBox(height: PasSpacing.generous),
          const _ProtocolsSection(),
          const SizedBox(height: PasSpacing.generous),
          const _DisplaySection(),
          const SizedBox(height: PasSpacing.generous),
          PasListSection(
            backgroundColor: context.pasColors.pageGround,
            header: 'iCloud',
            children: [
              // What sync is doing, under its switch. On, a tap syncs
              // now; off, it turns sync on.
              PasListRow(
                key: ValueKey(sync is SyncOff ? 'sync-switch-row' : 'sync-row'),
                leading: IconTile.teal(context, Icons.cloud_outlined),
                title: 'iCloud sync',
                subtitle: sync is SyncOff
                    ? 'Keeps your devices the same'
                    : _syncStatus(sync),
                showChevron: false,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (sync is SyncRunning)
                      const Padding(
                        padding: EdgeInsets.only(right: PasSpacing.compact),
                        child: SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator.adaptive(
                            strokeWidth: 2,
                          ),
                        ),
                      ),
                    Switch.adaptive(
                      key: const ValueKey('sync-switch'),
                      value: sync is! SyncOff,
                      onChanged: (on) => _setSync(context, ref, on),
                    ),
                  ],
                ),
                onTap: switch (sync) {
                  SyncOff() => () => _setSync(context, ref, true),
                  SyncRunning() => null,
                  _ => () => ref.read(appServicesProvider).sync.syncNow(),
                },
              ),
              if (shareEnded)
                PasListRow(
                  key: const ValueKey('share-ended'),
                  title: 'Sharing ended',
                  subtitle: 'This is your own inventory again',
                  showChevron: false,
                  trailing: const Icon(Icons.close, size: 18),
                  onTap: () => ref
                      .read(repositoryProvider)
                      .setSetting(shareEndedKey, null),
                ),
              // Sharing needs iCloud sync working on this device.
              if (sync is! SyncOff && sync is! SyncUnavailable)
                const _SharingRow(),
            ],
          ),
          const SizedBox(height: PasSpacing.generous),
          PasListSection(
            backgroundColor: context.pasColors.pageGround,
            header: 'Data',
            children: [
              if (!viewOnly)
                PasListRow(
                  key: const ValueKey('import-row'),
                  leading: IconTile.gold(context, Icons.file_download_outlined),
                  title: 'Import',
                  subtitle: 'A backup, protocols, or products from a CSV file',
                  onTap: () => context.push('/settings/import'),
                ),
              PasListRow(
                key: const ValueKey('backup-export-row'),
                leading: IconTile.gold(context, Icons.file_upload_outlined),
                title: 'Backup & Export',
                subtitle: 'Everything, or your inventory or protocols',
                onTap: () => context.push('/settings/backup-export'),
              ),
            ],
          ),
          // A member's inventory is the owner's: they leave it instead.
          if (member == null) ...[
            const SizedBox(height: PasSpacing.generous),
            const _DeleteAllData(),
          ],
          const SizedBox(height: PasSpacing.generous),
          Text(
            'For inventory only. Not medical advice.',
            textAlign: TextAlign.center,
            style: PasTypography.caption.copyWith(color: colors.conclusionText),
          ),
          if (ref.watch(appVersionProvider).value case final version?) ...[
            const SizedBox(height: PasSpacing.tight),
            Text(
              'Aurum $version',
              key: const ValueKey('app-version'),
              textAlign: TextAlign.center,
              style: PasTypography.caption.copyWith(
                color: colors.conclusionText,
              ),
            ),
          ],
          const SizedBox(height: PasSpacing.section),
        ],
      ),
    );
  }

  /// The status under iCloud sync: "Synced 2 min ago · Tap to sync now".
  String _syncStatus(SyncState? state) {
    final detail = _syncDetail(state);
    return detail == null ? _syncTitle(state) : '${_syncTitle(state)}. $detail';
  }

  String _syncTitle(SyncState? state) => switch (state) {
    SyncRunning() => 'Syncing…',
    SyncOff() => 'Off',
    SyncUnavailable(status: CloudKitAccountStatus.noAccount) =>
      'Not signed in to iCloud',
    SyncUnavailable(status: CloudKitAccountStatus.restricted) =>
      'iCloud is restricted',
    SyncUnavailable() => 'iCloud is not available',
    SyncFailed() => 'Last sync failed',
    SyncIdle(lastSuccess: null) || null => 'Not synced yet',
    SyncIdle(:final lastSuccess?) => 'Synced ${_ago(lastSuccess)}',
  };

  String? _syncDetail(SyncState? state) => switch (state) {
    SyncUnavailable() => 'Saved on this device until iCloud is available.',
    SyncFailed(:final lastSuccess) =>
      'Changes will sync next time.${lastSuccess == null ? '' : ' Last synced ${_ago(lastSuccess)}.'}',
    SyncIdle() => 'Tap to sync now.',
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

/// Starts over. Typing ERASE is the confirmation, as in VeraLume: harder to
/// do by accident than a tap.
class _DeleteAllData extends ConsumerWidget {
  const _DeleteAllData();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PasListSection(
      backgroundColor: context.pasColors.pageGround,
      children: [
        PasListRow(
          key: const ValueKey('delete-all-data'),
          title: 'Delete all data',
          subtitle: 'Everything, on every device',
          isDestructive: true,
          showChevron: false,
          onTap: () async {
            final status = ref.read(shareStatusProvider).value;
            final ok = await showDialog<bool>(
              context: context,
              builder: (context) => _EraseDialog(
                sharedWith: status is OwnerShareStatus ? status.people : 0,
              ),
            );
            if (ok != true || !context.mounted) return;
            try {
              await ref.read(inventoryServiceProvider).deleteAllData();
            } on OwnInventoryOnly {
              return;
            }
            // A filter on a deleted location would show nothing.
            ref.read(inventoryViewProvider.notifier).clear();
            if (context.mounted) showMessage(context, 'Everything deleted');
          },
        ),
      ],
    );
  }
}

class _EraseDialog extends StatefulWidget {
  const _EraseDialog({this.sharedWith = 0});

  /// How many people the inventory is shared with: they lose it too.
  final int sharedWith;

  static const phrase = 'ERASE';

  @override
  State<_EraseDialog> createState() => _EraseDialogState();
}

class _EraseDialogState extends State<_EraseDialog> {
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  bool get _ready => _typed.text.trim().toUpperCase() == _EraseDialog.phrase;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return AlertDialog.adaptive(
      title: const Text('Delete everything?'),
      // A text field needs Material under it in the iOS dialog.
      content: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [
                'Every product, location, protocol, guide and To Buy item, on all your devices.',
                if (widget.sharedWith == 1)
                  'Also for the person you share it with.',
                if (widget.sharedWith > 1)
                  'Also for the ${widget.sharedWith} people you share it with.',
                "This can't be undone. Back up first to keep a copy.",
              ].join(' '),
            ),
            const SizedBox(height: PasSpacing.comfortable),
            TextField(
              key: const ValueKey('erase-phrase'),
              controller: _typed,
              autocorrect: false,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Type ${_EraseDialog.phrase} to confirm',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const ValueKey('erase-confirm'),
          onPressed: _ready ? () => Navigator.pop(context, true) : null,
          style: TextButton.styleFrom(
            foregroundColor: colors.destructiveAction,
          ),
          child: const Text('Delete'),
        ),
      ],
    );
  }
}

/// Turning sync off asks first and says what stays where; on needs no
/// question.
Future<void> _setSync(BuildContext context, WidgetRef ref, bool on) async {
  final sync = ref.read(appServicesProvider).sync;
  if (!on) {
    final ok = await confirm(
      context,
      title: 'Turn off iCloud sync?',
      message:
          'This device stops syncing. Your iCloud copy and other devices '
          'keep everything. Turn it on again to catch up.',
      action: 'Turn off',
    );
    if (!ok) return;
  }
  await sync.setOn(on);
}

/// Light, Dark or Automatic, as in the iPhone's Display & Brightness.
class _DisplaySection extends ConsumerWidget {
  const _DisplaySection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(appearanceProvider).value ?? ThemeMode.system;
    return PasListSection(
      backgroundColor: context.pasColors.pageGround,
      header: 'Appearance',
      children: [
        Padding(
          padding: const EdgeInsets.all(PasSpacing.standard),
          child: SizedBox(
            width: double.infinity,
            child: PasSegmentedControl<ThemeMode>(
              key: const ValueKey('appearance'),
              groupValue: mode,
              children: const {
                ThemeMode.light: Text(
                  'Light',
                  key: ValueKey('appearance-light'),
                ),
                ThemeMode.dark: Text('Dark', key: ValueKey('appearance-dark')),
                ThemeMode.system: Text(
                  'Automatic',
                  key: ValueKey('appearance-automatic'),
                ),
              },
              onValueChanged: (mode) => ref.read(repositoryProvider).setSetting(
                appearanceKey,
                switch (mode) {
                  ThemeMode.light => 'light',
                  ThemeMode.dark => 'dark',
                  ThemeMode.system => null,
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Sharing this inventory, or the shared one this device shows.
class _SharingRow extends ConsumerWidget {
  const _SharingRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final member = ref.watch(membershipProvider).value;
    if (member != null) {
      final owner = member.ownerDisplayName;
      return PasListRow(
        key: const ValueKey('shared-inventory-row'),
        leading: IconTile.teal(context, Icons.people_outline),
        title: owner == null ? 'Shared inventory' : "$owner's inventory",
        subtitle: member.viewOnly
            ? 'Shared with you · View only'
            : 'Shared with you · Can make changes',
        onTap: () => _leave(context, ref, owner),
      );
    }
    final status = ref.watch(shareStatusProvider).value;
    final people = status is OwnerShareStatus ? status.people : 0;
    return PasListRow(
      key: const ValueKey('share-row'),
      leading: IconTile.teal(context, Icons.people_outline),
      title: 'Share with family',
      subtitle: switch (people) {
        0 => 'Let others see or change this inventory',
        1 => 'Shared with 1 person',
        _ => 'Shared with $people people',
      },
      onTap: () async {
        try {
          await ref.read(appServicesProvider).sync.presentShare();
        } on Object {
          if (context.mounted) {
            showMessage(context, "Couldn't open sharing. Try again.");
          }
        }
      },
    );
  }

  Future<void> _leave(
    BuildContext context,
    WidgetRef ref,
    String? owner,
  ) async {
    final whose = owner == null ? 'the shared inventory' : "$owner's inventory";
    final ok = await confirm(
      context,
      title: 'Leave $whose?',
      message:
          'This iPhone goes back to your own inventory. '
          '${owner == null ? 'The shared one' : "$owner's"} stays as it is.',
      action: 'Leave',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(appServicesProvider).sync.leave();
      if (context.mounted) showMessage(context, 'Back to your own inventory');
    } on Object {
      if (context.mounted) {
        showMessage(
          context,
          "Couldn't leave. Check your connection and try again.",
        );
      }
    }
  }
}

/// Protocols are optional: one switch shows or hides the tab. Turning it
/// off only hides them.
class _ProtocolsSection extends ConsumerWidget {
  const _ProtocolsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(protocolsOnProvider).value ?? false;
    final repo = ref.read(repositoryProvider);
    Future<void> set(bool value) =>
        repo.setSetting(protocolsOnKey, value ? 'true' : 'false');

    return PasListSection(
      backgroundColor: context.pasColors.pageGround,
      header: 'Features',
      footer: on
          ? 'Your protocols and guides, checked against your inventory.'
          : 'Off: Aurum is inventory only. Your protocols and guides are kept.',
      children: [
        PasListRow(
          key: const ValueKey('protocols-switch-row'),
          leading: IconTile.plum(context, Icons.menu_book_outlined),
          title: 'Protocols',
          showChevron: false,
          trailing: Switch.adaptive(
            key: const ValueKey('protocols-switch'),
            value: on,
            onChanged: set,
          ),
          onTap: () => set(!on),
        ),
      ],
    );
  }
}
