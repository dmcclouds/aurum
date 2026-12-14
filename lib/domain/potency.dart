import 'package:meta/meta.dart';

import 'product.dart';

/// The dilution scale a potency is made on.
///
/// Equivalent spellings collapse onto one scale so "6X" and "D6", or "30C"
/// and "30CH", are one potency to every filter, group and count. Korsakovian
/// (K) potencies are made by a different method and stay their own scale.
enum PotencyScale {
  /// Mother tincture (MT, Q, Ø): the undiluted starting preparation.
  motherTincture,

  /// Decimal, 1:10 per step (X or D).
  decimal,

  /// Centesimal, 1:100 per step (C or CH). 1M = 1000C, CM = 100,000C.
  centesimal,

  /// Korsakovian centesimal (K or CK).
  korsakovian,

  /// Fifty-millesimal, 1:50,000 per step (LM or Q).
  fiftyMillesimal,
}

/// A colour group for potency chips, so the ranges a remedy is held in show
/// at a glance. Every potency falls in exactly one: Korsakovian groups with
/// centesimal by its number.
enum PotencyBand {
  /// Ø.
  tincture,

  /// Any X or D: 3X, 6X, 30X.
  decimal,

  /// C or K below 30: 6C, 12C, 18C.
  lowC,

  /// C or K from 30 to 199: 30C, 50C.
  c30,

  /// C or CK from 200 to 999: 200C, 200CK, 500C.
  c200,

  /// 1M and higher: 1M, 10M, CM.
  high,

  /// Any LM (Q).
  lm,
}

/// A homeopathic potency, such as 30C, 6X, 1M or LM1.
///
/// Stored and compared in canonical form; [label] is the one way it is shown,
/// so "200c", "200 C" and "C200" all display, group and filter as "200C".
@immutable
class Potency implements Comparable<Potency> {
  const Potency(this.scale, this.value)
    : assert(value >= 0, 'A potency value cannot be negative');

  /// The undiluted mother tincture.
  static const motherTincture = Potency(PotencyScale.motherTincture, 0);

  final PotencyScale scale;

  /// The step count on [scale]: 30 for 30C, 1000 for 1M, 1 for LM1.
  final int value;

  /// Parses user or label text into a potency, or returns null when the text
  /// is not a recognisable potency.
  ///
  /// Accepts suffix and prefix forms ("30C", "C30"), spaces and case
  /// ("30 ch"), the M shorthands ("1M", "10M", "CM", "MM"), LM and Q
  /// ("LM 1", "Q6"), Korsakovian ("200K", "200CK") and mother tincture
  /// ("MT", "Ø", "Q" on its own).
  static Potency? tryParse(String input) {
    final text = input
        .trim()
        .toUpperCase()
        .replaceAll(RegExp(r'[\s\.]'), '')
        .replaceAll('Ø', 'MT')
        .replaceAll('Θ', 'MT');
    if (text.isEmpty) return null;

    if (text == 'MT' || text == 'Q' || text == 'TM') return motherTincture;

    // Named high centesimals.
    const named = {'CM': 100000, 'MM': 1000000};
    final namedValue = named[text];
    if (namedValue != null) return Potency(PotencyScale.centesimal, namedValue);

    final suffix = RegExp(r'^(\d{1,7})(X|DH|D|CH|C|CK|K|M|LM|Q)$');
    final prefix = RegExp(r'^(X|DH|D|CH|C|CK|K|LM|Q)(\d{1,7})$');

    String? unit;
    int? number;
    final suffixMatch = suffix.firstMatch(text);
    if (suffixMatch != null) {
      number = int.parse(suffixMatch.group(1)!);
      unit = suffixMatch.group(2);
    } else {
      final prefixMatch = prefix.firstMatch(text);
      if (prefixMatch != null) {
        unit = prefixMatch.group(1);
        number = int.parse(prefixMatch.group(2)!);
      }
    }
    if (unit == null || number == null || number == 0) return null;

    return switch (unit) {
      'X' || 'D' || 'DH' => Potency(PotencyScale.decimal, number),
      'C' || 'CH' => Potency(PotencyScale.centesimal, number),
      'M' => Potency(PotencyScale.centesimal, number * 1000),
      'K' || 'CK' => Potency(PotencyScale.korsakovian, number),
      'LM' || 'Q' => Potency(PotencyScale.fiftyMillesimal, number),
      _ => null,
    };
  }

