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

/// Checks [remedy] against [products]. Single remedies with at least one
/// bottle count; a combination that merely contains it is a different
/// product. A protocol may also name a product by itself, with no potency:
/// a combination by its brand ("Arnicare") or anything else ("Vitamin D3"),
/// and then that product counts too.
/// Forms put on the skin, not taken: one does not stand in for another,
/// nor for pellets, tablets or liquid, which stand in for each other.
const topicalForms = {'cream', 'gel', 'ointment', 'lotion', 'oil', 'spray'};

bool isTopicalForm(String? form) =>
    form != null && topicalForms.contains(form.trim().toLowerCase());

/// Whether [product]'s form will do for [remedy]: a topical the protocol
/// asks for only in that form; otherwise any form that is not a topical.
bool formWillDo(StepRemedy remedy, Product product) {
  if (isTopicalForm(remedy.form)) {
    return product.form?.trim().toLowerCase() ==
        remedy.form!.trim().toLowerCase();
  }
  return !isTopicalForm(product.form);
}

RemedyCheck checkRemedy(StepRemedy remedy, Iterable<Product> products) {
  final name = remedy.name;
  if (name == null) return RemedyCheck(remedy, Holding.unclear);
  final lower = name.toLowerCase();
  final ofRemedy = [
    for (final product in products)
      if (product.kind == ProductKind.single &&
          !product.isOut &&
          product.name.toLowerCase() == lower &&
          formWillDo(remedy, product))
        product,
  ];
  final held = {for (final product in ofRemedy) ?product.potency}.toList()
    ..sort();
  if (remedy.potency == null &&
      !remedy.potencyToConfirm &&
      !remedy.eitherPotency) {
    final named = [
      for (final product in products)
        if (product.kind != ProductKind.single &&
            !product.isOut &&
            product.name.toLowerCase() == lower)
          product,
    ];
    if (named.isNotEmpty) {
      return RemedyCheck(
        remedy,
        Holding.onHand,
        held: held,
        products: [...ofRemedy, ...named],
      );
    }
  }
  if (remedy.potencyToConfirm) {
    return RemedyCheck(remedy, Holding.unclear, held: held);
  }
  // Any of "30C or 200C" will do.
  final wanted = remedy.eitherPotency
      ? remedy.potencyChoices
      : [?remedy.potency];
  final matching = wanted.isEmpty
      ? ofRemedy
      : [
          for (final product in ofRemedy)
            if (wanted.contains(product.potency)) product,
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

  /// What the protocol's row says: how many of the remedies it lists you
  /// have. Not every remedy a protocol mentions is needed ("Belladonna,
  /// SOS if pain"), so it counts, and never says what is missing.
  String get summary {
    if (remedies.isEmpty) return 'No remedies yet';
    return allOnHand ? 'All $total on hand' : '$onHand of $total on hand';
  }

  /// "1 to confirm" when a name or potency waits for the user; else null.
  String? get toConfirm {
    final unclear = count(Holding.unclear);
    return unclear == 0 ? null : '$unclear to confirm';
  }

  /// The summary card's heading: "3 of 4 remedies on hand".
  String get heading {
    final noun = total == 1 ? 'remedy' : 'remedies';
    return allOnHand
        ? 'All $total $noun on hand'
        : '$onHand of $total $noun on hand';
  }
}

ProtocolCheck checkProtocol(Protocol protocol, Iterable<Product> products) {
  final list = products.toList();
  final byKey = {
    for (final remedy in protocol.remedies)
      remedy.key: checkRemedy(remedy, list),
  };
  return ProtocolCheck(byKey.values.toList());
}

/// A protocol that lists a product's remedy: at the product's potency, or
/// with no potency given ([anyPotency]), which the product satisfies too.
typedef ProtocolUse = ({Protocol protocol, bool anyPotency});

/// The protocols that list [product]'s remedy and potency, a pair: the same
/// remedy at another potency does not count, nor a name still to confirm,
/// nor a form it cannot stand in for (a cream for pellets, or the reverse).
/// Only a single remedy is in protocols; a combination is not.
List<ProtocolUse> protocolsUsing(
  Product product,
  Iterable<Protocol> protocols,
) {
  if (product.kind != ProductKind.single) return const [];
  final name = product.name.toLowerCase();
  final result = <ProtocolUse>[];
  for (final protocol in protocols) {
    bool? any;
    for (final remedy in protocol.remedies) {
      if (remedy.name?.toLowerCase() != name ||
          remedy.potencyToConfirm ||
          !formWillDo(remedy, product)) {
        continue;
      }
      if (remedy.eitherPotency) {
        if (remedy.potencyChoices.contains(product.potency)) any = false;
      } else if (remedy.potency == null) {
        any ??= true;
      } else if (remedy.potency == product.potency) {
        any = false;
      }
    }
    if (any != null) result.add((protocol: protocol, anyPotency: any));
  }
  return result..sort(
    (a, b) => a.protocol.condition.toLowerCase().compareTo(
      b.protocol.condition.toLowerCase(),
    ),
  );
}

/// A protocol that lists a remedy, at any potency: [potencies] as the
/// protocol gives them ("200C", "30C or 200C", "Any potency"), each once.
typedef RemedyUse = ({Protocol protocol, String potencies});

/// Every protocol that lists the single remedy [name], whatever the
/// potency, sorted by condition. A name still to confirm does not count.
List<RemedyUse> protocolsWithRemedy(String name, Iterable<Protocol> protocols) {
  final key = name.toLowerCase();
  final result = <RemedyUse>[];
  for (final protocol in protocols) {
    final shown = <String>[];
    for (final remedy in protocol.remedies) {
      if (remedy.name?.toLowerCase() != key) continue;
      final String label;
      if (remedy.eitherPotency) {
        label = remedy.potencyChoices.map((p) => p.label).join(' or ');
      } else if (remedy.potencyToConfirm) {
        label = remedy.potencyChoices.map((p) => p.label).join(' / ');
      } else {
        label = remedy.potency?.label ?? 'Any potency';
      }
      if (!shown.contains(label)) shown.add(label);
    }
    if (shown.isNotEmpty) {
      result.add((protocol: protocol, potencies: shown.join(', ')));
    }
  }
  return result..sort(
    (a, b) => a.protocol.condition.toLowerCase().compareTo(
      b.protocol.condition.toLowerCase(),
    ),
  );
}
