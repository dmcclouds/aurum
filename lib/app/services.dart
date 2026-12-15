import 'dart:async';

import 'package:veralume_domain/domain/sync/sync_transport.dart';

import '../application/inventory_service.dart';
import '../application/sharing.dart';
import '../application/sync_engine.dart';
import '../data/database.dart';
import '../data/inventory_repository.dart';
import '../domain/expiry_reminders.dart';
import '../domain/inventory_summary.dart';
import '../domain/location.dart';
import '../infrastructure/app_group_summary.dart';
import '../infrastructure/open_fda_client.dart';
import '../infrastructure/purchases.dart';
import '../infrastructure/reminders.dart';
import '../infrastructure/text_recognition.dart';

/// Everything the app runs on, built once at launch. Tests build it with
/// fakes through the same constructor.
class AppServices {
  AppServices({
    required this.database,
    required this.repository,
    required this.purchases,
    required this.transport,
    required this.openFda,
    required this.textRecognizer,
    required this.summaryWriter,
    required this.reminders,
    this.sharing,
  }) : inventory = InventoryService(repository, isPro: () => purchases.isPro),
       sync = SyncEngine(transport, repository, sharing: sharing);

  final AurumDatabase database;
  final InventoryRepository repository;
  final PurchaseService purchases;
  final SyncTransport transport;

  /// iCloud sharing; null where the platform has none.
  final SharingPlatform? sharing;
  final OpenFdaClient openFda;
  final TextRecognizer textRecognizer;
  final SummaryWriter summaryWriter;
  final ReminderScheduler reminders;
  final InventoryService inventory;
  final SyncEngine sync;

  StreamSubscription<void>? _summarySubscription;
  Timer? _summaryDebounce;

  /// Starts background work: iCloud sync, the VeraLume summary and expiry
  /// reminders. None is awaited by launch; each fails quietly and retries
  /// on the next change.
  void startBackgroundWork({bool sync = true}) {
    if (sync) unawaited(this.sync.start());
    _summarySubscription = repository.changes.listen((_) {
      _summaryDebounce?.cancel();
      _summaryDebounce = Timer(const Duration(seconds: 1), () {
        unawaited(writeSummary());
        unawaited(updateReminders());
      });
    });
    unawaited(writeSummary());
    unawaited(updateReminders());
  }

  /// Whether expiry reminders are on, on this device. Off by default.
  static const expiryRemindersKey = 'reminders.expiry';

  /// Schedules expiry reminders from the current inventory if they are on,
  /// and cancels them if not. Run at launch and after every change, so
  /// the next twelve months are always covered.
  Future<void> updateReminders() async {
    try {
      final on = await repository.setting(expiryRemindersKey) == 'true';
      await reminders.replace(
        on
            ? planExpiryReminders(
                await repository.products(),
                repository.now().toLocal(),
              )
            : const [],
      );
    } on Object {
      // Reminders are a convenience; they never affect the inventory.
    }
  }

  Future<void> writeSummary() async {
    try {
      final products = await repository.products();
      final locations = LocationTree(await repository.locations());
      await summaryWriter.write(
        buildInventorySummary(
          products: products,
          locations: locations,
          generatedAt: repository.now(),
        ),
      );
    } on Object {
      // The summary is a convenience for VeraLume; it never affects Aurum.
    }
  }

  Future<void> dispose() async {
    _summaryDebounce?.cancel();
    await _summarySubscription?.cancel();
    await sync.dispose();
    await purchases.dispose();
    openFda.close();
    await database.close();
  }
}