  /// The one display form: 6X, 30C, 200C, 1M, 10M, CM, MM, 200CK, LM1, MT.
  /// Korsakovian shows as CK, as Boiron prints it; 200K is read the same.
  String get label => switch (scale) {
    PotencyScale.motherTincture => 'MT',
    PotencyScale.decimal => '${value}X',
    PotencyScale.centesimal => _centesimalLabel(value),
    PotencyScale.korsakovian => '${value}CK',
    PotencyScale.fiftyMillesimal => 'LM$value',
  };

  static String _centesimalLabel(int value) {
    if (value == 100000) return 'CM';
    if (value == 1000000) return 'MM';
    if (value >= 1000 && value % 1000 == 0) return '${value ~/ 1000}M';
    return '${value}C';
  }

  /// Approximate dilution as a power of ten, so potencies on different
  /// scales can be compared for "at least 200C"-style range filters.
  ///
  /// Decimal steps dilute 10x, centesimal and Korsakovian 100x, LM about
  /// 50,000x (10^4.7). A comparison aid only, never shown to the user.
  double get dilutionExponent => switch (scale) {
    PotencyScale.motherTincture => 0,
    PotencyScale.decimal => value.toDouble(),
    PotencyScale.centesimal => value * 2.0,
    PotencyScale.korsakovian => value * 2.0,
    PotencyScale.fiftyMillesimal => value * 4.7,
  };

  /// Several potencies written together, as labels list one remedy at
  /// more than one: "4X, 10X, 30X", "4X 10X", "6C/30C". Empty text gives an
  /// empty list; null when any part is not a potency.
  static List<Potency>? tryParseList(String input) {
    final result = <Potency>[];
    for (final part in input.split(RegExp('[,;/]'))) {
      if (part.trim().isEmpty) continue;
      final whole = tryParse(part);
      if (whole != null) {
        result.add(whole);
        continue;
      }
      for (final word in part.trim().split(RegExp(r'\s+'))) {
        final potency = tryParse(word);
        if (potency == null) return null;
        result.add(potency);
      }
    }
    return result;
  }

  /// Which colour group this potency's chip takes.
  PotencyBand get band => switch (scale) {
    PotencyScale.motherTincture => PotencyBand.tincture,
    PotencyScale.decimal => PotencyBand.decimal,
    PotencyScale.fiftyMillesimal => PotencyBand.lm,
    PotencyScale.centesimal || PotencyScale.korsakovian => switch (value) {
      < 30 => PotencyBand.lowC,
      < 200 => PotencyBand.c30,
      < 1000 => PotencyBand.c200,
      _ => PotencyBand.high,
    },
  };

  /// Display order within one remedy: mother tincture, then X, C, K, LM,
  /// each ascending.
  @override
  int compareTo(Potency other) {
    final byScale = scale.index.compareTo(other.scale.index);
    return byScale != 0 ? byScale : value.compareTo(other.value);
  }

  @override
  bool operator ==(Object other) =>
      other is Potency && other.scale == scale && other.value == value;

  @override
  int get hashCode => Object.hash(scale, value);

  @override
  String toString() => label;
}

/// Potency chips under the field before the user has any of their own:
/// the most kept. Their own most used replace these as they add.
const potencySuggestions = <String>['6X', '6C', '12C', '30C', '200C', '1M'];

/// How many potency chips the add screen shows.
const potencyChipCount = 6;

/// The potency chips to show: the user's most used, then the defaults,
/// lowest first.
List<String> potencyChips(List<String> byUse) {
  final chips = quickChoices(
    potencySuggestions,
    byUse,
    count: potencyChipCount,
  ).map(Potency.tryParse).nonNulls.toList()..sort();
  return [for (final potency in chips) potency.label];
}
