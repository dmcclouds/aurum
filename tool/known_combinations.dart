// Writes lib/domain/known_combinations.dart from tool/combinations_fda.json
// (see tool/fetch_combinations.py). Run from the repository root:
//   dart run tool/known_combinations.dart
//
// Each listing (one NDC product code) has two records of what is in it:
// the FDA's structured list and the label's Active ingredients text. A
// formula is written only where the two agree: the same remedies, and
// each structured potency among the label's. The potencies written are
// the label's, so a remedy at two potencies (Valeriana officinalis 6X and
// 15X) keeps both. A listing where they disagree is left out and
// reported, unless [_reviewed] settles it from the label by hand.
import 'dart:convert';
import 'dart:io';

import 'package:aurum/domain/fda_names.dart';
import 'package:aurum/domain/ndc_lookup.dart';
import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/remedy_catalog.dart';
import 'package:aurum/domain/remedy_matcher.dart';
import 'package:aurum/domain/text_normalize.dart';

/// How each maker writes the name, where the FDA listing differs.
const _displayNames = {
  'Coldcalm': 'ColdCalm',
  'Calms Forte': 'Calms Forté',
  'Sniffles N Sneezes 4 Kids': "Sniffles 'n Sneezes 4 Kids",
  'Hylands Naturals Earache Drops': 'Earache Drops',
  'Cold and Cough 4 Kids': "Cold 'n Cough 4 Kids",
};

/// Listings settled by hand, by NDC product code: the remedies and
/// potencies exactly as the label's Active ingredients text gives them,
/// where the structured list disagrees with it or the text is not one a
/// reader can take apart. Each says why.
const _reviewed = <String, List<(String, String)>>{};

/// Listings where the label and the structured list disagree and the label
/// was chosen, after review (December 2026): what the label prints is
/// written, as long as every name and potency on it reads. A name printed
/// as a genus alone takes the one species of it the structured list gives.
const _labelWins = {
  '54973-3014', // Hyland's Nerve Tonic: Ferrum phosphoricum
  '54973-3012', // Hyland's Seasonal Allergy Relief: Luffa operculata 12X
  '51885-9487', // Heel Traumeel ointment: MT
  '51885-9489', // Heel Zeel: Symphytum officinale 8X
  '62795-1034', // MediNatura T-Relief tablets: Aconitum 3X
  '62795-7005', // MediNatura T-Relief gel: Ruta 4X
  '55714-2384', '55714-2385', // Newton Acne: Arsenicum album
  '55714-1521', '55714-1721', // Bedwetting: Rhus aromatica
  '55714-2548', '55714-2549', // Bowel - Digestive Care: Nux vomica 15X
  '55714-4840', // BronCare: 13X, Eucalyptus
  '55714-2406', '55714-2407', // Cold - Sinus: Arsenicum album 15X
  '55714-1523', '55714-1723', // Constipation: Cascara sagrada
  '55714-4751', // Diabase: Urtica urens 15X
  '55714-4860', // Digestive Care: Nux vomica 20X
  '55714-2544', '55714-2545', '55714-4835', // Food Additives: Natrum nitricum
  '55714-4805', // Heavy Metal - Amalga Detox: Argentum metallicum, Carduus 11X
  '55714-4845', // Hemorrhoids: Vipera berus 20X
  '55714-4795', // Injury - Rescue: 15X and 6X
  '55714-4801', // Poison Ivy: Anacardium occidentale
  '55714-4778', // Sinu-S: Arsenicum iodatum
  '55714-2565', // Thyroid - Adrenal: 10X
  '55714-2553', '55714-4773', // Varicose Veins: Lachesis mutus 10X
  '0220-9049', // Boiron Children Coldcalm: Apis mellifica 6C
  '54973-4126', // Hyland's Leg Cramps With Arnica: Magnesia phos, Ledum 5X
  '54973-1129', // Hyland's Nerve Tonic Stress Relief: Ferrum phosphoricum
};

/// Labels that print a remedy under a name the remedy list does not use
/// for it. Lower case, as printed, to the remedy.
const _labelNames = <String, String>{
  // Zeel prints α-Lipoicum acidum; the α does not survive the FDA's text.
  '-lipoicum acidum': 'Alpha-lipoicum acidum',
  // Hyland's Leg Cramps ointment.
  'magnesium phosphorica': 'Magnesia phosphorica',
  // Short forms and misspellings the remedy list does not read.
  'aralia quin': 'Ginseng quinquefolium',
  'gingko': 'Ginkgo biloba',
  'gingko biloba': 'Ginkgo biloba',
  'menta pip': 'Mentha piperita',
  'merc. sulph. rub': 'Cinnabaris',
  'zincum gluconium': 'Zincum gluconicum',
  'hydrofluoricum ac': 'Fluoricum acidum',
  'hura bras': 'Hura brasiliensis',
};

