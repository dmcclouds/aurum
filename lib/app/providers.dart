import 'dart:convert';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/backup_service.dart';
import '../application/guide_service.dart';
import '../application/inventory_service.dart';
import '../application/pro_access.dart';
import '../application/protocol_service.dart';
import '../application/sharing.dart';
import '../application/sync_engine.dart';
import '../data/inventory_repository.dart';
import '../domain/barcode_entry.dart';
import '../domain/guide.dart';
import '../domain/inventory_filter.dart';
import '../domain/location.dart';
import '../domain/product.dart';
import '../domain/protocol.dart';
import '../domain/to_buy_item.dart';
import '../infrastructure/app_version.dart';
import 'services.dart';

/// Provided once at launch (or by a test) through `ProviderScope.overrides`.
final appServicesProvider = Provider<AppServices>(
  (ref) => throw UnimplementedError('appServicesProvider must be overridden'),
);

final repositoryProvider = Provider<InventoryRepository>(
  (ref) => ref.watch(appServicesProvider).repository,
);

final inventoryServiceProvider = Provider<InventoryService>(
  (ref) => ref.watch(appServicesProvider).inventory,
);

final protocolServiceProvider = Provider<ProtocolService>(
  (ref) => ref.watch(appServicesProvider).protocols,
);

final guideServiceProvider = Provider<GuideService>(
  (ref) => ref.watch(appServicesProvider).guides,
);

final backupServiceProvider = Provider<BackupService>(
  (ref) => BackupService(ref.watch(repositoryProvider)),
);

/// The current time; overridden in tests.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Where cases show as a list of slots instead of a grid, on this device.
const caseAsListKey = 'cases.asList';

/// Light, Dark, or unset for Automatic (the iPhone's own setting). This
/// device only, like the iPhone's.
const appearanceKey = 'display.appearance';

final appearanceProvider = StreamProvider<ThemeMode>(
  (ref) => ref
      .watch(repositoryProvider)
      .watchSetting(appearanceKey)
      .map(
        (value) => switch (value) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          // Unset, or a value a later version wrote: follow the iPhone.
          _ => ThemeMode.system,
        },
      ),
);

/// True when cases show their slots as a list. A grid unless chosen.
final caseAsListProvider = StreamProvider<bool>(
  (ref) => ref
      .watch(repositoryProvider)
      .watchSetting(caseAsListKey)
      .map((value) => value == 'true'),
);

/// The locations opened in the Locations outline, on this device.
const openLocationsKey = 'locations.open';

/// Conditions opened or closed on the Protocols tab: this device's view,
/// not backed up, as [openLocationsKey].
const openConditionsKey = 'protocols.open';

final openLocationsProvider = StreamProvider<Set<String>>(
  (ref) => ref
      .watch(repositoryProvider)
      .watchSetting(openLocationsKey)
      .map(
        (value) => value == null || value.isEmpty
            ? const <String>{}
            : value.split(',').toSet(),
      ),
);

/// Set once the user closes the tip on Remedies and Products.
const viewsTipKey = 'tips.views';

final viewsTipSeenProvider = StreamProvider<bool>(
  (ref) => ref
      .watch(repositoryProvider)
      .watchSetting(viewsTipKey)
      .map((value) => value == 'true'),
);

/// Whether the Protocols tab (protocols and guides) shows. On unless the
/// user turned it off; turning it off only hides them. Kept on this device
/// only: 'false' when turned off.
const protocolsOnKey = 'protocols.on';

final protocolsOnProvider = StreamProvider<bool>(
  (ref) => ref
      .watch(repositoryProvider)
      .watchSetting(protocolsOnKey)
      .map((value) => value != 'false'),
);

final protocolsProvider = StreamProvider<List<Protocol>>(
  (ref) => ref.watch(repositoryProvider).watchProtocols(),
);

final guidesProvider = StreamProvider<List<Guide>>(
  (ref) => ref.watch(repositoryProvider).watchGuides(),
);

final toBuyItemsProvider = StreamProvider<List<ToBuyItem>>(
  (ref) => ref.watch(repositoryProvider).watchToBuy(),
);

final productsProvider = StreamProvider<List<Product>>(
  (ref) => ref.watch(repositoryProvider).watchProducts(),
);

final locationsProvider = StreamProvider<List<Location>>(
  (ref) => ref.watch(repositoryProvider).watchLocations(),
);

final barcodesProvider = StreamProvider<List<BarcodeEntry>>(
  (ref) => ref.watch(repositoryProvider).watchBarcodes(),
);

final locationTreeProvider = Provider<LocationTree>(
  (ref) => LocationTree(ref.watch(locationsProvider).value ?? const []),
);

/// Whether adding is free of the limits on this device now.
final isProProvider = Provider<bool>(
  (ref) => ref.watch(proSourceProvider).value?.unlocked ?? false,
);

