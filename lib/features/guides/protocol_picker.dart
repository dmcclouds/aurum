import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/theme.dart';
import '../../domain/condition_type.dart';
import '../../domain/guide.dart';
import '../../domain/protocol.dart';
import '../common/widgets.dart';
import '../protocols/protocol_preview_card.dart';
import '../protocols/protocols_screen.dart';

/// What a guide ending opens: conditions whole, and protocols one by one.
typedef ProtocolChoice = ({List<String> conditions, List<String> protocolIds});

/// Asks which protocols an ending opens, from every condition: tick a
/// condition for all of its protocols (and any added later), or single
/// protocols. Null when cancelled.
Future<ProtocolChoice?> pickProtocols(
  BuildContext context, {
  required List<Protocol> protocols,
  List<String> conditions = const [],
  List<String> protocolIds = const [],
}) => Navigator.of(context).push<ProtocolChoice>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => ProtocolPickerScreen(
      protocols: protocols,
      conditions: conditions,
      protocolIds: protocolIds,
    ),
  ),
);

/// The ending with [choice] applied.
GuideEnding withProtocols(GuideEnding e, ProtocolChoice choice) => e.copyWith(
  conditions: choice.conditions,
  protocolIds: choice.protocolIds,
  groups: const [],
);

String _key(String condition) => condition.trim().toLowerCase();

class ProtocolPickerScreen extends StatefulWidget {
  const ProtocolPickerScreen({
    required this.protocols,
    this.conditions = const [],
    this.protocolIds = const [],
    super.key,
  });

  final List<Protocol> protocols;
  final List<String> conditions;
  final List<String> protocolIds;

  @override
  State<ProtocolPickerScreen> createState() => _ProtocolPickerScreenState();
}

class _ProtocolPickerScreenState extends State<ProtocolPickerScreen> {
  /// Conditions ticked whole, by key, with how they are written. A
  /// condition ticked whole opens its types too.
  late final Map<String, String> _whole = {
    for (final c in widget.conditions) _key(c): c,
  };
  late final Set<String> _ids = {...widget.protocolIds};

  /// Conditions open, by the key of the condition (not its types).
  late final Set<String> _open = {};
  final _search = TextEditingController();

  /// Each condition or type, by key: how it is written, and its
  /// protocols. A protocol with none is under ''.
  late Map<String, (String, List<Protocol>)> _byCondition;

  /// Each condition, by key: how it is written, and the keys under it,
  /// its own (when it has protocols of its own) first, then its types A
  /// to Z.
  late Map<String, (String, List<String>)> _tops;