/// A brand as its maker writes it: "Hylands Leg Cramps With Arnica" is Leg
/// Cramps With Arnica, "Sinuscalm Allergy" is SinusCalm Allergy, "Cold N
/// Cough" is Cold 'n Cough, "Cough And Mucus" is Cough and Mucus.
String _withoutMaker(String brand, String maker) {
  var name = brand
      .replaceFirst(RegExp(r"^Hyland'?s\s+", caseSensitive: false), '')
      .replaceAll(RegExp(r'(?<=\w) N (?=\w)'), " 'n ")
      .replaceAll(RegExp(r'(?<=\w) And (?=\w)'), ' and ');
  // Boiron writes its Calm range with a capital C: SinusCalm Allergy.
  if (maker == 'Boiron') {
    name = name.replaceAllMapped(
      RegExp(r'\b([A-Z][a-z]+)calm\b'),
      (m) => '${m[1]}Calm',
    );
  }
  return name;
}

bool _isRemedyName(String name) {
  final key = compactKey(name);
  return remedyCatalog.any((n) => compactKey(n) == key) ||
      remedyOtherNames.containsKey(key);
}

void main() {
  final raw =
      jsonDecode(File('tool/combinations_fda.json').readAsStringSync())
          as List<Object?>;
  final report = StringBuffer();
  final unknown = <String>{};
  var held = 0, listings = 0;
  final out = StringBuffer()
    ..writeln('// Generated by tool/known_combinations.dart from the FDA NDC')
    ..writeln('// directory and label texts (tool/fetch_combinations.py). Do')
    ..writeln('// not edit by hand.')
    ..writeln()
    ..writeln("import 'combination_directory.dart';")
    ..writeln()
    ..writeln('/// Well-known combination products and their contents.')
    ..writeln('const knownCombinations = <KnownCombination>[');
  var entries = 0;
  final split = <String>[];
  for (final entry in raw.cast<Map<String, Object?>>()) {
    final brand = entry['brand']! as String;
    final maker = entry['maker']! as String;
    final name = _displayNames[brand] ?? _withoutMaker(brand, maker);
    // A single remedy the FDA lists as several substances (Influenzinum
    // as its strains, Proteus as its species): its label names one remedy,
    // and it is no combination.
    if (_isRemedyName(name)) {
      report.writeln('$maker $name: a single remedy, left out.');
      continue;
    }

    // One entry per formula: listings with the same contents share it,
    // with each form and NDC they come as.
    final variants =
        <String, (List<String>, List<String>, List<(String, String)>)>{};
    for (final listing
        in (entry['listings']! as List<Object?>).cast<Map<String, Object?>>()) {
      listings++;
      final ndc = listing['ndc']! as String;
      final form = formFromFdaDosage(listing['form'] as String?);
      final structured = [
        for (final pair in (listing['structured']! as List<Object?>))
          if (pair case [final String fdaName, final String strength])
            (remedyNameFromFda(fdaName), potencyFromFdaStrength(strength)),
      ];
      final label = listing['label'] as String?;
      final reviewed = _reviewed[ndc];
      List<(String, String)>? ingredients;
      if (reviewed != null) {
        ingredients = reviewed;
      } else {
        final problems = <String>[];
        ingredients = _agreed(
          structured,
          label,
          problems,
          labelWins: _labelWins.contains(ndc),
        );
        if (ingredients == null) {
          held++;
          report
            ..writeln('$maker $name · $ndc ${listing['form']}')
            ..writeln('  ${problems.join('\n  ')}')
            ..writeln('  label: $label')
            ..writeln(
              '  structured: ${structured.map((s) => '${s.$1} ${s.$2?.label}').join(', ')}',
            );
          continue;
        }
      }
      for (final (remedy, _) in ingredients) {
        if (!remedyCatalog.contains(remedy)) unknown.add('$remedy ($ndc)');
      }
      final key = ingredients.map((i) => '${i.$1}|${i.$2}').join(';');
      final variant = variants.putIfAbsent(
        key,
        () => (<String>[], <String>[], ingredients!),
      );
      if (form != null && !variant.$1.contains(form)) variant.$1.add(form);
      variant.$2.add(ndc);
    }
    if (variants.length > 1) split.add('$name (${variants.length})');

    // Pellets and tablets first: the form most people keep is the default
    // when the form is not known.
    final ordered = variants.values.toList()
      ..sort((a, b) => _formRank(a.$1).compareTo(_formRank(b.$1)));
    for (final (forms, ndcs, ingredients) in ordered) {
      entries++;
      out
        ..writeln('  KnownCombination(')
        ..writeln('    name: ${_quote(name)},')
        ..writeln('    maker: ${_quote(maker)},');
      if (forms.isNotEmpty) {
        out
          ..writeln('    form: ${_quote(forms.first)},')
          ..writeln('    forms: [${forms.map(_quote).join(', ')}],');
      }
      out
        ..writeln('    ndcs: [${ndcs.map(_quote).join(', ')}],')
        ..writeln('    ingredients: [');
      for (final (remedy, potency) in ingredients) {
        out.writeln('      (${_quote(remedy)}, ${_quote(potency)}),');
      }
      out
        ..writeln('    ],')
        ..writeln('  ),');
    }
  }
  out.writeln('];');
  File('lib/domain/known_combinations.dart').writeAsStringSync(out.toString());
  File('tool/combinations_held.txt').writeAsStringSync(report.toString());
  stdout
    ..writeln(
      '${raw.length} products, $listings listings: $entries formulas '
      'written, $held listings held (tool/combinations_held.txt).',
    )
    ..writeln('More than one formula: ${split.join(', ')}');
  if (unknown.isNotEmpty) {
    stdout.writeln('Not in the remedy list:\n  ${unknown.join('\n  ')}');
  }
}

