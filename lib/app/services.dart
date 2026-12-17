import 'dart:async';

import 'package:veralume_domain/domain/sync/sync_transport.dart';

import '../application/guide_service.dart';
import '../application/inventory_service.dart';
import '../application/protocol_service.dart';
import '../application/sharing.dart';
import '../application/sync_engine.dart';
import '../data/database.dart';
import '../data/inventory_repository.dart';
import '../domain/inventory_summary.dart';
import '../domain/location.dart';
import '../infrastructure/app_group_summary.dart';
import '../infrastructure/meaning.dart';
import '../infrastructure/open_fda_client.dart';
import '../infrastructure/opened_files.dart';
import '../infrastructure/purchases.dart';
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
    this.sharing,
    this.meaning = const AppleMeaningRanker(),
    this.openedFiles = const AppleOpenedFiles(),
  }) : inventory = InventoryService(repository, isPro: () => purchases.isPro),
       protocols = ProtocolService(repository, unlocked: () => purchases.isPro),
       guides = GuideService(repository, unlocked: () => purchases.isPro),
       sync = SyncEngine(transport, repository, sharing: sharing);

  final AurumDatabase database;
  final InventoryRepository repository;
  final PurchaseService purchases;
  final SyncTransport transport;

  /// iCloud sharing; null where the platform has none.
  final SharingPlatform? sharing;
  final OpenFdaClient openFda;
  final TextRecognizer textRecognizer;

  /// Compares meaning on the device, for Protocols search.
  final MeaningRanker meaning;

  /// Aurum files the user opens in Aurum: protocols someone sent them.
  final OpenedFiles openedFiles;
  final SummaryWriter summaryWriter;
  final InventoryService inventory;
  final ProtocolService protocols;
  final GuideService guides;
  final SyncEngine sync;

  StreamSubscription<void>? _summarySubscription;
  Timer? _summaryDebounce;

  /// Starts background work: iCloud sync and the VeraLume summary. None is awaited by launch; each fails quietly and retries
  /// on the next change.
  void startBackgroundWork({bool sync = true}) {
    if (sync) unawaited(this.sync.start());
    _summarySubscription = repository.changes.listen((_) {
      _summaryDebounce?.cancel();
      _summaryDebounce = Timer(const Duration(seconds: 1), () {
        unawaited(writeSummary());
        // One synced from a device on an earlier version, too.
        unawaited(_splitStoredOptions());
      });
    });
    unawaited(writeSummary());
    unawaited(_splitStoredOptions());
  }

  /// Fails quietly: it runs again on the next change.
  Future<void> _splitStoredOptions() async {
    try {
      await protocols.splitStoredOptions();
    } on Object {
      // Kept as it was; shown as lines tried in order meanwhile.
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
