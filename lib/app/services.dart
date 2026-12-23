import 'dart:async';

import 'package:veralume_domain/domain/sync/sync_transport.dart';

import '../application/guide_service.dart';
import '../application/inventory_service.dart';
import '../application/pro_access.dart';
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
  }) : pro = ProAccess(
         repository,
         ownPro: () => purchases.isPro,
         ownChanges: purchases.proChanges,
       ),
       sync = SyncEngine(
         transport,
         repository,
         sharing: sharing,
         ownPro: () => purchases.settled ? purchases.isPro : null,
       ) {
    inventory = InventoryService(repository, isPro: () => pro.unlocked);
    protocols = ProtocolService(repository, unlocked: () => pro.unlocked);
    guides = GuideService(repository, unlocked: () => pro.unlocked);
  }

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
  late final InventoryService inventory;
  late final ProtocolService protocols;
  late final GuideService guides;
  final SyncEngine sync;

  /// Whether adding is free of the limits: the user's own purchase, or in
  /// a shared inventory its owner's.
  final ProAccess pro;

  StreamSubscription<void>? _summarySubscription;
  StreamSubscription<bool>? _proSubscription;
  StreamSubscription<bool?>? _planSubscription;
  Timer? _summaryDebounce;

  /// Starts background work: iCloud sync and the VeraLume summary. None is awaited by launch; each fails quietly and retries
  /// on the next change.
  void startBackgroundWork({bool sync = true}) {
    if (sync) unawaited(this.sync.start());
    // A purchase or refund reaches the people the user shares with.
    _proSubscription = purchases.proChanges.listen(
      (_) => unawaited(this.sync.syncNow()),
    );
    // Another of the user's devices says they have Pro and this one does
    // not know it yet: look for the purchase, silently.
    _planSubscription = repository.watchOwnerPro().listen((pro) async {
      if (pro != true || purchases.isPro) return;
      if (Membership.decode(await repository.setting(membershipKey)) != null) {
        return;
      }
      await purchases.findPurchase();
    });
    _summarySubscription = repository.changes.listen((_) {
      _summaryDebounce?.cancel();
      _summaryDebounce = Timer(
        const Duration(seconds: 1),
        () => unawaited(writeSummary()),
      );
    });
    unawaited(writeSummary());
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
    await _proSubscription?.cancel();
    await _planSubscription?.cancel();
    await pro.dispose();
    await sync.dispose();
    await purchases.dispose();
    openFda.close();
    await database.close();
  }
}