int _formRank(List<String> forms) {
  final words = forms.join(' ').toLowerCase();
  return words.contains('pellet') || words.contains('tablet') ? 0 : 1;
}

/// The formula both records give, A to Z, each remedy at every potency its
/// label prints; or null, with [problems] saying why not.
List<(String, String)>? _agreed(
  List<(String, Potency?)> structured,
  String? label,
  List<String> problems, {
  bool labelWins = false,
}) {
  if (label == null) {
    problems.add('No label text.');
    return null;
  }
  final names = {for (final (name, _) in structured) name};
  final printed = <String, Set<String>>{};
  final read = readLabelIngredients(label, names, problems, printed: printed);
  if (read == null) return null;
  final disagreements = <String>[];
  // A genus printed alone ("Echinacea"): the one species of it the
  // structured list gives, when the label is chosen.
  if (labelWins) {
    for (final genus in read.keys.where((n) => n.startsWith('?')).toList()) {
      final word = genus.substring(1).toLowerCase();
      final species = names
          .difference(read.keys.toSet())
          .where((n) => n.toLowerCase().split(' ').first == word)
          .toList();
      if (species.length != 1) continue;
      read[species.single] = read.remove(genus)!;
      printed[species.single] = printed.remove(genus) ?? {};
      disagreements.add('Genus read as ${species.single}');
    }
  }
  for (final name in names.difference(read.keys.toSet())) {
    disagreements.add('Structured only: $name');
  }
  for (final name in read.keys.toSet().difference(names)) {
    (name.startsWith('?') ? problems : disagreements).add(
      'Label only: $name ${read[name]!.map((p) => p.label)} '
      'printed "${printed[name]!.join('", "')}"',
    );
  }
  // A number printed with no scale takes the scale the structured list
  // gives that number for the remedy; otherwise it cannot be read.
  for (final MapEntry(key: name, value: potencies) in read.entries) {
    for (final bare in potencies.where((p) => p.value < 0).toList()) {
      final scaled = structured
          .where((s) => s.$1 == name && s.$2?.value == -bare.value)
          .map((s) => s.$2!)
          .firstOrNull;
      potencies.remove(bare);
      if (scaled == null) {
        problems.add('Potency with no scale: $name ${-bare.value}');
      } else if (!potencies.contains(scaled)) {
        potencies.add(scaled);
      }
    }
    potencies.sort((a, b) => a.dilutionExponent.compareTo(b.dilutionExponent));
  }
  for (final (name, potency) in structured) {
    final printed = read[name];
    if (printed == null) continue;
    if (potency == null) {
      disagreements.add('No structured potency: $name');
    } else if (!printed.contains(potency)) {
      disagreements.add(
        'Potency differs: $name ${potency.label} structured, '
        '${printed.map((p) => p.label).join(', ')} on the label',
      );
    }
  }
  if (!labelWins) problems.addAll(disagreements);
  if (problems.isNotEmpty) return null;
  final sorted = read.keys.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return [
    for (final name in sorted)
      for (final potency in read[name]!) (name, potency.label),
  ];
}

