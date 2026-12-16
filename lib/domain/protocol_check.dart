import 'package:meta/meta.dart';

import 'potency.dart';
import 'product.dart';
import 'protocol.dart';

/// Whether the user has a protocol's remedy, as its chip shows it.
enum Holding {
  /// At that potency (or any, when the protocol gives none), at least one.
  onHand,

  /// The remedy, but only at other potencies.
  otherPotency,

  /// Not at any potency.
  notOnHand,

  /// Which remedy ("Calc") or which potency ("30C or 200C") is waiting
  /// for the user, so it cannot be checked yet.
  unclear,
}

/// One remedy of a protocol checked against the inventory. Worked out each
/// time, never stored, so a shared protocol checks against the shelf of
/// whoever has it.
@immutable
class RemedyCheck {
  const RemedyCheck(
    this.remedy,
    this.holding, {
    this.held = const [],
    this.products = const [],
  });

  final StepRemedy remedy;
  final Holding holding;

  /// The potencies of the remedy the user has, lowest first: what "You have
  /// 30C" says.
  final List<Potency> held;

  /// The products that satisfy it, when [holding] is [Holding.onHand].
  final List<Product> products;
}

/// Checks [remedy] against [products]. Only single remedies with at least
/// one bottle count: a combination that contains it is a different product.
RemedyCheck checkRemedy(StepRemedy remedy, Iterable<Product> products) {
  final name = remedy.name;
  if (name == null) return RemedyCheck(remedy, Holding.unclear);
  final lower = name.toLowerCase();
  final ofRemedy = [
    for (final product in products)
      if (product.kind == ProductKind.single &&
          !product.isOut &&
          product.name.toLowerCase() == lower)
        product,
  ];
  final held = {for (final product in ofRemedy) ?product.potency}.toList()
    ..sort();
  if (remedy.potencyToConfirm) {
    return RemedyCheck(remedy, Holding.unclear, held: held);
  }
  final wanted = remedy.potency;
  final matching = wanted == null
      ? ofRemedy
      : [
          for (final product in ofRemedy)
            if (product.potency == wanted) product,
        ];
  if (matching.isNotEmpty) {
    return RemedyCheck(remedy, Holding.onHand, held: held, products: matching);
  }
  return RemedyCheck(
    remedy,
    ofRemedy.isEmpty ? Holding.notOnHand : Holding.otherPotency,
    held: held,
  );
}

/// A whole protocol checked: "4 of 6 on hand".
@immutable
class ProtocolCheck {
  const ProtocolCheck(this.remedies);

  /// Each remedy once, in the protocol's order.
  final List<RemedyCheck> remedies;

  int get total => remedies.length;
  int get onHand => count(Holding.onHand);
  bool get allOnHand => remedies.isNotEmpty && onHand == total;

  int count(Holding holding) =>
      remedies.where((check) => check.holding == holding).length;

  /// What the protocol's row says when not everything is on hand: the most
  /// pressing first.
  String get summary {
    if (remedies.isEmpty) return 'No remedies yet';
    if (allOnHand) return 'All on hand';
    final notOnHand = count(Holding.notOnHand);
    final other = count(Holding.otherPotency);
    final unclear = count(Holding.unclear);
    return [
      if (notOnHand > 0) '$notOnHand not on hand',
      if (other > 0) '$other other potency',
      if (unclear > 0) '$unclear to confirm',
    ].join(' · ');
  }
}

ProtocolCheck checkProtocol(Protocol protocol, Iterable<Product> products) {
  final list = products.toList();
  return ProtocolCheck([
    for (final remedy in protocol.remedies) checkRemedy(remedy, list),
  ]);
}
