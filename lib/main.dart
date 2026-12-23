import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'app/services.dart';
import 'data/database.dart';
import 'data/inventory_repository.dart';
import 'infrastructure/app_group_summary.dart';
import 'infrastructure/open_fda_client.dart';
import 'infrastructure/purchases.dart';
import 'infrastructure/sync/cloudkit_sync_transport.dart';
import 'infrastructure/text_recognition.dart';

const _proCacheKey = 'pro.cached';

/// Set once this install has looked for a purchase from another device.
const _proSearchedKey = 'pro.searched';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final database = AurumDatabase.open();
  final repository = InventoryRepository(database);

  // Purchases must be configured before anything reads Pro status. A
  // missing key or unreachable store never stops launch; the last known
  // state is used.
  final purchases = await RevenueCatPurchaseService.start(
    cachedPro: await repository.setting(_proCacheKey) == 'true',
    saveCache: (pro) => repository.setSetting(_proCacheKey, '$pro'),
    searchedBefore: await repository.setting(_proSearchedKey) == 'true',
    markSearched: () => repository.setSetting(_proSearchedKey, 'true'),
  );

  final cloudKit = CloudKitSyncTransport();
  final services = AppServices(
    database: database,
    repository: repository,
    purchases: purchases,
    transport: cloudKit,
    sharing: cloudKit,
    openFda: OpenFdaClient(),
    textRecognizer: VisionTextRecognizer(),
    summaryWriter: AppGroupSummaryWriter(),
  )..startBackgroundWork();

  runApp(
    ProviderScope(
      overrides: [appServicesProvider.overrideWithValue(services)],
      child: const AurumApp(),
    ),
  );
}