/// A potency as labels print it: 6X, 15x, 30C, 12 CH, 3 DH. A letter may
/// come right before it ("montana10X"), or a dot ("carb.15x"), but not
/// part of a decimal ("0.15"); none may follow.
final _potency = RegExp(
  r'(?<![0-9])(?<!\d\.)(?:(\d+(?:\.\d+)?)\s?(CH|DH|CK|X|C|K|M|D)(?![A-Za-z0-9])'
  r'|\b(MT|Ø)\b'
  r'|(\d+)(?=\s*(?:[,;]|\.(?:\s|$)|$)))',
  caseSensitive: false,
);

/// The label's remedies, each with every potency printed for it, in the
/// order printed; or null, with [problems], when a name cannot be read.
/// [structured] are the remedies the structured list names: a printed
/// name is read as one of them first.
Map<String, List<Potency>>? readLabelIngredients(
  String label,
  Set<String> structured,
  List<String> problems, {
  Map<String, Set<String>>? printed,
}) {
  final text = label
      // The explanation of HPUS, wherever it is printed.
      .replaceAll(
        RegExp(
          r'(The (letters|designation) )?["“”]?HPUS["“”]? '
          r'(indicates?|are|is|means)[^.]*?(United States|U\.S\.)\.?',
          caseSensitive: false,
        ),
        ' ',
      )
      // Innermost first, so one left open ("(12.35 mg Rumex crispus 6C
      // HPUS (12.35 mg)") loses only its own bracket, not the next remedy.
      .replaceAll(RegExp(r'\([^()]*\)'), ' ')
      .replaceAll(RegExp(r'[()]'), ' ')
      // HPUS ends a remedy's entry, so a number before it with no scale
      // ("Rumex crispus 6 HPUS") is still read as its potency.
      .replaceAll(RegExp(r'\bHPUS\b'), ',')
      // Headings, however many: Similasan prints one per remedy.
      .replaceAll(
        RegExp(
          r'(OTC\s*-\s*)?active ingredi?e?nts?( section)?|\bpurpose\b',
          caseSensitive: false,
        ),
        ' ',
      );

  final read = <String, List<Potency>>{};
  String? last;
  var start = 0;
  for (final match in _potency.allMatches(text)) {
    final chunk = _nameChunk(text.substring(start, match.start));
    start = match.end;
    // A number with no scale ("Nux vom. 15,"): kept apart, to take the
    // scale the structured list gives that number, if it gives one.
    final number = match[4];
    final potency = number != null
        ? Potency(PotencyScale.decimal, -int.parse(number))
        : match[3] != null
        ? Potency.motherTincture
        : Potency.tryParse('${match[1]}${match[2]!.toUpperCase()}');
    if (potency == null) {
      problems.add('Unread potency: ${match[0]}');
      return null;
    }
    String? name;
    if (chunk.isEmpty) {
      // "Arnica montana 4X, 10X": another potency of the same remedy.
      name = last;
    } else {
      name = _readName(chunk, structured);
    }
    if (name == null) {
      problems.add('Potency with no name: ${potency.label}');
      return null;
    }
    if (chunk.isNotEmpty) printed?.putIfAbsent(name, () => {}).add(chunk);
    final potencies = read.putIfAbsent(name, () => []);
    if (!potencies.contains(potency)) potencies.add(potency);
    last = name;
  }
  if (read.isEmpty) {
    problems.add('No potencies on the label.');
    return null;
  }
  for (final potencies in read.values) {
    potencies.sort((a, b) => a.dilutionExponent.compareTo(b.dilutionExponent));
  }
  return read;
}