/// Where Pro comes from: the user's own purchase, or in a shared inventory
/// its owner's.
final proSourceProvider = StreamProvider<ProSource>((ref) async* {
  final pro = ref.watch(appServicesProvider).pro;
  yield pro.source;
  yield* pro.changes;
});

final syncStateProvider = StreamProvider<SyncState>((ref) async* {
  final sync = ref.watch(appServicesProvider).sync;
  yield sync.state;
  yield* sync.states;
});

/// Makers seen in the user's own inventory, most used first, for
/// suggestions alongside the built-in list.
final ownMakersProvider = Provider<List<String>>((ref) {
  final products = ref.watch(productsProvider).value ?? const [];
  return _byUse(products.map((p) => p.maker));
});

final ownTagsProvider = Provider<List<String>>((ref) {
  final products = ref.watch(productsProvider).value ?? const [];
  return _byUse(products.expand((p) => p.tags));
});

/// Tags on protocols, most used first: the Protocols list's tag filter.
final protocolTagsProvider = Provider<List<String>>((ref) {
  final protocols = ref.watch(protocolsProvider).value ?? const [];
  return _byUse(protocols.expand((p) => p.tags));
});

/// Every tag in use, on products and protocols alike: one list of tags,
/// suggested wherever tags are added.
final allTagsProvider = Provider<List<String>>((ref) {
  final products = ref.watch(productsProvider).value ?? const [];
  final protocols = ref.watch(protocolsProvider).value ?? const [];
  return _byUse([
    ...products.expand((p) => p.tags),
    ...protocols.expand((p) => p.tags),
  ]);
});

/// Forms to offer: the built-in list, then any the user has typed.
final formChoicesProvider = Provider<List<String>>((ref) {
  final products = ref.watch(productsProvider).value ?? const [];
  return choicesWithOwn(productForms, _byUse(products.map((p) => p.form)));
});

/// The form chips on the add screen: the user's most used first.
final quickFormsProvider = Provider<List<String>>((ref) {
  final products = ref.watch(productsProvider).value ?? const [];
  return quickChoices(
    productForms,
    _byUse(products.map((p) => p.form)),
    count: 4,
  );
});

/// Size units to offer: the built-in list, then any the user has typed.
final unitChoicesProvider = Provider<List<String>>((ref) {
  final products = ref.watch(productsProvider).value ?? const [];
  return choicesWithOwn(sizeUnits, _byUse(products.map((p) => p.sizeUnit)));
});

final ownNamesProvider = Provider<List<String>>((ref) {
  final products = ref.watch(productsProvider).value ?? const [];
  return _byUse(products.expand((p) => [p.name, ...p.remedyNames]));
});

/// The names of the user's combination products: suggested after single
/// remedies.
final ownCombinationNamesProvider = Provider<Set<String>>((ref) {
  final products = ref.watch(productsProvider).value ?? const [];
  return {
    for (final p in products)
      if (p.kind == ProductKind.combination) p.name,
  };
});

List<String> _byUse(Iterable<String?> values) {
  final counts = <String, int>{};
  for (final value in values) {
    final text = value?.trim();
    if (text == null || text.isEmpty) continue;
    counts[text] = (counts[text] ?? 0) + 1;
  }
  final sorted = counts.keys.toList()
    ..sort((a, b) {
      final byCount = counts[b]!.compareTo(counts[a]!);
      return byCount != 0
          ? byCount
          : a.toLowerCase().compareTo(b.toLowerCase());
    });
  return sorted;
}

// ------------------------------------------------------ inventory view state

/// What the inventory list is showing: search, filters and grouping.
class InventoryViewState {
  const InventoryViewState({
    this.filter = InventoryFilter.empty,
    this.grouped = true,
    this.newestFirst = false,
  });

  final InventoryFilter filter;

  /// The Products view, recently added first rather than A to Z.
  final bool newestFirst;

  /// Shows one card per remedy with its potencies (Remedies), rather than
  /// every product (Products). Remedies is the default.
  final bool grouped;

  InventoryViewState copyWith({
    InventoryFilter? filter,
    bool? grouped,
    bool? newestFirst,
  }) => InventoryViewState(
    filter: filter ?? this.filter,
    grouped: grouped ?? this.grouped,
    newestFirst: newestFirst ?? this.newestFirst,
  );
}

class InventoryViewController extends Notifier<InventoryViewState> {
  static const _groupedKey = 'ui.grouped';
  static const _newestKey = 'ui.newestFirst';

  @override
  InventoryViewState build() {
    _restore();
    return const InventoryViewState();
  }

  /// Grouping and the sort are remembered between launches; filters are
  /// not, so the app always opens on the whole inventory.
  Future<void> _restore() async {
    final repo = ref.read(repositoryProvider);
    final grouped = await repo.setting(_groupedKey);
    final newest = await repo.setting(_newestKey);
    state = state.copyWith(
      grouped: grouped != 'false',
      newestFirst: newest == 'true',
    );
  }

