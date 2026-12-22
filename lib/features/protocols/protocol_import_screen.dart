import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../application/protocol_service.dart';
import '../../domain/free_limit.dart';
import '../../domain/name_choices.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_reimport.dart';
import '../../domain/protocol_search.dart';
import '../../domain/protocol_text.dart';
import '../common/form_rows.dart';
import '../common/widgets.dart';
import '../paywall/paywall.dart';
import 'protocol_editor.dart';
import 'protocol_preview.dart';
import 'protocol_widgets.dart';
import 'protocols_screen.dart';

enum _Stage { preview, names }

/// Adds protocols someone sent, or read from a file: see what came, tick
/// which to add, and settle any remedy name Aurum is not sure of. Nothing
/// is added with a name left unsettled.
class ProtocolImportScreen extends ConsumerStatefulWidget {
  const ProtocolImportScreen({
    required this.protocols,
    this.unreadable = const [],
    this.flagged = 0,
    super.key,
  });

  final List<Protocol> protocols;

  /// Protocols in the same text that could not be read: listed first, with
  /// their problems, and never imported.
  final List<UnreadableProtocol> unreadable;

  /// How many in the same text are marked FLAG: as not ready: left out,
  /// and only counted here.
  final int flagged;

  @override
  ConsumerState<ProtocolImportScreen> createState() =>
      _ProtocolImportScreenState();
}

class _ProtocolImportScreenState extends ConsumerState<ProtocolImportScreen> {
  var _stage = _Stage.preview;
  var _loaded = false;

  /// The protocols matched with the user's for the same condition: each is
  /// added beside them, never replacing one.
  List<MatchedProtocol> _matches = const [];

  /// Indexes into [_matches]; all but those the user has word for word.
  final _selected = <int>{};

  /// Indexes into [_matches] changed in the editor before importing.
  final _edited = <int>{};

  /// The user's own protocols, to match an edited one with again.
  List<Protocol> _kept = const [];

  /// The remedy chosen for each unsure name.
  final _choices = <String, String>{};

  /// Names whose every protocol is listed, not only the first few.
  final _showAllIn = <String>{};
  var _busy = false;

  /// Names settled from the user's choices in earlier imports.
  var _remembered = 0;

  /// Narrows a long list, as the search on Protocols does: words first,
  /// then, when they find nothing, the device's sense of meaning.
  final _search = TextEditingController();
  Set<int> _byMeaning = const {};
  String _meaningFor = '';
  Timer? _meaningWait;

  /// From this many protocols on, the list can be searched.
  static const searchFrom = 9;

  @override
  void dispose() {
    _search.dispose();
    _meaningWait?.cancel();
    super.dispose();
  }

  /// Indexes of the protocols the search finds, best first; all of them
  /// while there is no search.
  List<int> get _shown {
    final query = _search.text.trim();
    if (query.isEmpty) return _offered;
    final protocols = [for (final m in _matches) m.protocol];
    final found = searchProtocols(protocols, query);
    final byWords = [
      for (final p in [...found.matches, ...found.close])
        protocols.indexWhere((q) => identical(q, p)),
    ];
    if (byWords.isNotEmpty) return byWords;
    return _meaningFor == _search.text ? _byMeaning.toList() : const [];
  }

  void _askMeaning() {
    _meaningWait?.cancel();
    final query = _search.text;
    _meaningWait = Timer(const Duration(milliseconds: 350), () async {
      final protocols = [for (final m in _matches) m.protocol];
      final words = searchProtocols(protocols, query);
      if (query.trim().length < 3 ||
          words.matches.isNotEmpty ||
          words.close.isNotEmpty) {
        return;
      }
      final distances = await ref.read(appServicesProvider).meaning.distances(
        query,
        [for (final p in protocols) meaningText(p)],
      );
      if (!mounted || _search.text != query || distances == null) return;
      final near = nearestInMeaning(protocols, distances);
      setState(() {
        _meaningFor = query;
        _byMeaning = {
          for (final p in near) protocols.indexWhere((q) => identical(q, p)),
        };
      });
    });
  }