/// The remedy [chunk] names. In order: a name settled in [_labelNames];
/// the matcher's reading when the structured list has it too; a short
/// form ("Sulphur iod", "Juniperus com") that spells out one structured
/// name word by word; the matcher's reading anyway (reported as on the
/// label only); one of the matcher's choices when only it is structured
/// ("Pulsatilla"); else the chunk as printed, marked with "?". The last
/// words of [chunk] are tried too, as a purpose may come before the name.
String _readName(String chunk, Set<String> structured) {
  final words = chunk.split(' ');
  // Purpose or heading words before the name ("ear pain Pulsatilla"):
  // the shortest ending that reads as a remedy, when the whole does not.
  // Agreeing with the structured list first, whole then endings; then
  // the remedy list's own reading, reported as on the label only.
  for (var k = words.length; k >= 1; k--) {
    final read = _readWords(words.sublist(words.length - k), structured);
    if (read != null && structured.contains(read)) return read;
  }
  return _readWords(words, structured) ?? '?$chunk';
}

String? _readWords(List<String> words, Set<String> structured) {
  final chunk = words.join(' ');
  for (var k = words.length; k >= 1; k--) {
    final tail = words.sublist(words.length - k).join(' ').toLowerCase();
    final settled = _labelNames[tail];
    if (settled != null) return settled;
  }
  final found = matchRemedyLine(chunk, owned: structured);
  final clear = found?.name;
  // The matcher counts the structured names as known, so their first
  // word alone matches them ("Hura bras." as Hura crepitans): taken only
  // when the remedy list reads it the same without them, or every printed
  // word fits the name.
  if (clear != null &&
      structured.contains(clear) &&
      (matchRemedyLine(chunk)?.name == clear || _partOf(words, clear))) {
    return clear;
  }
  for (var k = words.length; k >= 1; k--) {
    final tail = words.sublist(words.length - k);
    final spelled = structured.where((name) => _spells(tail, name)).toList();
    if (spelled.length == 1) return spelled.single;
  }
  // A name in part, every printed word the start of one of its words:
  // "Drosera" for Drosera anglica, "Angelica sin." for Angelica sinensis.
  // Not "Hura bras.": bras is no part of Hura crepitans.
  final partly = structured.where((name) => _partOf(words, name)).toList();
  if (partly.length == 1) return partly.single;
  return clear;
}

/// Whether each of [printed] starts a word of [name], the first its first.
bool _partOf(List<String> printed, String name) {
  final full = name.toLowerCase().split(' ');
  final cleaned = [
    for (final w in printed)
      if (w.toLowerCase().replaceAll(RegExp(r'[^a-z-]'), '') case final c
          when c.isNotEmpty)
        c,
  ];
  if (cleaned.isEmpty || cleaned.length > full.length) return false;
  if (!full.first.startsWith(cleaned.first)) return false;
  return cleaned.every((w) => full.any((f) => f.startsWith(w)));
}

/// Whether [printed] are the starts of [name]'s words, in order, every
/// word of it: "Juniperus com" spells Juniperus communis; "Sulphur" alone
/// does not spell Sulphur iodatum.
bool _spells(List<String> printed, String name) {
  final full = name.toLowerCase().split(' ');
  if (printed.length != full.length) return false;
  for (var i = 0; i < full.length; i++) {
    final word = printed[i].toLowerCase().replaceAll(RegExp(r'[^a-z-]'), '');
    if (word.isEmpty || !full[i].startsWith(word)) return false;
  }
  return true;
}

/// The words between one potency and the next, without amounts, purposes
/// and joining words: "0.3g, *Cartilago suis" → "Cartilago suis".
String _nameChunk(String between) {
  var text = between
      // Amounts after a potency: 0.3g, 150mg, 42%, 1 mL.
      .replaceAll(
        RegExp(r'\b\d+(\.\d+)?\s?(mg|g|ml|mcg|%)', caseSensitive: false),
        ' ',
      )
      .replaceAll(RegExp(r'\d+(\.\d+)?\s?%'), ' ');
  // A purpose printed after dots ("....Reduces joint pain *Arnica"):
  // the name is what follows the last star, or the last dots.
  if (text.contains('.....')) {
    text = text.substring(text.lastIndexOf('.....') + 5);
    final star = text.lastIndexOf('*');
    if (star >= 0) text = text.substring(star + 1);
  }
  text = text
      .replaceAll(
        RegExp(
          r'\b(equal parts of|each \d* ?\w* contains|contains|and|each|'
          r'organic|wild-harvested|wild harvest|purpose|section)\b',
          caseSensitive: false,
        ),
        ' ',
      )
      .replaceAll(RegExp(r'[*:;,_]'), ' ')
      .replaceAll(RegExp(r'^[\s.]+|[\s.]+$'), '')
      .replaceAll(RegExp(r'\s+'), ' ');
  return text.trim();
}

String _quote(String text) => text.contains("'") ? '"$text"' : "'$text'";