  void setNewestFirst(bool newestFirst) {
    state = state.copyWith(newestFirst: newestFirst);
    ref
        .read(repositoryProvider)
        .setSetting(_newestKey, newestFirst ? 'true' : null);
  }

  void setQuery(String query) =>
      state = state.copyWith(filter: state.filter.copyWith(query: query));

  void setFilter(InventoryFilter filter) => state = state.copyWith(
    filter: filter.copyWith(query: state.filter.query),
  );

  void setGrouped(bool grouped) {
    state = state.copyWith(grouped: grouped);
    ref.read(repositoryProvider).setSetting(_groupedKey, '$grouped');
  }

  void applyFilter(InventoryFilter filter) =>
      state = state.copyWith(filter: filter);

  void clear() => state = state.copyWith(filter: InventoryFilter.empty);
}

/// This install's purchase ID in RevenueCat, for help with a purchase.
/// Null when the store is not set up.
/// The installed version and build, for the foot of Settings. Null where
/// it can't be read (tests).
final appVersionProvider = FutureProvider<String?>((ref) async {
  try {
    return await installedVersion();
  } on Object {
    return null;
  }
});

final customerIdProvider = FutureProvider<String?>(
  (ref) => ref.watch(appServicesProvider).purchases.customerId(),
);

final inventoryViewProvider =
    NotifierProvider<InventoryViewController, InventoryViewState>(
      InventoryViewController.new,
    );

/// The inventory after search and filters: A to Z, or recently added first
/// in the Products view when chosen.
final visibleProductsProvider = Provider<List<Product>>((ref) {
  final products = ref.watch(productsProvider).value ?? const [];
  final view = ref.watch(inventoryViewProvider);
  final visible = applyInventoryFilter(
    products,
    filter: view.filter,
    locations: ref.watch(locationTreeProvider),
  );
  return !view.grouped && view.newestFirst
      ? (visible..sort(byNewest))
      : visible;
});

/// Products a misspelled search finds ("Brionia"), when nothing matches as
/// typed: shown as close matches.
final closeProductsProvider = Provider<List<Product>>((ref) {
  if (ref.watch(visibleProductsProvider).isNotEmpty) return const [];
  return closeInventoryMatches(
    ref.watch(productsProvider).value ?? const [],
    filter: ref.watch(inventoryViewProvider).filter,
    locations: ref.watch(locationTreeProvider),
  );
});

// ------------------------------------------------------------ entry defaults

/// What the last product added had, so the next one starts the same way:
/// entering a shelf of Boiron pellets means choosing Boiron and Pellets once.
class EntryDefaults {
  const EntryDefaults({this.maker, this.form, this.locationId});

  final String? maker;
  final String? form;
  final String? locationId;

  Map<String, Object?> toJson() => {
    'maker': maker,
    'form': form,
    'locationId': locationId,
  };

  static EntryDefaults fromJson(Map<String, Object?> json) => EntryDefaults(
    maker: json['maker'] as String?,
    form: json['form'] as String?,
    locationId: json['locationId'] as String?,
  );
}

const _defaultsKey = entryDefaultsKey;

Future<EntryDefaults> readEntryDefaults(InventoryRepository repo) async {
  final raw = await repo.setting(_defaultsKey);
  if (raw == null) return const EntryDefaults();
  try {
    return EntryDefaults.fromJson((jsonDecode(raw) as Map).cast());
  } on Object {
    return const EntryDefaults();
  }
}

Future<void> saveEntryDefaults(InventoryRepository repo, EntryDefaults d) =>
    repo.setSetting(_defaultsKey, jsonEncode(d.toJson()));

/// The shared inventory this device shows, or null for the user's own.
final membershipProvider = StreamProvider<Membership?>(
  (ref) => ref
      .watch(repositoryProvider)
      .watchSetting(membershipKey)
      .map(Membership.decode),
);

/// True while this device shows a shared inventory as View only: editing
/// is hidden. The repository refuses writes then too.
final viewOnlyProvider = Provider<bool>(
  (ref) => ref.watch(membershipProvider).value?.viewOnly ?? false,
);

/// The owner stopped sharing and this device went back to the user's own
/// inventory; Settings says so until dismissed.
final shareEndedProvider = StreamProvider<bool>(
  (ref) => ref
      .watch(repositoryProvider)
      .watchSetting(shareEndedKey)
      .map((value) => value == 'true'),
);

/// Sharing for this device's inventory, refreshed after each sync and each
/// change on Apple's sharing screen.
final shareStatusProvider = FutureProvider<ShareStatus?>((ref) async {
  final sync = ref.watch(appServicesProvider).sync;
  ref.watch(syncStateProvider);
  final subscription = sync.sharingEvents.listen((event) {
    if (event == SharingEvent.changed) ref.invalidateSelf();
  });
  ref.onDispose(subscription.cancel);
  return sync.shareStatus();
});
