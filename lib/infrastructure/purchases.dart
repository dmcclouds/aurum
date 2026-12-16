import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

/// The RevenueCat entitlement the one-time unlock grants. Must match the
/// entitlement identifier set up in RevenueCat exactly.
const proEntitlementId = 'aurum_apothecary_pro';

/// The RevenueCat API key, from `env.json` at build time
/// (`--dart-define-from-file=env.json`). Empty in tests and local runs.
const revenueCatIosKey = String.fromEnvironment('REVENUECAT_IOS_API_KEY');

/// The user cancelled the App Store sheet. Not an error worth showing.
class PurchaseCancelled implements Exception {
  const PurchaseCancelled();
}

/// The unlock could not be offered (store unreachable, product not set up).
class PurchaseUnavailable implements Exception {
  const PurchaseUnavailable(this.message);
  final String message;
}

/// The one-time Pro unlock. The rest of the app knows only this interface,
/// never RevenueCat.
abstract interface class PurchaseService {
  /// Whether Pro is unlocked, including through Family Sharing.
  bool get isPro;
  Stream<bool> get proChanges;

  /// The unlock's price as the App Store shows it in the user's currency,
  /// or null if the store cannot be reached. Never hard-coded: the launch
  /// price and the later price are both set in App Store Connect.
  Future<String?> priceLabel();

  /// Throws [PurchaseCancelled] or [PurchaseUnavailable].
  Future<void> buyPro();

  /// Returns whether Pro is unlocked afterwards.
  Future<bool> restore();

  /// This install's customer ID in RevenueCat, for finding a purchase when
  /// helping someone with it. Null when the store is not set up.
  Future<String?> customerId();

  Future<void> dispose();
}

/// RevenueCat-backed unlock. Never lets a missing key or an unreachable
/// store stop the app: it falls back to the last known state, which starts
/// as Free.
class RevenueCatPurchaseService implements PurchaseService {
  RevenueCatPurchaseService._({
    required this._configured,
    required bool cachedPro,
    required this._saveCache,
  }) : _isPro = cachedPro;

  /// Configures RevenueCat and reads the current state. [cachedPro] is the
  /// last state seen, so Pro still works offline.
  static Future<RevenueCatPurchaseService> start({
    required bool cachedPro,
    required Future<void> Function(bool) saveCache,
  }) async {
    var configured = false;
    if (revenueCatIosKey.isNotEmpty) {
      try {
        await Purchases.configure(PurchasesConfiguration(revenueCatIosKey));
        configured = true;
      } on Object {
        configured = false;
      }
    }
    final service = RevenueCatPurchaseService._(
      configured: configured,
      cachedPro: cachedPro,
      saveCache: saveCache,
    );
    if (configured) {
      Purchases.addCustomerInfoUpdateListener(service._onInfo);
      unawaited(service._refresh());
    }
    return service;
  }

  final bool _configured;
  final Future<void> Function(bool) _saveCache;
  final _changes = StreamController<bool>.broadcast();
  bool _isPro;

  @override
  bool get isPro => _isPro;

  @override
  Stream<bool> get proChanges => _changes.stream;

  Future<void> _refresh() async {
    try {
      _onInfo(await Purchases.getCustomerInfo());
    } on Object {
      // Offline: keep the cached state.
    }
  }

  void _onInfo(CustomerInfo info) {
    final pro = info.entitlements.active.containsKey(proEntitlementId);
    if (pro == _isPro) return;
    _isPro = pro;
    unawaited(_saveCache(pro));
    if (!_changes.isClosed) _changes.add(pro);
  }

  @override
  Future<String?> customerId() async {
    if (!_configured) return null;
    try {
      return await Purchases.appUserID;
    } on Object {
      return null;
    }
  }

  Future<Package?> _package() async {
    final offering = (await Purchases.getOfferings()).current;
    if (offering == null) return null;
    return offering.lifetime ?? offering.availablePackages.firstOrNull;
  }

  @override
  Future<String?> priceLabel() async {
    if (!_configured) return null;
    try {
      return (await _package())?.storeProduct.priceString;
    } on Object {
      return null;
    }
  }

  @override
  Future<void> buyPro() async {
    if (!_configured) {
      throw const PurchaseUnavailable('The App Store is not available.');
    }
    final Package? package;
    try {
      package = await _package();
    } on PlatformException catch (error) {
      throw _unavailable(error);
    } on Object {
      throw const PurchaseUnavailable('The App Store could not be reached.');
    }
    if (package == null) {
      throw const PurchaseUnavailable('Aurum Pro is not available right now.');
    }
    try {
      final result = await Purchases.purchase(PurchaseParams.package(package));
      _onInfo(result.customerInfo);
    } on PlatformException catch (error) {
      if (PurchasesErrorHelper.getErrorCode(error) ==
          PurchasesErrorCode.purchaseCancelledError) {
        throw const PurchaseCancelled();
      }
      throw PurchaseUnavailable(
        error.message ?? 'The purchase did not go through.',
      );
    }
  }

  /// Says why the unlock could not be offered. Only a network failure is
  /// "could not be reached": a store or setup problem says so, with
  /// RevenueCat's code, which identifies it for support.
  static PurchaseUnavailable _unavailable(PlatformException error) {
    final code = PurchasesErrorHelper.getErrorCode(error);
    debugPrint('RevenueCat ${code.name}: ${error.message}');
    return PurchaseUnavailable(switch (code) {
      PurchasesErrorCode.networkError ||
      PurchasesErrorCode.offlineConnectionError =>
        'The App Store could not be reached. Check your connection.',
      PurchasesErrorCode.storeProblemError =>
        'The App Store had a problem. Try again later.',
      _ => 'Aurum Pro is not available right now (${code.name}).',
    });
  }

  @override
  Future<bool> restore() async {
    if (!_configured) return _isPro;
    try {
      _onInfo(await Purchases.restorePurchases());
    } on PlatformException catch (error) {
      throw _unavailable(error);
    } on Object {
      throw const PurchaseUnavailable('The App Store could not be reached.');
    }
    return _isPro;
  }

  @override
  Future<void> dispose() async {
    if (_configured) Purchases.removeCustomerInfoUpdateListener(_onInfo);
    await _changes.close();
  }
}
