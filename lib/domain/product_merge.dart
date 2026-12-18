import 'dart:convert';
import 'dart:math' as math;

import 'package:collection/collection.dart';

/// Merges two edits of one product made on different devices (or by two
/// people sharing an inventory) since the version both last had, [base].
///
/// Each field goes to the side that changed it, so a note added on one
/// phone and a count changed on the other both survive. When both changed
/// the same field differently, the newer edit wins it ([localIsNewer]), as
/// whole records did before. Counts are combined: each side's change is
/// added, so one taken on each phone is two fewer, not one.
///
/// Works on the stored JSON, not on [Product], so a field this version does
/// not know (written by a later one) is merged like any other and never
/// dropped. Fields that only make sense together move together: what the
/// product is (kind, name, potency, ingredients) and its size. A To Buy
/// note goes if the product ends up off To Buy, as it would here.
///
/// Returns null when any of the three is not a JSON object, or when the
/// places of one cannot be read: the caller then falls back to the newer
/// edit winning whole, as before.
String? mergeProductPayloads({
  required String base,
  required String local,
  required String remote,
  required bool localIsNewer,
}) {
  final b = _decode(base);
  final l = _decode(local);
  final r = _decode(remote);
  if (b == null || l == null || r == null) return null;
  // The very same record, to the timestamp, is this device's own edit come
  // back (an upload that reached iCloud though its reply was lost), never a
  // second edit: merging it would count its changes twice.
  if (_eq.equals(l, r)) return local;

  final out = <String, Object?>{};
  final keys = [
    ...l.keys,
    ...r.keys.where((k) => !l.containsKey(k)),
    ...b.keys.where((k) => !l.containsKey(k) && !r.containsKey(k)),
  ];
  final done = <String>{};
  for (final key in keys) {
    if (!done.add(key)) continue;
    if (key == 'updatedAt') {
      final newer = _later(l[key], r[key]);
      if (newer != null) out[key] = newer;
      continue;
    }
    if (key == 'places') {
      final places = _mergePlaces(b[key], l[key], r[key]);
      if (places == null) {
        _mergeGroup(out, [key], b, l, r, localIsNewer);
      } else {
        out[key] = places;
      }
      continue;
    }
    final group = _groups.firstWhere(
      (g) => g.contains(key),
      orElse: () => [key],
    );
    done.addAll(group);
    _mergeGroup(out, group, b, l, r, localIsNewer);
  }
  // A note is kept only while on To Buy (see Product.toBuyNote).
  if (out['reorder'] == 'none') out.remove('toBuyNote');
  return jsonEncode(out);
}

/// Fields that change together: a merge takes all of a group from one side.
const _groups = [
  ['kind', 'name', 'potency', 'ingredients'],
  ['sizeAmount', 'sizeUnit'],
];

const _eq = DeepCollectionEquality();

/// Absent and present-but-null are different: a later version may tell
/// them apart.
const _absent = Object();

Object? _get(Map<String, Object?> json, String key) =>
    json.containsKey(key) ? json[key] : _absent;

void _mergeGroup(
  Map<String, Object?> out,
  List<String> keys,
  Map<String, Object?> b,
  Map<String, Object?> l,
  Map<String, Object?> r,
  bool localIsNewer,
) {
  List<Object?> pick(Map<String, Object?> json) => [
    for (final k in keys) _get(json, k),
  ];
  final base = pick(b);
  final local = pick(l);
  final remote = pick(r);
  final List<Object?> chosen;
  if (_eq.equals(local, base)) {
    chosen = remote;
  } else if (_eq.equals(remote, base) || _eq.equals(local, remote)) {
    chosen = local;
  } else {
    chosen = localIsNewer ? local : remote;
  }
  for (final (i, key) in keys.indexed) {
    if (!identical(chosen[i], _absent)) out[key] = chosen[i];
  }
}

/// Where it is and how many, spot by spot (a location, and a slot in a
/// case): each side's change in count is added to the base. A spot that
/// ends at none goes. A slot holds one bottle, so it never ends with more.
/// Local order first, then spots only the other side has.
///
/// Null when any side's places are missing or unreadable (an older record
/// from before places): the field is then merged whole.
List<Object?>? _mergePlaces(Object? base, Object? local, Object? remote) {
  final b = _spots(base);
  final l = _spots(local);
  final r = _spots(remote);
  if (b == null || l == null || r == null) return null;
  if (_eq.equals(local, base)) return remote! as List<Object?>;
  // Both sides the same is still two changes (one taken on each phone),
  // so only an unchanged side is a shortcut.
  if (_eq.equals(remote, base)) {
    return local! as List<Object?>;
  }

  final order = [...l.keys, ...r.keys.where((k) => !l.containsKey(k))];
  return [
    for (final spot in order)
      if (_count(l[spot]) + _count(r[spot]) - _count(b[spot]) case final n
          when n > 0)
        {
          ...(l[spot] ?? r[spot])!,
          'count': spot.$2 == null ? n : math.min(n, 1),
        },
  ];
}

typedef _Spot = (String?, int?);

/// The places as spot → entry, or null if they cannot be read. Two
/// entries for one spot (which the app never writes) are added together.
Map<_Spot, Map<String, Object?>>? _spots(Object? places) {
  if (places is! List) return null;
  final out = <_Spot, Map<String, Object?>>{};
  for (final raw in places) {
    if (raw is! Map) return null;
    final entry = raw.cast<String, Object?>();
    final location = entry['locationId'];
    final slot = entry['slot'];
    final count = entry['count'];
    if (location is! String? || slot is! num? || count is! num?) return null;
    final spot = (location, slot?.toInt());
    final before = out[spot];
    out[spot] = {...entry, 'count': _count(before) + (count?.toInt() ?? 1)};
  }
  return out;
}

int _count(Map<String, Object?>? entry) =>
    entry == null ? 0 : (entry['count'] as num?)?.toInt() ?? 1;

Map<String, Object?>? _decode(String payload) {
  try {
    final json = jsonDecode(payload);
    return json is Map ? json.cast<String, Object?>() : null;
  } on FormatException {
    return null;
  }
}

/// The later of two ISO times, or whichever one there is.
Object? _later(Object? a, Object? b) {
  final ta = a is String ? DateTime.tryParse(a) : null;
  final tb = b is String ? DateTime.tryParse(b) : null;
  if (ta == null) return tb == null ? a : b;
  if (tb == null) return a;
  return tb.isAfter(ta) ? b : a;
}
