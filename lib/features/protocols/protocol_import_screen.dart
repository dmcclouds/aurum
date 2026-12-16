import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../application/protocol_service.dart';
import '../../application/xlsx_reader.dart';
import '../../domain/free_limit.dart';
import '../../domain/potency.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_import.dart';
import '../../domain/protocol_reimport.dart';
import '../common/widgets.dart';
import '../paywall/paywall.dart';
import 'protocol_preview.dart';
import 'protocol_widgets.dart';
import 'protocols_screen.dart';

/// How a number alone ("200") is read for the whole file.
enum NumbersAs { c, x, ask }

/// The names the user settled in earlier imports ("Arsenicum" means
/// Arsenicum album), as JSON: their own choices, used again.
const nameChoicesKey = 'protocols.importNames';

enum _Stage { file, paste, columns, preview, names }

/// Imports protocols from a spreadsheet: choose the file, say what each
/// column is, see what was found and pick which protocols to import, then
/// settle the names Aurum is not sure of (or leave them for later).
class ProtocolImportScreen extends ConsumerStatefulWidget {
  const ProtocolImportScreen({this.shared, super.key});

  /// Protocols someone sent, from an Aurum file opened in Aurum: shown
  /// straight away to choose from, with no file to pick or columns to set.
  final List<Protocol>? shared;

  @override
  ConsumerState<ProtocolImportScreen> createState() =>
      _ProtocolImportScreenState();
}

class _ProtocolImportScreenState extends ConsumerState<ProtocolImportScreen> {
  var _stage = _Stage.file;
  String? _fileName;
  SheetTable? _table;
  Map<int, ProtocolField> _columns = {};
  var _numbers = NumbersAs.c;

  /// Whether the file's lines are options to choose between.
  var _chooseOne = false;
  ProtocolImportPreview? _preview;

  /// The preview's protocols matched with the user's for the same
  /// condition: each is added beside them, never replacing one.
  List<MatchedProtocol> _matches = const [];

  /// Indexes into the preview's protocols; all to begin with.
  final _selected = <int>{};

  /// The remedy chosen for each unsure name; absent means decide later.
  final _choices = <String, String>{};
  var _busy = false;

  /// Names settled from the user's choices in earlier imports.
  var _remembered = 0;

  /// The protocols came from pasted text, not a file.
  var _pasted = false;
  final _pasteText = TextEditingController();