  @override
  void initState() {
    super.initState();
    _group();
    for (final top in _tops.keys) {
      if (_topState(top) != _Tick.off) _open.add(top);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static String _topOf(String full) =>
      full.isEmpty ? '' : splitCondition(full).condition;

  void _group() {
    final by = <String, (String, List<Protocol>)>{
      for (final e in _whole.entries) e.key: (e.value, <Protocol>[]),
    };
    for (final p in widget.protocols) {
      final conditions = p.conditions.isEmpty ? [''] : p.conditions;
      for (final c in conditions) {
        (by[_key(c)] ??= (c, <Protocol>[])).$2.add(p);
      }
    }
    _byCondition = by;
    final tops = <String, (String, List<String>)>{};
    for (final key in by.keys.toList()..sort()) {
      final name = by[key]!.$1;
      final top = _topOf(name);
      final entry = tops.putIfAbsent(_key(top), () => (top, <String>[]));
      // Its own protocols before its types.
      key == _key(top) ? entry.$2.insert(0, key) : entry.$2.add(key);
    }
    _tops = tops;
  }

  /// The key of the condition ticked whole that opens [key]: itself, or
  /// the condition it is a type of. Null when none does.
  String? _covering(String key) {
    if (_whole.containsKey(key)) return key;
    final top = _key(_topOf(_byCondition[key]?.$1 ?? key));
    return top != key && _whole.containsKey(top) ? top : null;
  }

  bool _on(Protocol p) =>
      _ids.contains(p.id) ||
      p.conditions.any((c) => _covering(_key(c)) != null);

  List<Protocol> _under(String top) => [
    for (final key in _tops[top]!.$2) ..._byCondition[key]!.$2,
  ];

  _Tick _state(String key) {
    if (_covering(key) != null) return _Tick.on;
    return _byCondition[key]!.$2.any(_on) ? _Tick.some : _Tick.off;
  }

  _Tick _topState(String top) {
    if (_whole.containsKey(top)) return _Tick.on;
    return _under(top).any(_on) ? _Tick.some : _Tick.off;
  }

  /// [top] ticked whole no more: what it opened stays chosen, but for
  /// [except] (a type, or a protocol's id).
  void _breakUp(String top, {String? exceptKey, String? exceptId}) {
    _whole.remove(top);
    for (final key in _tops[top]!.$2) {
      if (key == exceptKey) continue;
      if (key == top) {
        // Its own protocols, one by one: ticking it whole would open its
        // types again.
        _ids.addAll([
          for (final p in _byCondition[key]!.$2)
            if (p.id != exceptId) p.id,
        ]);
      } else {
        _whole[key] = _byCondition[key]!.$1;
      }
    }
  }

  void _tickTop(String top) {
    final (name, keys) = _tops[top]!;
    final protocols = _under(top);
    setState(() {
      if (_whole.containsKey(top)) {
        _whole.remove(top);
        keys.forEach(_whole.remove);
        _ids.removeAll(protocols.map((p) => p.id));
      } else if (top.isEmpty) {
        // No condition to open whole: each of them instead.
        final all = protocols.every(_on);
        all
            ? _ids.removeAll(protocols.map((p) => p.id))
            : _ids.addAll(protocols.map((p) => p.id));
      } else {
        keys.forEach(_whole.remove);
        _whole[top] = name;
        _open.add(top);
      }
    });
  }

  void _tickType(String key) {
    final (name, protocols) = _byCondition[key]!;
    final top = _key(_topOf(name));
    setState(() {
      if (_covering(key) == top && top != key) {
        _breakUp(top, exceptKey: key);
        _ids.removeAll(protocols.map((p) => p.id));
      } else if (_whole.containsKey(key)) {
        _whole.remove(key);
        _ids.removeAll(protocols.map((p) => p.id));
      } else {
        _whole[key] = name;
      }
    });
  }

  void _tickProtocol(Protocol p) {
    setState(() {
      if (!_on(p)) {
        _ids.add(p.id);
        return;
      }
      _ids.remove(p.id);
      // Opened by a whole condition: the rest of it stays chosen.
      for (final c in p.conditions) {
        final key = _key(c);
        final by = _covering(key);
        if (by == null) continue;
        if (by == key && _tops.containsKey(key)) {
          _breakUp(key, exceptId: p.id);
        } else if (by == key) {
          _whole.remove(key);
        } else {
          _breakUp(by, exceptKey: key);
        }
        for (final other in _byCondition[key]!.$2) {
          if (other.id != p.id) _ids.add(other.id);
        }
      }
    });
  }

  Future<void> _addCondition() async {
    final typed = await askText(
      context,
      title: 'Another condition',
      hint: 'e.g. Chest cold',
      action: 'Add',
    );
    final name = typed?.trim() ?? '';
    if (name.isEmpty || !mounted) return;
    setState(() {
      _whole[_key(name)] = _byCondition[_key(name)]?.$1 ?? name;
      _group();
      _open.add(_key(_topOf(name)));
    });
  }

  int get _chosen => widget.protocols.where(_on).length;

  int get _conditionsUsed =>
      _tops.keys.where((k) => _topState(k) != _Tick.off).length;

  void _done() {
    final whole = _whole.values.toList();
    Navigator.pop<ProtocolChoice>(context, (
      conditions: whole,
      // Each one once, and not one a whole condition already opens.
      protocolIds: [
        for (final p in widget.protocols)
          if (_ids.contains(p.id) &&
              !p.conditions.any((c) => _covering(_key(c)) != null))
            p.id,
      ],
    ));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final query = _search.text.trim().toLowerCase();
    final tops = _tops.keys.toList()..sort();
    final any = _whole.isNotEmpty || _chosen > 0;
    return Scaffold(
      appBar: AppBar(
        leadingWidth: 90,
        leading: TextButton(
          key: const ValueKey('picker-cancel'),
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        title: const Text('Protocols'),
        actions: [
          TextButton(
            key: const ValueKey('picker-done'),
            onPressed: any ? _done : null,
            child: const Text(
              'Done',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: PasSpacing.comfortable),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                PasSpacing.page,
                PasSpacing.compact,
                PasSpacing.page,
                0,
              ),
              child: CupertinoSearchTextField(
                key: const ValueKey('picker-search'),
                controller: _search,
                placeholder: 'Search conditions, protocols',
                onChanged: (_) => setState(() {}),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                PasSpacing.page,
                PasSpacing.standard,
                PasSpacing.page,
                PasSpacing.compact,
              ),
              child: Text(
                !any
                    ? 'Tick a condition for all of its protocols, its types '
                          'too, or tap single ones.'
                    : '$_chosen chosen, from $_conditionsUsed '
                          '${_conditionsUsed == 1 ? 'condition' : 'conditions'}',
                key: const ValueKey('picker-count'),
                style: PasTypography.bodySmall.copyWith(
                  color: colors.conclusionText,
                ),
              ),
            ),
            for (final top in tops) ?_section(top, query),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                PasSpacing.page,
                PasSpacing.compact,
                PasSpacing.page,
                0,
              ),
              child: TextButton.icon(
                key: const ValueKey('condition-other'),
                onPressed: _addCondition,
                icon: const Icon(Icons.add),
                label: const Text('Another condition'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _countOf(
    _Tick state,
    List<Protocol> protocols, {
    required bool whole,
  }) {
    final picked = protocols.where(_on).length;
    return switch (state) {
      _Tick.on when whole => 'All · new ones too',
      _Tick.some || _Tick.on => '$picked of ${protocols.length}',
      _Tick.off =>
        protocols.length == 1 ? '1 protocol' : '${protocols.length} protocols',
    };
  }

  /// A condition's card: its tick and name, then (open, or searched for)
  /// its own protocols and each type with its tick and protocols. Closed,
  /// its types show on one line under its name. Null when the search
  /// matches none of it.
  Widget? _section(String top, String query) {
    final (name, keys) = _tops[top]!;
    final all = _under(top);
    final named = query.isEmpty || name.toLowerCase().contains(query);
    bool matches(Protocol p) =>
        named || protocolTitle(p).toLowerCase().contains(query);
    // What shows under each key while searching: a type named in the
    // search shows all of its protocols.
    List<Protocol> shownIn(String key) {
      final (written, protocols) = _byCondition[key]!;
      if (query.isEmpty || written.toLowerCase().contains(query)) {
        return protocols;
      }
      return [
        for (final p in protocols)
          if (matches(p)) p,
      ];
    }

    final shown = {for (final key in keys) key: shownIn(key)};
    if (shown.values.every((list) => list.isEmpty) &&
        !named &&
        !keys.any((k) => _byCondition[k]!.$1.toLowerCase().contains(query))) {
      return null;
    }
    final open = query.isNotEmpty || _open.contains(top);
    final state = _topState(top);
    final colors = context.pasColors;
    final aurum = context.aurum;
    final label = top.isEmpty ? 'No condition' : name;
    final types = [
      for (final key in keys)
        if (key != top) splitCondition(_byCondition[key]!.$1).type!,
    ];
    final hasAny = all.isNotEmpty || types.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PasSpacing.page,
        PasSpacing.compact,
        PasSpacing.page,
        0,
      ),
      child: Material(
        key: ValueKey('picker-condition-$label'),
        color: colors.primarySurface,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Ink(
              color: aurum.protocolsTint,
              child: Row(
                children: [
                  _TickButton(
                    key: ValueKey('picker-tick-$label'),
                    state: state,
                    label: top.isEmpty
                        ? 'All with no condition'
                        : 'All protocols for $label',
                    onTap: () => _tickTop(top),
                  ),
                  Expanded(
                    child: InkWell(
                      key: ValueKey('picker-open-$label'),
                      onTap: !hasAny
                          ? null
                          : () => setState(
                              () => open && query.isEmpty
                                  ? _open.remove(top)
                                  : _open.add(top),
                            ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(0, 8, 12, 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      label,
                                      style: PasTypography.bodyLarge.copyWith(
                                        color: aurum.protocols,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    // Closed, its types, as on the list.
                                    if (!open && types.isNotEmpty)
                                      TypesPreview(
                                        types,
                                        key: ValueKey('picker-types-$label'),
                                        style: PasTypography.caption.copyWith(
                                          color: aurum.protocols,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: PasSpacing.compact),
                              Text(
                                _countOf(state, all, whole: top.isNotEmpty),
                                style: PasTypography.caption.copyWith(
                                  color: aurum.protocols,
                                ),
                              ),
                              if (hasAny)
                                Icon(
                                  open ? Icons.expand_less : Icons.expand_more,
                                  size: 20,
                                  color: aurum.protocols,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (open)
              for (final key in keys) ...[
                if (key != top &&
                    (shown[key]!.isNotEmpty ||
                        _byCondition[key]!.$1.toLowerCase().contains(query)))
                  ..._typeRow(key),
                for (final p in shown[key]!)
                  ..._protocolRow(p, indent: key != top),
              ],
          ],
        ),
      ),
    );
  }

  /// A type inside its condition's card: its own tick, its name and count.
  List<Widget> _typeRow(String key) {
    final (written, protocols) = _byCondition[key]!;
    final type = splitCondition(written).type!;
    final state = _state(key);
    final colors = context.pasColors;
    return [
      Divider(height: 1, color: colors.divider),
      Row(
        children: [
          _TickButton(
            key: ValueKey('picker-tick-$written'),
            state: state,
            label: 'All protocols for $written',
            onTap: () => _tickType(key),
          ),
          Expanded(
            child: Text(
              type,
              style: PasTypography.bodyStandard.copyWith(
                color: colors.evidenceText,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Text(
              _countOf(state, protocols, whole: _whole.containsKey(key)),
              style: PasTypography.caption.copyWith(
                color: colors.conclusionText,
              ),
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _protocolRow(Protocol p, {required bool indent}) {
    final colors = context.pasColors;
    return [
      Divider(height: 1, indent: indent ? 48 : 0, color: colors.divider),
      InkWell(
        key: ValueKey('picker-protocol-${p.id}'),
        onTap: () => _tickProtocol(p),
        child: Padding(
          padding: EdgeInsets.fromLTRB(indent ? 48 : 12, 10, 14, 10),
          child: Row(
            children: [
              _TickMark(state: _on(p) ? _Tick.on : _Tick.off),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      protocolTitle(p),
                      style: PasTypography.bodyStandard.copyWith(
                        color: colors.evidenceText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    // Lines, as on the list; remedies are not counted.
                    if (p.lines.length > 1)
                      Text(
                        '${p.lines.length} lines',
                        style: PasTypography.caption.copyWith(
                          color: colors.conclusionText,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ];
  }
}

enum _Tick { on, some, off }

class _TickButton extends StatelessWidget {
  const _TickButton({
    required this.state,
    required this.label,
    required this.onTap,
    super.key,
  });

  final _Tick state;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    checked: state == _Tick.on,
    mixed: state == _Tick.some,
    button: true,
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      child: SizedBox(
        width: 48,
        height: 48,
        child: Center(child: _TickMark(state: state)),
      ),
    ),
  );
}

/// A round tick, as iOS marks a chosen row: filled with ✓ (on), with –
/// (some), or an empty ring.
class _TickMark extends StatelessWidget {
  const _TickMark({required this.state});

  final _Tick state;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final filled = state != _Tick.off;
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: filled ? colors.primaryAction : null,
        border: filled
            ? null
            : Border.all(color: colors.conclusionText, width: 1.5),
      ),
      child: filled
          ? Icon(
              state == _Tick.on ? Icons.check : Icons.remove,
              size: 16,
              color: context.aurum.onAccent,
            )
          : null,
    );
  }
}

/// The protocols an ending opens, as cards under their conditions (a
/// heading each when there is more than one).
class EndingProtocolCards extends StatelessWidget {
  const EndingProtocolCards({
    required this.ending,
    required this.protocols,
    required this.keyPrefix,
    this.onOpen,
    super.key,
  });

  final GuideEnding ending;
  final List<Protocol> protocols;

  /// Each card is keyed with [keyPrefix], a dash and the protocol's id.
  final String keyPrefix;

  /// Opens a protocol; none in the editor, where the cards only show.
  final void Function(Protocol)? onOpen;

  @override
  Widget build(BuildContext context) {
    final sections = endingSections(ending, protocols);
    final colors = context.pasColors;
    final headed = sections.length > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (condition, list) in sections) ...[
          if (headed)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                PasSpacing.page,
                PasSpacing.comfortable,
                PasSpacing.page,
                0,
              ),
              child: Text(
                condition.isEmpty ? 'No condition' : condition,
                key: ValueKey('$keyPrefix-heading-$condition'),
                style: PasTypography.title.copyWith(
                  color: colors.evidenceText,
                  fontSize: 20,
                ),
              ),
            ),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                PasSpacing.page,
                PasSpacing.compact,
                PasSpacing.page,
                0,
              ),
              child: Text(
                'No protocols for $condition yet',
                style: PasTypography.bodyStandard.copyWith(
                  color: colors.conclusionText,
                ),
              ),
            ),
          for (final p in list)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                PasSpacing.page,
                PasSpacing.standard,
                PasSpacing.page,
                0,
              ),
              child: ProtocolPreviewCard(
                key: ValueKey('$keyPrefix-${p.id}'),
                protocol: p,
                openLabel: onOpen == null ? null : 'Open protocol',
                onTap: onOpen == null ? null : () => onOpen!(p),
              ),
            ),
        ],
      ],
    );
  }
}
