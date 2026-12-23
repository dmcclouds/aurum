import 'protocol.dart';

/// A condition can have a type of it: "Cough › Gagging". Both live in the
/// condition's own text, so a protocol stores nothing new, and a build
/// that knows nothing of types shows "Cough › Gagging" as one heading.
/// Two levels only: a condition, then its type.
const typeMark = '›';

/// What [full] is for: its condition and, after › (or >), its type.
/// "Cough" has none; "Cough ›" has none either.
({String condition, String? type}) splitCondition(String full) {
  final at = full.indexOf(RegExp('[›>]'));
  if (at < 0) return (condition: full.trim(), type: null);
  final condition = full.substring(0, at).trim();
  final type = full.substring(at + 1).trim();
  // "› Gagging" has no condition to be a type of: it stays as written.
  if (condition.isEmpty) return (condition: full.trim(), type: null);
  return (condition: condition, type: type.isEmpty ? null : type);
}

/// "Cough › Gagging", or "Cough" with no [type].
String joinCondition(String condition, String? type) {
  final t = type?.trim() ?? '';
  return t.isEmpty ? condition.trim() : '${condition.trim()} $typeMark $t';
}

/// Whether [full] is [whole], or one of its types when [whole] has none
/// of its own: "Cough › Gagging" is under Cough; Cough is not under
/// "Cough › Gagging". Any case, and > as ›.
bool isUnderCondition(String full, String whole) {
  String key(String s) => tidyCondition(s).toLowerCase();
  final w = key(whole);
  if (w.isEmpty) return key(full).isEmpty;
  if (key(full) == w) return true;
  if (splitCondition(whole).type != null) return false;
  final parts = splitCondition(full);
  return parts.type != null && parts.condition.toLowerCase() == w;
}

/// [full] as Aurum keeps it: "Cough>gagging" becomes "Cough › gagging".
/// Only text being entered or imported is tidied; what is stored is never
/// rewritten.
String tidyCondition(String full) {
  final parts = splitCondition(full);
  return joinCondition(parts.condition, parts.type);
}

/// Why [full] cannot be a condition, or null: a type needs a condition
/// before it, and a type has no type of its own.
String? conditionProblem(String full) {
  final marks = RegExp('[›>]').allMatches(full).length;
  if (marks == 0) return null;
  if (full.substring(0, full.indexOf(RegExp('[›>]'))).trim().isEmpty) {
    return 'Say the condition before $typeMark, e.g. Cough $typeMark Gagging.';
  }
  if (marks > 1) {
    return 'Only one $typeMark: a condition, then its type, e.g. '
        'Cough $typeMark Gagging.';
  }
  return null;
}

String _key(String s) => s.trim().toLowerCase();

/// Whether [full] is [condition] itself or a type of it.
bool isUnder(String full, String condition) =>
    _key(splitCondition(full).condition) == _key(condition);

/// [conditions] with [from], and each type of it, renamed [to]: "Cough ›
/// Dry" becomes "Chest cough › Dry". A name met twice is kept once.
List<String> renameCondition(List<String> conditions, String from, String to) =>
    _once([
      for (final c in conditions)
        if (isUnder(c, from)) joinCondition(to, splitCondition(c).type) else c,
    ]);

/// [conditions] with [from] made a type of [under]: "Colds" becomes
/// "Colds and Flu › Colds". Only a condition with no type of its own can
/// move, as nothing goes deeper than a type.
List<String> moveUnder(List<String> conditions, String from, String under) =>
    _once([
      for (final c in conditions)
        if (_key(c) == _key(from) && splitCondition(c).type == null)
          joinCondition(under, from)
        else
          c,
    ]);

List<String> _once(List<String> names) {
  final seen = <String>{};
  return [
    for (final n in names)
      if (seen.add(_key(n))) n,
  ];
}

/// A protocol under a condition heading, with the type it has there.
typedef ConditionEntry = ({Protocol protocol, String? type});

/// A condition heading on the list: its protocols, those with no type
/// first, then by type A to Z.
class ConditionGroup {
  const ConditionGroup(this.name, this.entries);

  final String name;
  final List<ConditionEntry> entries;

  /// Its types, each once, in the order shown.
  List<String> get types {
    final seen = <String>{};
    return [
      for (final e in entries)
        if (e.type case final type? when seen.add(_key(type))) type,
    ];
  }

  /// Whether any protocol under it has a type: then it cannot move under
  /// another condition.
  bool get hasTypes => entries.any((e) => e.type != null);
}

/// [protocols] under each of their conditions, A to Z; within one, those
/// with no type first, then by type, then by [title].
List<ConditionGroup> groupConditions(
  List<Protocol> protocols,
  String Function(Protocol) title,
) {
  final groups = <String, List<ConditionEntry>>{};
  final shown = <String, String>{};
  for (final protocol in protocols) {
    final conditions = protocol.conditions.isEmpty
        ? const ['Other']
        : protocol.conditions;
    for (final full in conditions) {
      final (:condition, :type) = splitCondition(full);
      final key = _key(condition);
      shown.putIfAbsent(key, () => condition);
      final list = groups.putIfAbsent(key, () => []);
      // One row per protocol and type, though it name both twice.
      if (!list.any(
        (e) =>
            e.protocol.id == protocol.id &&
            _key(e.type ?? '') == _key(type ?? ''),
      )) {
        list.add((protocol: protocol, type: type));
      }
    }
  }
  int byEntry(ConditionEntry a, ConditionEntry b) {
    if ((a.type == null) != (b.type == null)) return a.type == null ? -1 : 1;
    final byType = _key(a.type ?? '').compareTo(_key(b.type ?? ''));
    if (byType != 0) return byType;
    return _key(title(a.protocol)).compareTo(_key(title(b.protocol)));
  }

  final keys = groups.keys.toList()..sort();
  return [
    for (final key in keys)
      ConditionGroup(shown[key]!, groups[key]!..sort(byEntry)),
  ];
}

/// The types already used under [condition], A to Z, each once.
List<String> typesOf(String condition, Iterable<Protocol> protocols) {
  final seen = <String>{};
  final types = [
    for (final p in protocols)
      for (final full in p.conditions)
        if (isUnder(full, condition))
          if (splitCondition(full).type case final type?
              when seen.add(_key(type)))
            type,
  ];
  return types..sort((a, b) => _key(a).compareTo(_key(b)));
}
