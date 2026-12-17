import 'package:meta/meta.dart';

import 'guide.dart';
import 'protocol.dart';
import 'text_normalize.dart';

/// What a search of the user's protocols found: those matching every word
/// typed, then close matches (a typo, another form of a word, or a word
/// that means much the same), best first.
///
/// Only the user's own protocols are searched. Nothing is suggested: the
/// related words are plain search vocabulary (everyday words and their
/// medical names), never remedies or advice.
@immutable
class ProtocolSearch {
  const ProtocolSearch(this.matches, this.close);

  final List<Protocol> matches;
  final List<Protocol> close;
}

/// Other names for what [p] is for: its own and those of every protocol in
/// [all] for the same condition, each once. Other names belong to the
/// condition: "Coryza" on one Colds protocol finds every Colds protocol.
List<String> alsoCalledFor(Protocol p, Iterable<Protocol> all) =>
    alsoCalledForConditions(p.conditions, [p, ...all]);

/// Other names for [conditions], from every protocol in [all] for any of
/// them, each once, in order.
List<String> alsoCalledForConditions(
  List<String> conditions,
  Iterable<Protocol> all,
) {
  final mine = {for (final c in conditions) _normName(c)};
  final seen = <String>{};
  return [
    for (final other in all)
      if (other.conditions.any((c) => mine.contains(_normName(c))))
        for (final name in other.alsoCalled)
          if (seen.add(_normName(name))) name,
  ];
}

/// Whether [a] and [b] are for the same condition, so share other names.
bool sameCondition(Protocol a, Protocol b) {
  final mine = {for (final c in a.conditions) _normName(c)};
  return b.conditions.any((c) => mine.contains(_normName(c)));
}

String _normName(String s) => s.trim().toLowerCase();

ProtocolSearch searchProtocols(List<Protocol> protocols, String query) {
  final (matches, close) = _search(
    protocols,
    query,
    (protocol) => _wordsOf(protocol, alsoCalledFor(protocol, protocols)),
  );
  return ProtocolSearch(matches, close);
}

/// What a search of the user's guides found, as [ProtocolSearch]: every
/// word typed found in what they ask, their answers, where they lead
/// (remedies, a condition, notes), title and tags; then close matches.
@immutable
class GuideSearch {
  const GuideSearch(this.matches, this.close);

  final List<Guide> matches;
  final List<Guide> close;
}

GuideSearch searchGuides(List<Guide> guides, String query) {
  final (matches, close) = _search(guides, query, guideWords);
  return GuideSearch(matches, close);
}

/// Every word of [g] that search looks through.
List<String> guideWords(Guide g) => wordsOf(
  [
    g.title,
    ...g.tags,
    for (final q in g.questions) ...[
      q.text,
      ?q.hint,
      for (final a in q.answers) a.label,
    ],
    for (final e in g.endings) ...[
      ?e.title,
      ...e.conditions,
      ?e.note,
      for (final line in e.groups) ...[
        ?line.note,
        for (final step in line.steps) ...[
          ?step.onlyIf,
          for (final remedy in step.remedies) ...[remedy.label, remedy.written],
        ],
      ],
    ],
  ].join(' '),
);

(List<T>, List<T>) _search<T>(
  List<T> items,
  String query,
  List<String> Function(T) wordsOfItem,
) {
  final terms = wordsOf(query).where((w) => !_stopWords.contains(w)).toList();
  if (terms.isEmpty) return (items, <T>[]);
  final stems = terms.map(_stem).toList();
  final groups = _groupsFor(stems);

  final matches = <T>[];
  final close = <(T, double)>[];
  for (final item in items) {
    final words = wordsOfItem(item);
    var all = true;
    var score = 0.0;
    var covered = 0;
    for (final stem in stems) {
      final s = _bestMatch(stem, words);
      if (s < 3) all = false;
      if (s > 0) covered++;
      score += s;
    }
    if (all) {
      matches.add(item);
      continue;
    }
    // Words that mean much the same: "muscle aches" finds "sore muscles".
    for (final group in groups) {
      if (group.any((phrase) => _contains(words, phrase))) {
        score += 2.5;
        covered = stems.length;
      }
    }
    if (covered == stems.length && score > 0) close.add((item, score));
  }
  close.sort((a, b) => b.$2.compareTo(a.$2));
  return (matches, [for (final (p, _) in close) p]);
}

