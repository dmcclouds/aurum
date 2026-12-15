import 'dart:convert';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/inventory_service.dart';
import '../application/sharing.dart';
import '../application/sync_engine.dart';
import '../data/inventory_repository.dart';
import '../domain/barcode_entry.dart';
import '../domain/case_template.dart';
import '../domain/inventory_filter.dart';
import '../domain/location.dart';
import '../domain/potency.dart';
import '../domain/product.dart';
import '../domain/saved_view.dart';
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

/// The current time; overridden in tests.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Whether expiry reminders are on, on this device. Off by default.
final expiryRemindersOnProvider = StreamProvider<bool>(
  (ref) => ref
      .watch(repositoryProvider)
      .watchSetting(AppServices.expiryRemindersKey)
      .map((value) => value == 'true'),
);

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

final productsProvider = StreamProvider<List<Product>>(
  (ref) => ref.watch(repositoryProvider).watchProducts(),
);

final locationsProvider = StreamProvider<List<Location>>(
  (ref) => ref.watch(repositoryProvider).watchLocations(),
);

final barcodesProvider = StreamProvider<List<BarcodeEntry>>(
  (ref) => ref.watch(repositoryProvider).watchBarcodes(),
);

final templatesProvider = StreamProvider<List<CaseTemplate>>(
  (ref) => ref.watch(repositoryProvider).watchTemplates(),
);

final savedViewsProvider = StreamProvider<List<SavedView>>(
  (ref) => ref.watch(repositoryProvider).watchSavedViews(),
);

final locationTreeProvider = Provider<LocationTree>(
  (ref) => LocationTree(ref.watch(locationsProvider).value ?? const []),
);

final isProProvider = StreamProvider<bool>((ref) async* {
  final purchases = ref.watch(appServicesProvider).purchases;
  yield purchases.isPro;
  yield* purchases.proChanges;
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

final ownVendorsProvider = Provider<List<String>>((ref) {
  final products = ref.watch(productsProvider).value ?? const [];
  return _byUse(products.map((p) => p.vendor));
});

final ownTagsProvider = Provider<List<String>>((ref) {
  final products = ref.watch(productsProvider).value ?? const [];
  return _byUse(products.expand((p) => p.tags));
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

/// The potency chips on the add screen: the user's most used first.
final potencyChipsProvider = Provider<List<String>>((ref) {
  final products = ref.watch(productsProvider).value ?? const [];
  return potencyChips(
    _byUse(products.expand((p) => p.potencies.map((x) => x.label))),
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

/// What the inventory list is showing: search, filters, sort and grouping.
class InventoryViewState {
  const InventoryViewState({
    this.filter = InventoryFilter.empty,
    this.sort = InventorySort.name,
    this.grouped = true,
    this.activeViewId,
  });

  final InventoryFilter filter;
  final InventorySort sort;

  /// Shows one card per remedy with its potencies (Remedies), rather than
  /// every product (Products). Remedies is the default.
  final bool grouped;

  /// The saved view currently applied, if the filter still matches it.
  final String? activeViewId;

  InventoryViewState copyWith({
    InventoryFilter? filter,
    InventorySort? sort,
    bool? grouped,
    String? Function()? activeViewId,
  }) => InventoryViewState(
    filter: filter ?? this.filter,
    sort: sort ?? this.sort,
    grouped: grouped ?? this.grouped,
    activeViewId: activeViewId == null ? this.activeViewId : activeViewId(),
  );
}

class InventoryViewController extends Notifier<InventoryViewState> {
  static const _sortKey = 'ui.sort';
  static const _groupedKey = 'ui.grouped';

  @override
  InventoryViewState build() {
    _restore();
    return const InventoryViewState();
  }

  /// Sort and grouping are remembered between launches; filters are not,
  /// so the app always opens on the whole inventory.
  Future<void> _restore() async {
    final repo = ref.read(repositoryProvider);
    final sort = await repo.setting(_sortKey);
    final grouped = await repo.setting(_groupedKey);
    state = state.copyWith(
      sort: InventorySort.values.where((s) => s.name == sort).firstOrNull,
      grouped: grouped != 'false',
    );
  }

  void setQuery(String query) =>
      state = state.copyWith(filter: state.filter.copyWith(query: query));

  void setFilter(InventoryFilter filter) => state = state.copyWith(
    filter: filter.copyWith(query: state.filter.query),
    activeViewId: () => null,
  );

  void setSort(InventorySort sort) {
    state = state.copyWith(sort: sort);
    ref.read(repositoryProvider).setSetting(_sortKey, sort.name);
  }

  void setGrouped(bool grouped) {
    state = state.copyWith(grouped: grouped);
    ref.read(repositoryProvider).setSetting(_groupedKey, '$grouped');
  }

  void applyView(SavedView view) => state = state.copyWith(
    filter: view.filter,
    sort: view.sort,
    activeViewId: () => view.id,
  );

  void applyFilter(InventoryFilter filter) =>
      state = state.copyWith(filter: filter, activeViewId: () => null);

  void clear() => state = state.copyWith(
    filter: InventoryFilter.empty,
    activeViewId: () => null,
  );
}

final inventoryViewProvider =
    NotifierProvider<InventoryViewController, InventoryViewState>(
      InventoryViewController.new,
    );

/// The inventory after search, filters and sort.
final visibleProductsProvider = Provider<List<Product>>((ref) {
  final products = ref.watch(productsProvider).value ?? const [];
  final view = ref.watch(inventoryViewProvider);
  return applyInventoryFilter(
    products,
    filter: view.filter,
    locations: ref.watch(locationTreeProvider),
    now: ref.watch(clockProvider)(),
    sort: view.sort,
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
