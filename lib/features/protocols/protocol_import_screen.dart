import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../application/protocol_service.dart';
import '../../application/xlsx_reader.dart';
import '../../domain/potency.dart';
import '../../domain/protocol.dart';
import '../../domain/protocol_import.dart';
import '../../domain/protocol_reimport.dart';
import '../common/widgets.dart';
import '../paywall/paywall.dart';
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
  const ProtocolImportScreen({super.key});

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

  /// The preview's protocols matched with those already kept by title: a
  /// match replaces the kept one, once the user confirms.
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
      _remembered = unsure.where(remembered.containsKey).length;
      if (first || _selected.length > preview.protocols.length) {
        _selected
          ..clear()
          ..addAll(_offered);
      }
      _stage = _Stage.preview;
    });
  }

  /// Indexes of every protocol in the file.
  List<int> get _offered => [for (var i = 0; i < _matches.length; i++) i];

  /// The user's protocols the chosen ones would replace.
  List<Protocol> get _toReplace => [
    for (final (i, m) in _matches.indexed)
      if (_selected.contains(i) && m.kind == ImportKind.replace) m.existing!,
  ];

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
    return [for (final e in counts.entries) NameToConfirm(e.key, e.value)]
      ..sort((a, b) => b.rows.compareTo(a.rows));
  }

  Future<void> _import() async {
    final protocols = [
      for (final p in applyNameChoices(_chosen, _choices))
        _chooseOne && p.lines.length > 1 ? p.copyWith(chooseOne: true) : p,
    ];
    if (protocols.isEmpty) return;
    final replacing = _toReplace;
    if (replacing.isNotEmpty && !await _confirmReplace(replacing)) return;
    if (!mounted) return;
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
      final replacedIds = {for (final p in replacing) p.id};
      final updated = added.where((p) => replacedIds.contains(p.id)).length;
      final newOnes = added.length - updated;
      showMessage(
        context,
        [
          if (newOnes > 0 || updated == 0)
            newOnes == 1
                ? 'Imported 1 protocol.'
                : 'Imported $newOnes protocols.',
          if (updated > 0) 'Replaced $updated.',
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
  String _columnsSummary() => [
    for (final (i, title) in _table!.header.indexed)
      '${title.isEmpty ? 'Column ${i + 1}' : title} → '
          '${(_columns[i] ?? ProtocolField.text).label}',
  ].join(' · ');

  /// Asks before the file replaces any of the user's protocols, listing
  /// each one on a line of its own.
  Future<bool> _confirmReplace(List<Protocol> replacing) async {
    final colors = context.pasColors;
    final n = replacing.length;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog.adaptive(
        title: Text(
          n == 1
              ? 'Replace 1 of your protocols?'
              : 'Replace $n of your protocols?',
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280),
          child: SingleChildScrollView(
            child: Column(
              key: const ValueKey('replace-list'),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                for (final p in replacing)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '•  ',
                          style: PasTypography.bodyStandard.copyWith(
                            color: colors.conclusionText,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            _titleOf(p),
                            style: PasTypography.bodyStandard.copyWith(
                              color: colors.evidenceText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 10),
                Text(
                  'The file’s version replaces yours, including changes made '
                  'in Aurum. Your tags are kept.',
                  style: PasTypography.bodySmall.copyWith(
                    color: colors.conclusionText,
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            key: const ValueKey('replace-back'),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Go back'),
          ),
          TextButton(
            key: const ValueKey('replace-confirm'),
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: context.pasColors.destructiveAction,
            ),
            child: const Text('Replace'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  static String _titleOf(Protocol p) =>
      [p.conditions.join(', '), ?p.name].join(' · ');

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
          _Stage.names => 'Check names',
        }),
        leading: _stage == _Stage.file
            ? CloseButton(onPressed: () => Navigator.of(context).pop())
            : BackButton(onPressed: _back),
      ),
      body: SafeArea(
        child: switch (_stage) {
          _Stage.file => _file(context),
          _Stage.paste => _pasteView(context),
          _Stage.columns => _columnsView(context),
          _Stage.preview => _previewView(context),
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
    final replaces = [
      for (final i in _selected)
        if (_matches[i].kind == ImportKind.replace) i,
    ].length;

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
                  'Your text is kept exactly as written. Aurum only finds '
                  'the remedies in it.',
                  style: PasTypography.bodySmall.copyWith(
                    color: colors.conclusionText,
                  ),
                ),
              ),
              if (!_pasted)
                SectionLabel(
                  'Columns',
                  trailing: TextButton(
                    key: const ValueKey('change-columns'),
                    onPressed: () => setState(() => _stage = _Stage.columns),
                    child: const Text('Change'),
                  ),
                ),
              if (!_pasted)
                CardList(
                  children: [
                    Padding(
                      key: const ValueKey('columns-summary'),
                      padding: const EdgeInsets.all(PasSpacing.comfortable),
                      child: Text(
                        _columnsSummary(),
                        style: PasTypography.bodySmall.copyWith(
                          color: colors.evidenceText,
                        ),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: PasSpacing.compact),
              CardList(
                key: const ValueKey('import-counts'),
                children: [
                  count('$remedies', 'remedies found', 'Shown under your text'),
                  if (names.isNotEmpty)
                    count(
                      '${names.length}',
                      names.length == 1
                          ? 'name to confirm'
                          : 'names to confirm',
                      'Asked once each, or later on the protocol',
                    ),
                  if (_remembered > 0)
                    count(
                      '$_remembered',
                      _remembered == 1
                          ? 'name settled as before'
                          : 'names settled as before',
                      'As you chose last time. Tap a remedy to change it.',
                    ),
                  if (replaces > 0)
                    count(
                      '$replaces',
                      'to replace yours',
                      'Same name as one in Aurum. Untick any to keep yours.',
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
              if (preview.protocols.any((p) => p.lines.length > 1)) ...[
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
                                if (_matches[i].kind == ImportKind.replace)
                                  'Replaces yours',
                                protocolShape(p),
                              ].join(' · '),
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
              if (names.isNotEmpty) ...[
                MainButton(
                  key: const ValueKey('check-names'),
                  onPressed: chosen.isEmpty
                      ? null
                      : () => setState(() => _stage = _Stage.names),
                  child: Text(
                    names.length == 1
                        ? 'Check 1 name'
                        : 'Check ${names.length} names',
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
