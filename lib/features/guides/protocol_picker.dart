import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/theme.dart';
import '../../domain/guide.dart';
import '../../domain/product.dart';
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

/// The ending with [choice] applied, and the one condition the previous
/// version opens in its place.
GuideEnding withProtocols(
  GuideEnding e,
  ProtocolChoice choice,
  List<Protocol> protocols,
) {
  final first = choice.protocolIds.isEmpty
      ? null
      : protocols.where((p) => p.id == choice.protocolIds.first).firstOrNull;
  final older =
      choice.conditions.firstOrNull ??
      ((first?.condition.isEmpty ?? true) ? null : first!.condition);
  return e.copyWith(
    conditions: choice.conditions,
    protocolIds: choice.protocolIds,
    olderCondition: () => older,
    groups: const [],
  );
}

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
  /// Conditions ticked whole, by key, with how they are written.
  late final Map<String, String> _whole = {
    for (final c in widget.conditions) _key(c): c,
  };
  late final Set<String> _ids = {...widget.protocolIds};
  late final Set<String> _open = {};
  final _search = TextEditingController();

  /// Each condition, by key: how it is written, and its protocols. A
  /// protocol with none is under ''.
  late Map<String, (String, List<Protocol>)> _byCondition;

  @override
  void initState() {
    super.initState();
    _group();
    for (final key in _byCondition.keys) {
      if (_state(key) != _Tick.off) _open.add(key);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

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
  }

  bool _on(Protocol p) =>
      _ids.contains(p.id) ||
      p.conditions.any((c) => _whole.containsKey(_key(c)));

  _Tick _state(String key) {
    if (_whole.containsKey(key)) return _Tick.on;
    return _byCondition[key]!.$2.any(_on) ? _Tick.some : _Tick.off;
  }

  void _tickCondition(String key) {
    final (name, protocols) = _byCondition[key]!;
    setState(() {
      if (_whole.containsKey(key)) {
        _whole.remove(key);
        _ids.removeAll(protocols.map((p) => p.id));
      } else if (key.isEmpty) {
        // No condition to open whole: each of them instead.
        final all = protocols.every(_on);
        all
            ? _ids.removeAll(protocols.map((p) => p.id))
            : _ids.addAll(protocols.map((p) => p.id));
      } else {
        _whole[key] = name;
        _open.add(key);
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
      // Opened by a whole condition: that condition becomes its others.
      for (final c in p.conditions) {
        if (_whole.remove(_key(c)) == null) continue;
        for (final other in _byCondition[_key(c)]!.$2) {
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
      _open.add(_key(name));
    });
  }

  int get _chosen => widget.protocols.where(_on).length;

  int get _conditionsUsed =>
      _byCondition.keys.where((k) => _state(k) != _Tick.off).length;

  void _done() {
    final whole = _whole.values.toList();
    Navigator.pop<ProtocolChoice>(context, (
      conditions: whole,
      // Each one once, and not one a whole condition already opens.
      protocolIds: [
        for (final p in widget.protocols)
          if (_ids.contains(p.id) &&
              !p.conditions.any((c) => _whole.containsKey(_key(c))))
            p.id,
      ],
    ));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final query = _search.text.trim().toLowerCase();
    final keys = _byCondition.keys.toList()..sort();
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
                    ? 'Tick a condition for all of its protocols, or tap '
                          'single ones.'
                    : '$_chosen chosen, from $_conditionsUsed '
                          '${_conditionsUsed == 1 ? 'condition' : 'conditions'}',
                key: const ValueKey('picker-count'),
                style: PasTypography.bodySmall.copyWith(
                  color: colors.conclusionText,
                ),
              ),
            ),
            for (final key in keys) ?_section(key, query),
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
                label: const Text('Another condition…'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A condition's card: its tick and name, and its protocols when open
  /// (or searched for). Null when the search matches none of it.
  Widget? _section(String key, String query) {
    final (name, protocols) = _byCondition[key]!;
    final named = query.isEmpty || name.toLowerCase().contains(query);
    final shown = named
        ? protocols
        : [
            for (final p in protocols)
              if (protocolTitle(p).toLowerCase().contains(query)) p,
          ];
    if (!named && shown.isEmpty) return null;
    final open = query.isNotEmpty || _open.contains(key);
    final state = _state(key);
    final colors = context.pasColors;
    final aurum = context.aurum;
    final picked = protocols.where(_on).length;
    final label = key.isEmpty ? 'No condition' : name;
    final detail = switch (state) {
      _Tick.on when key.isNotEmpty => 'All · new ones too',
      _Tick.some || _Tick.on => '$picked of ${protocols.length}',
      _Tick.off =>
        protocols.length == 1 ? '1 protocol' : '${protocols.length} protocols',
    };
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
                    label: key.isEmpty
                        ? 'All with no condition'
                        : 'All protocols for $label',
                    onTap: () => _tickCondition(key),
                  ),
                  Expanded(
                    child: InkWell(
                      key: ValueKey('picker-open-$label'),
                      onTap: protocols.isEmpty
                          ? null
                          : () => setState(
                              () => open && query.isEmpty
                                  ? _open.remove(key)
                                  : _open.add(key),
                            ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  label,
                                  style: PasTypography.bodyLarge.copyWith(
                                    color: aurum.protocols,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                detail,
                                style: PasTypography.caption.copyWith(
                                  color: aurum.protocols,
                                ),
                              ),
                              if (protocols.isNotEmpty)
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
              for (final p in shown) ...[
                Divider(height: 1, color: colors.divider),
                InkWell(
                  key: ValueKey('picker-protocol-${p.id}'),
                  onTap: () => _tickProtocol(p),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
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
                              Text(
                                protocolShape(p),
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
              ],
          ],
        ),
      ),
    );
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
    required this.products,
    required this.keyPrefix,
    this.onOpen,
    super.key,
  });

  final GuideEnding ending;
  final List<Protocol> protocols;
  final List<Product> products;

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
                products: products,
                openLabel: onOpen == null ? null : 'Open protocol',
                onTap: onOpen == null ? null : () => onOpen!(p),
              ),
            ),
        ],
      ],
    );
  }
}