  @override
  void initState() {
    super.initState();
    // A message from the last import would cover this screen's buttons.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar();
    });
    unawaited(_read());
  }

  /// Matched with the user's, with names settled as they chose before.
  Future<void> _read() async {
    final repo = ref.read(repositoryProvider);
    final kept = await repo.protocols();
    final remembered = _decodeChoices(await repo.setting(nameChoicesKey));
    final unsure = {
      for (final p in widget.protocols)
        for (final r in p.remedies)
          if (!r.isSettled) r.writtenName.toLowerCase(),
    };
    final protocols = applyNameChoices(widget.protocols, remembered);
    final matches = matchExisting(protocols, kept);
    if (!mounted) return;
    setState(() {
      _loaded = true;
      _kept = kept;
      _matches = matches;
      _remembered = remembered.keys
          .where((k) => unsure.contains(k.toLowerCase()))
          .length;
      _selected
        ..clear()
        ..addAll(_offered)
        ..removeWhere((i) => matches[i].kind == ImportKind.same);
    });
  }

  /// Indexes of every protocol offered.
  List<int> get _offered => [for (var i = 0; i < _matches.length; i++) i];

  List<Protocol> get _chosen => [
    for (final (i, m) in _matches.indexed)
      if (_selected.contains(i)) m.protocol,
  ];

  /// The protocols chosen (indexes into [_matches]) with [written] as an
  /// unsure name, in the order of the file.
  List<int> _protocolsWith(String written) {
    final lower = written.toLowerCase();
    return [
      for (final (i, m) in _matches.indexed)
        if (_selected.contains(i) &&
            m.protocol.lines.any(
              (line) => line.steps.any(
                (step) => step.allRemedies.any(
                  (r) => !r.isSettled && r.writtenName.toLowerCase() == lower,
                ),
              ),
            ))
          i,
    ];
  }

  /// Unsure names among the protocols chosen, each once, most used first.
  List<NameToConfirm> get _names {
    final counts = <String, int>{};
    for (final p in _chosen) {
      for (final line in p.lines) {
        for (final step in line.steps) {
          for (final r in step.allRemedies) {
            if (!r.isSettled) {
              counts[r.writtenName] = (counts[r.writtenName] ?? 0) + 1;
            }
          }
        }
      }
    }
    return countNames([
      for (final e in counts.entries)
        for (var i = 0; i < e.value; i++) e.key,
    ]);
  }

  Future<void> _import() async {
    final protocols = [for (final p in applyNameChoices(_chosen, _choices)) p];
    if (protocols.isEmpty) return;
    setState(() => _busy = true);
    try {
      final service = ref.read(protocolServiceProvider);
      List<Protocol> added;
      try {
        added = await service.addAll(protocols);
      } on ProtocolLimitReached {
        if (!mounted) return;
        final choice = await showPaywall(context);
        if (!mounted) return;
        if (choice == PaywallResult.unlocked) {
          added = await service.addAll(protocols);
        } else {
          added = await service.addAll(protocols, partial: true);
        }
        if (added.isEmpty) {
          if (mounted) showMessage(context, 'Nothing imported.');
          return;
        }
      }
      final repo = ref.read(repositoryProvider);
      await repo.setSetting(protocolsOnKey, 'true');
      if (_choices.isNotEmpty) {
        await repo.setSetting(
          nameChoicesKey,
          jsonEncode({
            ..._decodeChoices(await repo.setting(nameChoicesKey)),
            ..._choices,
          }),
        );
      }
      if (!mounted) return;
      final left = protocols.length - added.length;
      showMessage(
        context,
        [
          added.length == 1
              ? 'Imported 1 protocol.'
              : 'Imported ${added.length} protocols.',
          if (left > 0) 'Unlock Pro to import the other $left.',
        ].join(' '),
      );
      Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static Map<String, String> _decodeChoices(String? json) {
    if (json == null) return const {};
    try {
      return Map<String, String>.from(jsonDecode(json) as Map);
    } on Object {
      return const {};
    }
  }

  /// Changes protocol [i] in the editor, saving nothing, and matches it
  /// with the user's again: an edit can make it new, or one they have.
  Future<void> _edit(int i) async {
    final edited = await editBeforeImporting(context, _matches[i].protocol);
    if (edited == null || !mounted) return;
    final match = matchExisting([edited], _kept).single;
    setState(() {
      _matches = [..._matches]..[i] = match;
      _edited.add(i);
      if (match.kind == ImportKind.same) {
        _selected.remove(i);
      } else {
        _selected.add(i);
      }
    });
  }

  static String? _matchNote(MatchedProtocol m) => switch (m.kind) {
    ImportKind.add => null,
    ImportKind.addsTo => 'Adds to your ${m.heading}',
    ImportKind.same => 'Already in your ${m.heading}',
  };

  void _back() => setState(() => _stage = _Stage.preview);

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(
        title: Text(switch (_stage) {
          _Stage.preview => 'Import',
          _Stage.names => 'Confirm remedies',
        }),
        leading: _stage == _Stage.preview
            ? CloseButton(onPressed: () => Navigator.of(context).pop())
            : BackButton(onPressed: _back),
      ),
      body: SafeArea(
        child: !_loaded
            ? const SizedBox.shrink()
            : switch (_stage) {
                _Stage.preview => _previewView(context),
                _Stage.names => _namesView(context),
              },
      ),
    );
  }

  Widget _previewView(BuildContext context) {
    final colors = context.pasColors;
    final chosen = _chosen;
    final names = _names;
    final offered = _offered;
    final searchable = offered.length >= searchFrom;
    final shown = searchable ? _shown : offered;
    final all = shown.every(_selected.contains);
    final same = _matches.where((m) => m.kind == ImportKind.same).length;

    Widget count(String number, String text, [String? sub]) => Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: PasSpacing.comfortable,
        vertical: PasSpacing.compact,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: Text(
              number,
              textAlign: TextAlign.right,
              style: PasTypography.title.copyWith(color: colors.evidenceText),
            ),
          ),
          const SizedBox(width: PasSpacing.standard),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: PasTypography.bodyStandard.copyWith(
                    color: colors.evidenceText,
                  ),
                ),
                if (sub != null)
                  Text(
                    sub,
                    style: PasTypography.caption.copyWith(
                      color: colors.conclusionText,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    return Column(
      children: [
        Expanded(
          child: ListView(
            children: [
              if (widget.unreadable.isNotEmpty)
                _Unreadable(protocols: widget.unreadable),
              if (names.isNotEmpty ||
                  _remembered > 0 ||
                  same > 0 ||
                  widget.flagged > 0)
                FormSection(
                  key: const ValueKey('import-counts'),
                  title: 'Found',
                  rows: [
                    if (names.isNotEmpty)
                      count(
                        '${names.length}',
                        names.length == 1
                            ? 'remedy to confirm'
                            : 'remedies to confirm',
                        'Aurum asks rather than guesses',
                      ),
                    if (_remembered > 0)
                      count(
                        '$_remembered',
                        _remembered == 1
                            ? 'name settled as before'
                            : 'names settled as before',
                        'As you chose last time',
                      ),
                    if (same > 0)
                      count(
                        '$same',
                        'already in Aurum',
                        'Word for word, so left unticked',
                      ),
                    if (widget.flagged > 0)
                      count(
                        '${widget.flagged}',
                        'flagged, left out',
                        'Marked FLAG: in the file',
                      ),
                  ],
                ),
              if (searchable)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    PasSpacing.page,
                    PasSpacing.compact,
                    PasSpacing.page,
                    0,
                  ),
                  child: TextField(
                    key: const ValueKey('import-search'),
                    controller: _search,
                    onChanged: (_) {
                      setState(() {});
                      _askMeaning();
                    },
                    decoration: InputDecoration(
                      hintText: 'Search condition, remedy, tag…',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear',
                              icon: const Icon(Icons.close),
                              onPressed: () => setState(_search.clear),
                            ),
                    ),
                  ),
                ),
              FormSection(
                title: '${_selected.length} of ${offered.length} protocols',
                trailing: shown.isEmpty
                    ? null
                    : TextButton(
                        key: ValueKey(all ? 'select-none' : 'select-all'),
                        // While searching, for those found.
                        onPressed: () => setState(() {
                          if (all) {
                            _selected.removeAll(shown);
                          } else {
                            _selected.addAll(shown);
                          }
                        }),
                        child: Text(all ? 'Select none' : 'Select all'),
                      ),
                rows: [
                  if (shown.isEmpty)
                    PasListRow(
                      key: const ValueKey('import-no-match'),
                      title: 'No matches',
                      subtitle: 'Ticked ones stay ticked',
                      showChevron: false,
                    ),
                  for (final i in shown)
                    if (_matches[i].protocol case final p)
                      _PickRow(
                        key: ValueKey('pick-protocol-$i'),
                        picked: _selected.contains(i),
                        edited: _edited.contains(i),
                        title: [p.conditions.join(', '), ?p.source].join(' · '),
                        subtitle: [
                          ?_matchNote(_matches[i]),
                          protocolShape(p),
                        ].join(' · '),
                        onChanged: (on) => setState(() {
                          if (on) {
                            _selected.add(i);
                          } else {
                            _selected.remove(i);
                          }
                        }),
                        preview: IconButton(
                          key: ValueKey('preview-protocol-$i'),
                          tooltip: 'Preview',
                          icon: Icon(
                            Icons.visibility_outlined,
                            color: colors.conclusionText,
                          ),
                          onPressed: () => showImportPreview(
                            context,
                            _matches[i],
                            onEdit: () => _edit(i),
                          ),
                        ),
                      ),
                ],
              ),
              const SizedBox(height: PasSpacing.comfortable),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(PasSpacing.page),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _FreeLimitNote(requested: chosen.length),
              if (names.isNotEmpty)
                MainButton(
                  key: const ValueKey('check-names'),
                  onPressed: chosen.isEmpty
                      ? null
                      : () => setState(() => _stage = _Stage.names),
                  child: Text(
                    names.length == 1
                        ? 'Confirm 1 remedy'
                        : 'Confirm ${names.length} remedies',
                  ),
                )
              else
                MainButton(
                  key: const ValueKey('import-protocols-go'),
                  onPressed: chosen.isEmpty || _busy ? null : _import,
                  child: Text(_importLabel(chosen.length)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _namesView(BuildContext context) {
    final colors = context.pasColors;
    final owned = ref.read(ownNamesProvider);
    final names = _names;
    return Column(
      children: [
        Expanded(
          child: ListView(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  PasSpacing.page,
                  PasSpacing.compact,
                  PasSpacing.page,
                  0,
                ),
                child: Text(
                  'Each choice applies everywhere the name is written.',
                  style: PasTypography.bodySmall.copyWith(
                    color: colors.conclusionText,
                  ),
                ),
              ),
              for (final name in names) ...[
                SectionLabel(
                  '"${name.written}" · ${name.rows} '
                  '${name.rows == 1 ? 'time' : 'times'}',
                ),
                // Where it is written: each opens, to read before choosing.
                if (_protocolsWith(name.written) case final where
                    when where.isNotEmpty) ...[
                  CardList(
                    children: [
                      for (final i in where.take(
                        _showAllIn.contains(name.written) ? where.length : 3,
                      ))
                        if (_matches[i].protocol case final p)
                          PasListRow(
                            key: ValueKey('name-${name.written}-in-$i'),
                            title: p.conditions.join(', '),
                            subtitle: p.source == null && p.reference == null
                                ? null
                                : [?p.source, ?p.reference].join(' · '),
                            showChevron: false,
                            trailing: Icon(
                              Icons.visibility_outlined,
                              color: colors.conclusionText,
                              semanticLabel: 'Preview',
                            ),
                            onTap: () => showImportPreview(
                              context,
                              _matches[i],
                              onEdit: () => _edit(i),
                            ),
                          ),
                      if (where.length > 3 &&
                          !_showAllIn.contains(name.written))
                        PasListRow(
                          key: ValueKey('name-${name.written}-show-all'),
                          title: 'Show all ${where.length}',
                          isAction: true,
                          showChevron: false,
                          onTap: () =>
                              setState(() => _showAllIn.add(name.written)),
                        ),
                    ],
                  ),
                  const SizedBox(height: PasSpacing.comfortable),
                ],
                CardList(
                  children: [
                    _Tiles(
                      child: RadioGroup<String>(
                        groupValue: _choices[name.written] ?? '',
                        onChanged: (value) => setState(() {
                          if (value == null || value.isEmpty) {
                            _choices.remove(name.written);
                          } else {
                            _choices[name.written] = value;
                          }
                        }),
                        child: Column(
                          children: [
                            for (final choice in {
                              ...StepRemedy(
                                written: name.written,
                              ).choices(owned: owned),
                              ?_choices[name.written],
                            }.where((c) => c != name.written))
                              RadioListTile<String>(
                                key: ValueKey('name-${name.written}-$choice'),
                                value: choice,
                                title: Text(choice),
                              ),
                            RadioListTile<String>(
                              key: ValueKey('name-${name.written}-as-written'),
                              value: name.written,
                              title: Text('Keep “${name.written}” as written'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    _Tiles(
                      child: ListTile(
                        key: ValueKey('name-${name.written}-other'),
                        title: Text(
                          'Choose another remedy…',
                          style: TextStyle(color: colors.primaryAction),
                        ),
                        onTap: () async {
                          final picked = await pickRemedyName(
                            context,
                            ref,
                            written: name.written,
                          );
                          if (picked == null) return;
                          setState(() => _choices[name.written] = picked);
                        },
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: PasSpacing.comfortable),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(PasSpacing.page),
          child: MainButton(
            key: const ValueKey('import-protocols-go'),
            // Every name settled first: nothing is added unsure.
            onPressed:
                _busy || names.any((n) => !_choices.containsKey(n.written))
                ? null
                : _import,
            child: Text(_importLabel(_chosen.length)),
          ),
        ),
      ],
    );
  }
}

/// Before importing, not after: without Pro, how many of those ticked
/// will come in, with Unlock Pro. Nothing when all of them fit.
class _FreeLimitNote extends ConsumerWidget {
  const _FreeLimitNote({required this.requested});

  final int requested;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pro = ref.watch(isProProvider);
    final have = ref.watch(protocolsProvider).value?.length ?? 0;
    final allowed = protocolsAllowedToAdd(
      currentCount: have,
      requested: requested,
      unlocked: pro,
    );
    if (allowed >= requested) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: PasSpacing.compact),
      child: Row(
        children: [
          Expanded(
            child: Text(
              allowed == 0
                  ? 'The free version keeps $freeProtocolLimit protocols, '
                        'and you have them.'
                  : 'The free version keeps $freeProtocolLimit protocols: '
                        '$allowed of $requested will import.',
              key: const ValueKey('import-free-limit'),
              style: PasTypography.bodySmall.copyWith(
                color: context.pasColors.conclusionText,
              ),
            ),
          ),
          TextButton(
            key: const ValueKey('import-unlock'),
            onPressed: () => showPaywall(context),
            child: const Text('Unlock Pro'),
          ),
        ],
      ),
    );
  }
}

String _importLabel(int count) =>
    count == 1 ? 'Import 1 protocol' : 'Import $count protocols';

/// Gives list tiles inside a card their own surface, so their tap
/// highlight shows above the card's colour.
class _Tiles extends StatelessWidget {
  const _Tiles({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Material(type: MaterialType.transparency, child: child);
}

/// A protocol to tick in the import: a gold tick circle, as in Share
/// several, its title and shape, and the eye to see it in full.
class _PickRow extends StatelessWidget {
  const _PickRow({
    required this.picked,
    this.edited = false,
    required this.title,
    required this.subtitle,
    required this.onChanged,
    required this.preview,
    super.key,
  });

  final bool picked;

  /// Changed in the editor before importing: said first, in gold.
  final bool edited;
  final String title;
  final String subtitle;
  final ValueChanged<bool> onChanged;
  final Widget preview;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Semantics(
      checked: picked,
      child: InkWell(
        onTap: () => onChanged(!picked),
        child: Padding(
          padding: const EdgeInsets.only(
            left: PasSpacing.comfortable,
            top: PasSpacing.compact,
            bottom: PasSpacing.compact,
          ),
          child: Row(
            children: [
              Icon(
                picked ? Icons.check_circle : Icons.circle_outlined,
                color: picked ? colors.primaryAction : colors.conclusionText,
              ),
              const SizedBox(width: PasSpacing.standard),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: PasTypography.bodyLarge.copyWith(
                        color: colors.evidenceText,
                      ),
                    ),
                    Text.rich(
                      TextSpan(
                        children: [
                          if (edited)
                            TextSpan(
                              text: 'Edited · ',
                              style: TextStyle(
                                color: colors.primaryAction,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          TextSpan(text: subtitle),
                        ],
                      ),
                      style: PasTypography.bodySmall.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                  ],
                ),
              ),
              preview,
            ],
          ),
        ),
      ),
    );
  }
}

/// Protocols that could not be read, first on the page: each with what it
/// is for, where it is from, and every problem by line. They cannot be
/// ticked, seen or edited: Aurum does not guess what a line meant.
class _Unreadable extends StatelessWidget {
  const _Unreadable({required this.protocols});

  final List<UnreadableProtocol> protocols;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final one = protocols.length == 1;
    return FormSection(
      key: const ValueKey('import-unreadable'),
      title: one ? '1 can’t be read' : '${protocols.length} can’t be read',
      rows: [
        for (final p in protocols)
          Padding(
            key: ValueKey('unreadable-${p.line}'),
            padding: const EdgeInsets.symmetric(
              horizontal: PasSpacing.comfortable,
              vertical: PasSpacing.compact,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.error_outline, color: colors.error),
                const SizedBox(width: PasSpacing.standard),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          p.condition ?? 'Protocol at line ${p.line}',
                          ?p.source,
                        ].join(' · '),
                        style: PasTypography.bodyLarge.copyWith(
                          color: colors.evidenceText,
                        ),
                      ),
                      for (final issue in p.issues)
                        Text(
                          'Line ${issue.line}: ${issue.message}',
                          style: PasTypography.bodySmall.copyWith(
                            color: colors.error,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            PasSpacing.comfortable,
            0,
            PasSpacing.comfortable,
            PasSpacing.compact,
          ),
          child: Text(
            one
                ? 'Fix it in your text, then import it again. The others '
                      'can be imported now.'
                : 'Fix them in your text, then import them again. The '
                      'others can be imported now.',
            style: PasTypography.caption.copyWith(color: colors.conclusionText),
          ),
        ),
      ],
    );
  }
}