/// What [p] is about, briefly, for comparing meaning on the device: what
/// it is for, its name and tags, line headings, and the start of its notes.
String meaningText(Protocol p, {List<String>? alsoCalled}) {
  final notes = p.notes ?? '';
  return [
    p.conditions.join(', '),
    ...alsoCalled ?? p.alsoCalled,
    ?p.name,
    ...p.tags,
    for (final line in p.lines) ?line.label,
    if (notes.isNotEmpty) notes.length > 160 ? notes.substring(0, 160) : notes,
  ].join('. ');
}

/// The protocols nearest in meaning, from [distances] (one per protocol,
/// as [meaningText]): those within [within], nearest first, at most
/// [limit]. Used only when words found nothing.
List<Protocol> nearestInMeaning(
  List<Protocol> protocols,
  List<double> distances, {
  double within = 0.85,
  int limit = 5,
}) {
  final pairs = [
    for (final (i, p) in protocols.indexed)
      if (i < distances.length && distances[i] <= within) (p, distances[i]),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  return [for (final (p, _) in pairs.take(limit)) p];
}

/// 3: a word starting with the term (or its stem); 1.5: one typo away.
double _bestMatch(String stem, List<String> words) {
  var best = 0.0;
  for (final word in words) {
    if (word.startsWith(stem) || _stem(word) == stem) return 3;
    if (stem.length >= 4 && (isTypo(stem, _stem(word)) || isTypo(stem, word))) {
      best = 1.5;
    }
  }
  return best;
}

/// Whether [words] hold every word of [phrase], in any form.
/// A short word ("flu") must be the whole word, never the start of one
/// ("fluids").
bool _contains(List<String> words, List<String> phrase) => phrase.every(
  (p) => words.any((w) => _stem(w) == p || (p.length > 3 && w.startsWith(p))),
);

/// The related phrases (as stems) for what was typed: every group with a
/// phrase whose words were all typed.
List<List<List<String>>> _groupsFor(List<String> stems) {
  bool typed(String p) =>
      stems.any((s) => s == p || (p.length >= 5 && isTypo(s, p)));
  return [
    for (final group in _relatedStems)
      if (group.any((phrase) => phrase.every(typed))) group,
  ];
}

List<String> _wordsOf(Protocol p, List<String> alsoCalled) => wordsOf(
  [
    ...p.conditions,
    ...alsoCalled,
    ?p.name,
    ?p.source,
    ...p.tags,
    ?p.notes,
    for (final line in p.lines) ...[
      ?line.label,
      ?line.note,
      for (final step in line.steps) ...[
        ?step.frequency,
        ?step.dose,
        ?step.onlyIf,
        ?step.note,
        for (final remedy in step.remedies) ...[remedy.label, remedy.written],
      ],
    ],
  ].join(' '),
);

/// A light stem, enough for search: aches, aching, ached → ach.
String _stem(String word) {
  if (word.length <= 3) return word;
  for (final (suffix, keep) in const [
    ('ies', 'y'),
    ('ing', ''),
    ('ed', ''),
    ('es', ''),
    ('s', ''),
    ('e', ''),
    ('y', ''),
  ]) {
    if (word.endsWith(suffix) && word.length - suffix.length >= 3) {
      return word.substring(0, word.length - suffix.length) + keep;
    }
  }
  return word;
}

const _stopWords = {'a', 'an', 'the', 'for', 'of', 'and', 'or', 'with', 'my'};

/// Groups of words that mean much the same, for search only: everyday
/// words with their medical names. Never remedies.
const _related = <List<String>>[
  [
    'muscle ache',
    'sore muscle',
    'muscle pain',
    'myalgia',
    'stiffness',
    'stiff',
    'overexertion',
    'overuse',
    'muscle strain',
  ],
  ['bruise', 'bruising', 'contusion', 'black eye'],
  ['sprain', 'strain', 'twisted ankle', 'ligament'],
  ['injury', 'trauma', 'fall', 'accident', 'shock'],
  ['cut', 'wound', 'laceration', 'graze', 'scrape'],
  ['burn', 'scald', 'sunburn'],
  ['bite', 'sting', 'insect', 'bee', 'wasp', 'mosquito'],
  ['fever', 'temperature', 'pyrexia', 'feverish', 'chills'],
  [
    'cold',
    'common cold',
    'coryza',
    'runny nose',
    'stuffy nose',
    'congestion',
    'sneezing',
  ],
  ['flu', 'influenza', 'grippe'],
  ['cough', 'tussis', 'croup', 'bronchitis', 'chesty'],
  [
    'sore throat',
    'throat',
    'pharyngitis',
    'tonsillitis',
    'tonsils',
    'laryngitis',
    'hoarse',
    'hoarseness',
  ],
  ['earache', 'ear ache', 'ear pain', 'otitis', 'ear infection'],
  ['headache', 'head ache', 'head pain', 'cephalalgia', 'migraine'],
  ['toothache', 'tooth ache', 'teething', 'dental'],
  [
    'stomach ache',
    'stomach',
    'tummy',
    'belly',
    'abdominal pain',
    'abdomen',
    'colic',
    'cramps',
    'indigestion',
    'dyspepsia',
  ],
  [
    'nausea',
    'nauseous',
    'vomiting',
    'sick',
    'queasy',
    'travel sickness',
    'motion sickness',
    'seasickness',
  ],
  ['diarrhoea', 'diarrhea', 'loose stools', 'upset stomach', 'food poisoning'],
  ['constipation', 'constipated'],
  ['heartburn', 'reflux', 'indigestion'],
  ['sleep', 'insomnia', 'sleeplessness', 'sleepless', 'restless'],
  [
    'anxiety',
    'anxious',
    'nerves',
    'nervous',
    'worry',
    'fear',
    'panic',
    'stage fright',
  ],
  ['grief', 'bereavement', 'sadness'],
  ['jet lag', 'jetlag', 'travel'],
  ['hay fever', 'allergy', 'allergies', 'allergic', 'rhinitis', 'pollen'],
  [
    'rash',
    'hives',
    'urticaria',
    'eczema',
    'itch',
    'itching',
    'itchy',
    'dermatitis',
  ],
  ['eye', 'eyes', 'conjunctivitis', 'pink eye', 'sore eyes'],
  ['back pain', 'backache', 'back ache', 'lumbago', 'sciatica'],
  ['joint pain', 'joints', 'arthritis', 'rheumatism', 'rheumatic'],
  [
    'period pain',
    'menstrual',
    'dysmenorrhoea',
    'dysmenorrhea',
    'cramps',
    'pms',
  ],
  ['surgery', 'operation', 'post-operative', 'dental surgery'],
  ['exhaustion', 'fatigue', 'tired', 'tiredness', 'weakness', 'convalescence'],
  ['chickenpox', 'chicken pox', 'varicella'],
  ['measles', 'mumps', 'rubella'],
  ['sinus', 'sinusitis', 'sinuses', 'catarrh'],
  ['bladder', 'cystitis', 'urinary'],
];

/// [_related] with each phrase as the stems of its words.
final _relatedStems = [
  for (final group in _related)
    [
      for (final phrase in group) [for (final w in wordsOf(phrase)) _stem(w)],
    ],
];
