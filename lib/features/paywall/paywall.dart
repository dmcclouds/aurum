import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../application/inventory_service.dart';
import '../../application/pro_access.dart';
import '../../domain/product.dart';
import '../../infrastructure/purchases.dart';
import '../common/form_rows.dart';
import '../common/widgets.dart';

enum PaywallResult { unlocked, addAllowedOnly, dismissed }

/// Offers Pro when an addition would pass the free limit. [allowed] is how
/// many of [requested] still fit; when some do (an import or a kit),
/// the user can add just those instead.
Future<PaywallResult> showPaywall(
  BuildContext context, {
  int allowed = 0,
  int requested = 1,
}) async {
  final result = await showSheet<PaywallResult>(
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
          _error = 'No purchase found for this Apple Account.';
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
    // In a shared inventory its owner's Pro decides: buying here would not
    // lift the limit, so it is not offered.
    if (ref.watch(proSourceProvider).value == ProSource.ownerFree) {
      return _OwnersLimit(
        owner: ref.watch(membershipProvider).value?.ownerDisplayName,
        allowed: someFit ? widget.allowed : null,
      );
    }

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
              // A gold star: what Pro adds, not one feature of it.
              Center(
                child: IconTile.gold(
                  context,
                  Icons.star_rounded,
                  size: 56,
                  key: const ValueKey('paywall-icon'),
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
                'Unlimited products, protocols and guides.',
                textAlign: TextAlign.center,
                style: PasTypography.bodyStandard.copyWith(
                  color: colors.conclusionText,
                ),
              ),
              const SizedBox(height: PasSpacing.generous),
              for (final line in const [
                'Add as many products and protocols as you like.',
                'One payment. No subscription.',
                'On all your devices, and shared with Family Sharing.',
                'For everyone you share your inventory with.',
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
              MainButton(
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

/// The limit in a shared inventory whose owner has not unlocked Pro: only
/// they can lift it.
class _OwnersLimit extends StatelessWidget {
  const _OwnersLimit({required this.owner, required this.allowed});

  final String? owner;

  /// How many still fit, when some do.
  final int? allowed;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final allowed = this.allowed;
    return SafeArea(
      child: Padding(
        key: const ValueKey('owners-limit'),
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
            Center(child: IconTile.gold(context, Icons.star_rounded, size: 56)),
            const SizedBox(height: PasSpacing.comfortable),
            Text(
              'Free version',
              textAlign: TextAlign.center,
              style: PasTypography.headline.copyWith(
                color: colors.evidenceText,
              ),
            ),
            const SizedBox(height: PasSpacing.compact),
            Text(
              '${owner == null ? 'This inventory' : "$owner's inventory"} is '
              'at its free limit. When ${owner ?? 'its owner'} unlocks Pro, '
              'everyone sharing it can add more.',
              textAlign: TextAlign.center,
              style: PasTypography.bodyStandard.copyWith(
                color: colors.conclusionText,
              ),
            ),
            const SizedBox(height: PasSpacing.generous),
            if (allowed != null) ...[
              MainButton(
                key: const ValueKey('paywall-partial'),
                onPressed: () =>
                    Navigator.pop(context, PaywallResult.addAllowedOnly),
                child: Text('Add the first $allowed only'),
              ),
              const SizedBox(height: PasSpacing.compact),
            ],
            TextButton(
              key: const ValueKey('owners-limit-ok'),
              onPressed: () => Navigator.pop(context, PaywallResult.dismissed),
              child: Text(allowed == null ? 'OK' : 'Not now'),
            ),
          ],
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
