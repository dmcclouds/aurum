import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../application/inventory_service.dart';
import '../../domain/free_limit.dart';
import '../../domain/product.dart';
import '../../infrastructure/purchases.dart';

enum PaywallResult { unlocked, addAllowedOnly, dismissed }

/// Offers Pro when an addition would pass the free limit. [allowed] is how
/// many of [requested] still fit; when some do (an import or a template),
/// the user can add just those instead.
Future<PaywallResult> showPaywall(
  BuildContext context, {
  int allowed = 0,
  int requested = 1,
}) async {
  final result = await showPasModalSheet<PaywallResult>(
    context: context,
    isScrollControlled: true,
    builder: (context) => PaywallSheet(allowed: allowed, requested: requested),
  );
  return result ?? PaywallResult.dismissed;
}

class PaywallSheet extends ConsumerStatefulWidget {
  const PaywallSheet({this.allowed = 0, this.requested = 1, super.key});

  final int allowed;
  final int requested;

  @override
  ConsumerState<PaywallSheet> createState() => _PaywallSheetState();
}

class _PaywallSheetState extends ConsumerState<PaywallSheet> {
  String? _price;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    ref.read(appServicesProvider).purchases.priceLabel().then((price) {
      if (mounted) setState(() => _price = price);
    });
  }

  Future<void> _buy() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(appServicesProvider).purchases.buyPro();
      if (mounted) Navigator.pop(context, PaywallResult.unlocked);
    } on PurchaseCancelled {
      if (mounted) setState(() => _busy = false);
    } on PurchaseUnavailable catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error.message;
        });
      }
    }
  }

  Future<void> _restore() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final pro = await ref.read(appServicesProvider).purchases.restore();
      if (!mounted) return;
      if (pro) {
        Navigator.pop(context, PaywallResult.unlocked);
      } else {
        setState(() {
          _busy = false;
          _error = 'No earlier purchase was found for this Apple Account.';
        });
      }
    } on PurchaseUnavailable catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final aurum = context.aurum;
    final someFit = widget.allowed > 0 && widget.allowed < widget.requested;

    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            PasSpacing.page,
            PasSpacing.compact,
            PasSpacing.page,
            PasSpacing.page,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: colors.systemTint,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.inventory_2_outlined,
                    color: colors.primaryAction,
                    size: 28,
                  ),
                ),
              ),
              const SizedBox(height: PasSpacing.comfortable),
              Text(
                'Aurum Pro',
                textAlign: TextAlign.center,
                style: PasTypography.headline.copyWith(
                  color: colors.evidenceText,
                ),
              ),
              const SizedBox(height: PasSpacing.compact),
              Text(
                'The free version holds $freeProductLimit products. '
                'Pro holds as many as you have.',
                textAlign: TextAlign.center,
                style: PasTypography.bodyStandard.copyWith(
                  color: colors.conclusionText,
                ),
              ),
              const SizedBox(height: PasSpacing.generous),
              for (final line in const [
                'One payment. No subscription.',
                'On all your devices, and shared with Family Sharing.',
                'Everything you have now stays yours to view and edit.',
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: PasSpacing.compact),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.check, size: 20, color: aurum.full),
                      const SizedBox(width: PasSpacing.compact),
                      Expanded(
                        child: Text(
                          line,
                          style: PasTypography.bodyStandard.copyWith(
                            color: colors.evidenceText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: PasSpacing.comfortable),
              PasButton(
                key: const ValueKey('paywall-buy'),
                onPressed: _busy ? null : _buy,
                child: _busy
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator.adaptive(),
                      )
                    : Text(
                        _price == null
                            ? 'Unlock Pro'
                            : 'Unlock Pro for $_price',
                      ),
              ),
              if (_error != null) ...[
                const SizedBox(height: PasSpacing.compact),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: PasTypography.bodySmall.copyWith(color: colors.error),
                ),
              ],
              const SizedBox(height: PasSpacing.compact),
              if (someFit)
                TextButton(
                  key: const ValueKey('paywall-partial'),
                  onPressed: _busy
                      ? null
                      : () => Navigator.pop(
                          context,
                          PaywallResult.addAllowedOnly,
                        ),
                  child: Text('Add the first ${widget.allowed} only'),
                ),
              TextButton(
                onPressed: _busy ? null : _restore,
                child: const Text('Restore purchase'),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => Navigator.pop(context, PaywallResult.dismissed),
                child: const Text('Not now'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Runs [add] and, if the free limit stops it, offers Pro, then adds
/// everything (unlocked) or the part that fits. Returns the products added,
/// or null when nothing was.
Future<List<Product>?> addWithPaywall(
  BuildContext context,
  Future<AddOutcome> Function({bool partial}) add,
) async {
  final outcome = await add();
  final LimitReached limit;
  switch (outcome) {
    case Added(:final products):
      return products;
    case LimitReached():
      limit = outcome;
  }
  if (!context.mounted) return null;
  final choice = await showPaywall(
    context,
    allowed: limit.allowed,
    requested: limit.requested,
  );
  final retry = switch (choice) {
    PaywallResult.unlocked => await add(),
    PaywallResult.addAllowedOnly => await add(partial: true),
    PaywallResult.dismissed => null,
  };
  if (retry case Added(:final products)) return products;
  return null;
}