  @override
  void initState() {
    super.initState();
    // A message from the last import would cover this screen's buttons.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar();
    });
    if (widget.shared case final shared?) {
      _stage = _Stage.preview;
      unawaited(_readShared(shared));
    }
  }

  bool get _fromShare => widget.shared != null;

  /// Protocols someone sent: matched with the user's, then the preview.
  Future<void> _readShared(List<Protocol> shared) async {
    final kept = await ref.read(repositoryProvider).protocols();
    final matches = matchExisting(shared, kept);
    if (!mounted) return;
    setState(() {
      _preview = ProtocolImportPreview(
        protocols: shared,
        names: const [],
        potenciesToConfirm: 0,
        numbersOnly: 0,
        rowsAsText: 0,
        skippedEmpty: 0,
      );
      _matches = matches;
      _selected
        ..clear()
        ..addAll(_offered)
        ..removeWhere((i) => matches[i].kind == ImportKind.same);
    });
  }

  @override
  void dispose() {
    _pasteText.dispose();
    super.dispose();
  }

  Future<void> _readPasted() async {
    final sheet = pastedSheet(_pasteText.text);
    if (sheet.table.rows.isEmpty) return;
    setState(() {
      _pasted = true;
      _fileName = null;
      _table = sheet.table;
      _columns = sheet.columns;
      _chooseOne = sheet.options;
      _preview = null;
    });
    await _read();
  }

  Future<void> _pick() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['csv', 'txt', 'tsv', 'xlsx'],
    );
    final file = picked.singleOrNull;
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final table = file.name.toLowerCase().endsWith('.xlsx')
        ? readXlsx(bytes)
        : SheetTable.parse(utf8.decode(bytes, allowMalformed: true));
    if (!mounted) return;
    if (table == null) {
      showMessage(
        context,
        'Aurum could not read that workbook. Save it as CSV and try again.',
      );
      return;
    }
    if (table.header.isEmpty) {
      showMessage(context, 'That file is empty.');
      return;
    }
    final columns = guessColumns(table.header);
    setState(() {
      _pasted = false;
      _preview = null;
      _fileName = file.name;
      _table = table;
      _columns = columns;
      _stage = _Stage.columns;
    });
    // Columns Aurum is sure of go straight to the preview; Change there.
    if (columnsAreClear(table.header, columns)) await _read();
  }

  Future<void> _read() async {
    final table = _table!;
    final repo = ref.read(repositoryProvider);
    final kept = await repo.protocols();
    final remembered = _decodeChoices(await repo.setting(nameChoicesKey));
    var n = 0;
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final preview = readProtocols(
      table,
      columns: _columns,
      newId: () => 'import-$stamp-${n++}',
      now: ref.read(clockProvider)().toUtc(),
      numbersAs: switch (_numbers) {
        NumbersAs.c => PotencyScale.centesimal,
        NumbersAs.x => PotencyScale.decimal,
        NumbersAs.ask => null,
      },
      owned: ref.read(ownNamesProvider),
      separateRows: _pasted,
    );
    // Names the user settled before are settled the same way again.
    final unsure = {
      for (final p in preview.protocols)
        for (final r in p.remedies)
          if (!r.isSettled) r.writtenName,
    };
    final protocols = applyNameChoices(preview.protocols, remembered);
    final matches = matchExisting(protocols, kept);
    final first = _preview == null;
    if (!mounted) return;
    setState(() {
      _preview = preview;
      _matches = matches;
      _remembered = countNames(unsure)
          .where(
            (n) => remembered.keys.any(
              (k) => k.toLowerCase() == n.written.toLowerCase(),
            ),
          )
          .length;
      if (first || _selected.length > preview.protocols.length) {
        _selected
          ..clear()
          ..addAll(_offered);
      }
      _selected.removeWhere((i) => matches[i].kind == ImportKind.same);
      _stage = _Stage.preview;
    });
  }

  /// Indexes of every protocol in the file.
  List<int> get _offered => [for (var i = 0; i < _matches.length; i++) i];

  List<Protocol> get _chosen => [
    for (final (i, m) in _matches.indexed)
      if (_selected.contains(i)) m.protocol,
  ];

  /// Unsure names among the protocols chosen, each once, most used first.
  List<NameToConfirm> get _names {
    final counts = <String, int>{};
    for (final p in _chosen) {
      for (final line in p.lines) {
        for (final step in line.steps) {
          for (final r in step.remedies) {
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
    final protocols = [
      for (final p in applyNameChoices(_chosen, _choices))
        _chooseOne && p.lines.length > 1 ? p.copyWith(chooseOne: true) : p,
    ];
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

  /// "Condition → For · 1st Line → A line · Rating → Text".
  /// Columns Aurum did not place, each kept with the text: "Rating: kept
  /// with the text". Empty when every column was matched.
  List<String> _unplacedColumns() => [
    for (final (i, title) in _table!.header.indexed)
      if ((_columns[i] ?? ProtocolField.text) == ProtocolField.text)
        '${title.isEmpty ? 'Column ${i + 1}' : title}: kept with the text',
  ];

  static String? _matchNote(MatchedProtocol m) => switch (m.kind) {
    ImportKind.add => null,
    ImportKind.addsTo => 'Adds to your ${m.heading}',
    ImportKind.same => 'Already in your ${m.heading}',
  };

  void _back() {
    setState(() {
      _stage = switch (_stage) {
        _Stage.file || _Stage.columns || _Stage.paste => _Stage.file,
        _Stage.preview => _pasted ? _Stage.paste : _Stage.columns,
        _Stage.names => _Stage.preview,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(
        title: Text(switch (_stage) {
          _Stage.file => 'Import protocols',
          _Stage.paste => 'Paste protocols',
          _Stage.columns => 'Match your columns',
          _Stage.preview => 'Import',
          _Stage.names => 'Confirm remedies',
        }),
        leading:
            _stage == _Stage.file || (_fromShare && _stage == _Stage.preview)
            ? CloseButton(onPressed: () => Navigator.of(context).pop())
            : BackButton(onPressed: _back),
      ),
      body: SafeArea(
        child: switch (_stage) {
          _Stage.file => _file(context),
          _Stage.paste => _pasteView(context),
          _Stage.columns => _columnsView(context),
          _Stage.preview =>
            _preview == null ? const SizedBox.shrink() : _previewView(context),
          _Stage.names => _namesView(context),
        },
      ),
    );
  }

  Widget _file(BuildContext context) {
    final colors = context.pasColors;
    return ListView(
      padding: const EdgeInsets.all(PasSpacing.page),
      children: [
        Text(
          'Choose an Excel or CSV file.',
          style: PasTypography.bodyStandard.copyWith(
            color: colors.evidenceText,
          ),
        ),
        const SizedBox(height: PasSpacing.standard),
        Text(
          'Your text is kept as written.',
          style: PasTypography.bodySmall.copyWith(color: colors.conclusionText),
        ),
        const SizedBox(height: PasSpacing.comfortable),
        MainButton.icon(
          key: const ValueKey('choose-protocol-file'),
          onPressed: _pick,
          icon: Icons.file_open_outlined,
          label: 'Choose a file',
        ),
        const SizedBox(height: PasSpacing.compact),
        OutlinedButton.icon(
          key: const ValueKey('paste-protocols'),
          onPressed: () => setState(() => _stage = _Stage.paste),
          icon: const Icon(Icons.content_paste),
          label: const Text('Paste text instead'),
        ),
      ],
    );
  }

  Widget _pasteView(BuildContext context) {
    final colors = context.pasColors;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(PasSpacing.page),
            children: [
              Text(
                'Paste from Notes, an email or a document. Leave a blank '
                'line between protocols; each one’s first line says what it '
                'is for.',
                style: PasTypography.bodySmall.copyWith(
                  color: colors.conclusionText,
                ),
              ),
              const SizedBox(height: PasSpacing.standard),
              TextField(
                key: const ValueKey('paste-text'),
                controller: _pasteText,
                minLines: 10,
                maxLines: null,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText:
                      'Fever – Banerji\n'
                      '1st line: Belladonna 30C 3D\n'
                      '2nd line: Aconite 200C\n'
                      '\n'
                      'Bruises: Arnica 200C',
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(PasSpacing.page),
          child: MainButton(
            key: const ValueKey('paste-next'),
            onPressed: _pasteText.text.trim().isEmpty ? null : _readPasted,
            child: const Text('Next'),
          ),
        ),
      ],
    );
  }

  Widget _columnsView(BuildContext context) {
    final colors = context.pasColors;
    final table = _table!;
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
                  '${_fileName ?? 'File'} · ${table.rows.length} rows. '
                  'Anything not matched is kept as text.',
                  style: PasTypography.bodySmall.copyWith(
                    color: colors.conclusionText,
                  ),
                ),
              ),
              const SizedBox(height: PasSpacing.compact),
              CardList(
                children: [
                  for (final (i, title) in table.header.indexed)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: PasSpacing.comfortable,
                        vertical: PasSpacing.compact,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title.isEmpty ? 'Column ${i + 1}' : title,
                                  style: PasTypography.bodyLarge.copyWith(
                                    color: colors.evidenceText,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  (_columns[i] ?? ProtocolField.text)
                                      .description,
                                  style: PasTypography.caption.copyWith(
                                    color: colors.conclusionText,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                                Text(
                                  table.samples(i).join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: PasTypography.caption.copyWith(
                                    color: colors.conclusionText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: PasSpacing.compact),
                          DropdownButton<ProtocolField>(
                            key: ValueKey('column-$i'),
                            value: _columns[i] ?? ProtocolField.text,
                            underline: const SizedBox.shrink(),
                            items: [
                              for (final field in ProtocolField.values)
                                DropdownMenuItem(
                                  value: field,
                                  child: Text(field.label),
                                ),
                            ],
                            onChanged: (field) => setState(
                              () => _columns[i] = field ?? ProtocolField.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(PasSpacing.page),
          child: MainButton(
            key: const ValueKey('columns-next'),
            onPressed: _read,
            child: const Text('Next'),
          ),
        ),
      ],
    );
  }

  Widget _previewView(BuildContext context) {
    final colors = context.pasColors;
    final preview = _preview!;
    final chosen = _chosen;
    final names = _names;
    final remedies = chosen.fold(0, (sum, p) => sum + p.remedies.length);
    final offered = _offered;
    final all = _selected.length == offered.length;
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
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  PasSpacing.page,
                  PasSpacing.compact,
                  PasSpacing.page,
                  0,
                ),
                child: Text(
                  _fromShare
                      ? 'Sent to you as a file. Tap the eye to see one in '
                            'full.'
                      : 'Your text is kept exactly as written. Aurum only '
                            'finds the remedies in it.',
                  style: PasTypography.bodySmall.copyWith(
                    color: colors.conclusionText,
                  ),
                ),
              ),
              if (!_pasted && !_fromShare) ...[
                const SizedBox(height: PasSpacing.standard),
                CardList(
                  children: [
                    Padding(
                      key: const ValueKey('columns-summary'),
                      padding: const EdgeInsets.only(
                        left: PasSpacing.comfortable,
                        right: PasSpacing.compact,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Columns matched',
                                  style: PasTypography.bodyStandard.copyWith(
                                    color: colors.evidenceText,
                                  ),
                                ),
                                for (final line in _unplacedColumns())
                                  Text(
                                    line,
                                    style: PasTypography.caption.copyWith(
                                      color: colors.conclusionText,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          TextButton(
                            key: const ValueKey('change-columns'),
                            onPressed: () =>
                                setState(() => _stage = _Stage.columns),
                            child: const Text('Change'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: PasSpacing.compact),
              CardList(
                key: const ValueKey('import-counts'),
                children: [
                  count('$remedies', 'remedies found', 'Shown under your text'),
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
                      'As you chose last time. Tap a remedy to change it.',
                    ),
                  if (same > 0)
                    count(
                      '$same',
                      'already in Aurum',
                      'Word for word, so left unticked',
                    ),
                  if (preview.rowsAsText > 0)
                    count(
                      '${preview.rowsAsText}',
                      preview.rowsAsText == 1
                          ? 'row with no remedy'
                          : 'rows with no remedy',
                      'Kept as text',
                    ),
                ],
              ),
              if (preview.numbersOnly > 0) ...[
                const SectionLabel('Numbers with no scale'),
                CardList(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(PasSpacing.comfortable),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            preview.numbersOnly == 1
                                ? '1 potency is a number alone ("200").'
                                : '${preview.numbersOnly} potencies are a '
                                      'number alone ("30", "200").',
                            style: PasTypography.bodyStandard.copyWith(
                              color: colors.evidenceText,
                            ),
                          ),
                          const SizedBox(height: PasSpacing.compact),
                          SegmentedButton<NumbersAs>(
                            key: const ValueKey('numbers-as'),
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment(
                                value: NumbersAs.c,
                                label: Text('Read as C'),
                              ),
                              ButtonSegment(
                                value: NumbersAs.x,
                                label: Text('Read as X'),
                              ),
                              ButtonSegment(
                                value: NumbersAs.ask,
                                label: Text('Ask each'),
                              ),
                            ],
                            selected: {_numbers},
                            onSelectionChanged: (value) {
                              _numbers = value.single;
                              _read();
                            },
                          ),
                          const SizedBox(height: PasSpacing.compact),
                          Text(
                            'Change any one later by tapping it.',
                            style: PasTypography.caption.copyWith(
                              color: colors.conclusionText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
              if (!_fromShare &&
                  preview.protocols.any((p) => p.lines.length > 1)) ...[
                const SectionLabel('Lines'),
                CardList(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(PasSpacing.comfortable),
                      child: SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<bool>(
                          key: const ValueKey('import-lines-mode'),
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(
                              value: false,
                              label: Text('In order'),
                            ),
                            ButtonSegment(
                              value: true,
                              label: Text('Choose one'),
                            ),
                          ],
                          selected: {_chooseOne},
                          onSelectionChanged: (value) =>
                              setState(() => _chooseOne = value.single),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              ...[
                SectionLabel(
                  '${_selected.length} of ${offered.length} '
                  'protocols',
                  trailing: TextButton(
                    key: ValueKey(all ? 'select-none' : 'select-all'),
                    onPressed: () => setState(() {
                      if (all) {
                        _selected.clear();
                      } else {
                        _selected.addAll(offered);
                      }
                    }),
                    child: Text(all ? 'Select none' : 'Select all'),
                  ),
                ),
                CardList(
                  children: [
                    for (final i in offered)
                      if (_matches[i].protocol case final p)
                        _Tiles(
                          child: CheckboxListTile(
                            key: ValueKey('pick-protocol-$i'),
                            value: _selected.contains(i),
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text(
                              [p.conditions.join(', '), ?p.name].join(' · '),
                            ),
                            subtitle: Text(
                              [
                                ?_matchNote(_matches[i]),
                                protocolShape(p),
                              ].join(' · '),
                            ),
                            secondary: IconButton(
                              key: ValueKey('preview-protocol-$i'),
                              tooltip: 'Preview',
                              icon: const Icon(Icons.visibility_outlined),
                              onPressed: () =>
                                  showImportPreview(context, _matches[i]),
                            ),
                            onChanged: (on) => setState(() {
                              if (on ?? false) {
                                _selected.add(i);
                              } else {
                                _selected.remove(i);
                              }
                            }),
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _FreeLimitNote(requested: chosen.length),
              if (names.isNotEmpty) ...[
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
                ),
                const SizedBox(height: PasSpacing.compact),
                TextButton(
                  key: const ValueKey('import-later'),
                  onPressed: chosen.isEmpty || _busy ? null : _import,
                  child: const Text('Import now, decide later'),
                ),
              ] else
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
                  'Each choice applies everywhere the name is written. '
                  'Leave any for later: it shows as ? on its protocol.',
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
                            })
                              RadioListTile<String>(
                                key: ValueKey('name-${name.written}-$choice'),
                                value: choice,
                                title: Text(choice),
                              ),
                            RadioListTile<String>(
                              key: ValueKey('name-${name.written}-later'),
                              value: '',
                              title: const Text('Decide later'),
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
            onPressed: _busy ? null : _import,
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
    final pro = ref.watch(isProProvider).value ?? false;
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
