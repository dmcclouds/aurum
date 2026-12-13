import 'package:veralume_domain/domain/observation/name_catalog.dart';

import 'text_normalize.dart';

/// The remedy names Aurum suggests while typing.
///
/// A spelling aid, never a recommendation and never a restriction: a name
/// that is not here is typed and saved exactly as written. There is nothing
/// here about what a remedy is for, by design.
///
/// Built from VeraLume's own [remedyNameCatalog] so both apps spell every
/// shared remedy identically (which is what lets VeraLume match an owned
/// remedy later), plus remedies a dispensary commonly holds that VeraLume's
/// shorter list leaves out.
final List<String> remedyCatalog = List.unmodifiable(
  ({...remedyNameCatalog, ..._aurumAdditions}.toList()..sort()),
);

const _aurumAdditions = <String>[
  'Abrotanum',
  'Agnus castus',
  'Ailanthus glandulosa',
  'Ammonium carbonicum',
  'Ammonium muriaticum',
  'Arum triphyllum',
  'Asafoetida',
  'Avena sativa',
  'Bacillinum',
  'Badiaga',
  'Benzoicum acidum',
  'Bovista',
  'Bromium',
  'Bufo rana',
  'Calcarea iodata',
  'Calcarea sulphurica',
  'Cannabis indica',
  'Carbolicum acidum',
  'Cedron',
  'Chininum sulphuricum',
  'Cistus canadensis',
  'Clematis erecta',
  'Crataegus oxyacantha',
  'Croton tiglium',
  'Echinacea angustifolia',
  'Elaps corallinus',
  'Fluoricum acidum',
  'Formica rufa',
  'Hekla lava',
  'Histaminum',
  'Iris versicolor',
  'Kali iodatum',
  'Kalmia latifolia',
  'Lac caninum',
  'Lac defloratum',
  'Lathyrus sativus',
  'Magnesia muriatica',
  'Mercurius dulcis',
  'Moschus',
  'Murex purpurea',
  'Naja tripudians',
  'Oleander',
  'Oxalicum acidum',
  'Paeonia officinalis',
  'Passiflora incarnata',
  'Plantago major',
  'Prunus spinosa',
  'Ratanhia',
  'Rheum',
  'Robinia',
  'Sanicula aqua',
  'Scutellaria lateriflora',
  'Selenium',
  'Senega',
  'Solidago virgaurea',
  'Squilla maritima',
  'Sticta pulmonaria',
  'Strontium carbonicum',
  'Syphilinum',
  'Taraxacum officinale',
  'Teucrium marum',
  'Theridion',
  'Trillium pendulum',
  'Valeriana officinalis',
  'Viburnum opulus',
  'Zingiber officinale',
];

/// Standard repertory abbreviations, keyed by [compactKey], each resolving to
/// one full name in [remedyCatalog].
///
/// Abbreviations are typing shortcuts only: what is stored is always the full
/// name, so "Arn." and "Arnica montana" can never become two remedies.
const remedyAbbreviations = <String, String>{
  'acon': 'Aconitum napellus',
  'aesc': 'Aesculus hippocastanum',
  'aeth': 'Aethusa cynapium',
  'agar': 'Agaricus muscarius',
  'agn': 'Agnus castus',
  'allc': 'Allium cepa',
  'alum': 'Alumina',
  'ambr': 'Ambra grisea',
  'anac': 'Anacardium orientale',
  'antc': 'Antimonium crudum',
  'antt': 'Antimonium tartaricum',
  'apis': 'Apis mellifica',
  'argn': 'Argentum nitricum',
  'arn': 'Arnica montana',
  'ars': 'Arsenicum album',
  'arsi': 'Arsenicum iodatum',
  'aur': 'Aurum metallicum',
  'bapt': 'Baptisia tinctoria',
  'barc': 'Baryta carbonica',
  'bell': 'Belladonna',
  'bellp': 'Bellis perennis',
  'berb': 'Berberis vulgaris',
  'bor': 'Borax',
  'bry': 'Bryonia alba',
  'cact': 'Cactus grandiflorus',
  'calc': 'Calcarea carbonica',
  'calcc': 'Calcarea carbonica',
  'calcf': 'Calcarea fluorica',
  'calcp': 'Calcarea phosphorica',
  'calcs': 'Calcarea sulphurica',
  'calen': 'Calendula officinalis',
  'camph': 'Camphora',
  'canth': 'Cantharis',
  'caps': 'Capsicum annuum',
  'carban': 'Carbo animalis',
  'carbv': 'Carbo vegetabilis',
  'carc': 'Carcinosin',
  'caul': 'Caulophyllum thalictroides',
  'caust': 'Causticum',
  'cham': 'Chamomilla',
  'chel': 'Chelidonium majus',
  'chin': 'China officinalis',
  'cic': 'Cicuta virosa',
  'cimic': 'Cimicifuga racemosa',
  'cina': 'Cina',
  'cocc': 'Cocculus indicus',
  'coff': 'Coffea cruda',
  'colch': 'Colchicum autumnale',
  'coloc': 'Colocynthis',
  'con': 'Conium maculatum',
  'croth': 'Crotalus horridus',
  'cupr': 'Cuprum metallicum',
  'cycl': 'Cyclamen europaeum',
  'dig': 'Digitalis purpurea',
  'dros': 'Drosera rotundifolia',
  'dulc': 'Dulcamara',
  'equis': 'Equisetum hyemale',
  'eupper': 'Eupatorium perfoliatum',
  'euphr': 'Euphrasia officinalis',
  'ferr': 'Ferrum metallicum',
  'ferrp': 'Ferrum phosphoricum',
  'gels': 'Gelsemium sempervirens',
  'glon': 'Glonoinum',
  'graph': 'Graphites',
  'ham': 'Hamamelis virginiana',
  'hell': 'Helleborus niger',
  'hep': 'Hepar sulphuris calcareum',
  'hydr': 'Hydrastis canadensis',
  'hyos': 'Hyoscyamus niger',
  'hyper': 'Hypericum perforatum',
  'ign': 'Ignatia amara',
  'iod': 'Iodum',
  'ip': 'Ipecacuanha',
  'kalibi': 'Kali bichromicum',
  'kalic': 'Kali carbonicum',
  'kalii': 'Kali iodatum',
  'kalim': 'Kali muriaticum',
  'kalip': 'Kali phosphoricum',
  'kalis': 'Kali sulphuricum',
  'kreos': 'Kreosotum',
  'lach': 'Lachesis mutus',
  'lacc': 'Lac caninum',
  'led': 'Ledum palustre',
  'lilt': 'Lilium tigrinum',
  'lyc': 'Lycopodium clavatum',
  'magc': 'Magnesia carbonica',
  'magm': 'Magnesia muriatica',
  'magp': 'Magnesia phosphorica',
  'med': 'Medorrhinum',
  'merc': 'Mercurius solubilis',
  'mercc': 'Mercurius corrosivus',
  'mez': 'Mezereum',
  'mill': 'Millefolium',
  'natc': 'Natrum carbonicum',
  'natm': 'Natrum muriaticum',
  'natp': 'Natrum phosphoricum',
  'nats': 'Natrum sulphuricum',
  'nitac': 'Nitricum acidum',
  'nuxm': 'Nux moschata',
  'nuxv': 'Nux vomica',
  'op': 'Opium',
  'petr': 'Petroleum',
  'phac': 'Phosphoricum acidum',
  'phos': 'Phosphorus',
  'phyt': 'Phytolacca decandra',
  'picac': 'Picricum acidum',
  'plat': 'Platina',
  'plb': 'Plumbum metallicum',
  'podo': 'Podophyllum peltatum',
  'psor': 'Psorinum',
  'puls': 'Pulsatilla nigricans',
  'pyrog': 'Pyrogenium',
  'ranb': 'Ranunculus bulbosus',
  'rhod': 'Rhododendron chrysanthum',
  'rhust': 'Rhus toxicodendron',
  'rumx': 'Rumex crispus',
  'ruta': 'Ruta graveolens',
  'sabad': 'Sabadilla',
  'sabin': 'Sabina',
  'samb': 'Sambucus nigra',
  'sang': 'Sanguinaria canadensis',
  'sars': 'Sarsaparilla',
  'sec': 'Secale cornutum',
  'sep': 'Sepia',
  'sil': 'Silicea',
  'spig': 'Spigelia anthelmia',
  'spong': 'Spongia tosta',
  'stann': 'Stannum metallicum',
  'staph': 'Staphysagria',
  'stram': 'Stramonium',
  'sulac': 'Sulphuricum acidum',
  'sulph': 'Sulphur',
  'symph': 'Symphytum officinale',
  'tab': 'Tabacum',
  'tarent': 'Tarentula hispanica',
  'thuj': 'Thuja occidentalis',
  'tub': 'Tuberculinum',
  'urtu': 'Urtica urens',
  'verat': 'Veratrum album',
  'zinc': 'Zincum metallicum',
};

/// Makers whose names the app recognises on labels and in quick entry.
/// Makers the user types themselves are learned from their own inventory.
const knownMakers = <String>[
  'A. Vogel',
  'Ainsworths',
  'Boiron',
  'Dr. Reckeweg',
  'Guna',
  'Hahnemann Laboratories',
  'Heel',
  'Helios',
  "Hyland's",
  'King Bio',
  'Natural Health Supply',
  'Nelsons',
  'Newton Homeopathics',
  'SBL',
  'Schwabe',
  'Seroyal',
  'Similasan',
  'Unda',
  'Washington Homeopathic Products',
  'Weleda',
];

/// Ranks [candidates] (catalog names plus the user's own) against [query].
///
/// Order: an exact abbreviation, a name starting with the query, every query
/// word starting a word of the name in order ("nux vom"), an abbreviation
/// starting with the query ("nat" offers every Natrum), then anything
/// containing it. [preferred] names (ones the user already owns) win ties.
List<String> searchRemedyNames(
  String query, {
  Iterable<String> extraNames = const [],
  Set<String> preferred = const {},
  int limit = 12,
}) {
  final key = compactKey(query);
  if (key.isEmpty) return const [];
  final queryWords = wordsOf(query);

  final names = <String>{...remedyCatalog, ...extraNames};
  final scored = <String, int>{};

  void offer(String name, int score) {
    final boosted = preferred.contains(name) ? score + 5 : score;
    final current = scored[name];
    if (current == null || boosted > current) scored[name] = boosted;
  }

  final exact = remedyAbbreviations[key];
  if (exact != null) offer(exact, 100);

  for (final entry in remedyAbbreviations.entries) {
    if (entry.key != key && entry.key.startsWith(key)) offer(entry.value, 60);
  }

  for (final name in names) {
    final nameKey = compactKey(name);
    if (nameKey.startsWith(key)) {
      offer(name, 90);
    } else if (_wordsPrefixInOrder(queryWords, wordsOf(name))) {
      offer(name, 80);
    } else if (nameKey.contains(key)) {
      offer(name, 40);
    }
  }

  final ranked = scored.entries.toList()
    ..sort((a, b) {
      final byScore = b.value.compareTo(a.value);
      return byScore != 0 ? byScore : a.key.compareTo(b.key);
    });
  return ranked.take(limit).map((entry) => entry.key).toList();
}

bool _wordsPrefixInOrder(List<String> queryWords, List<String> nameWords) {
  if (queryWords.isEmpty) return false;
  var index = 0;
  for (final word in nameWords) {
    if (index < queryWords.length && word.startsWith(queryWords[index])) {
      index++;
    }
  }
  return index == queryWords.length;
}

/// Finds the maker [token] most plausibly refers to, from [makers], by a
/// prefix of at least three letters ("boi" for Boiron).
String? matchMaker(String token, Iterable<String> makers) {
  final key = compactKey(token);
  if (key.length < 3) return null;
  final matches = makers
      .where((maker) => compactKey(maker).startsWith(key))
      .toList();
  if (matches.length != 1) {
    final exact = matches.where((maker) => compactKey(maker) == key);
    return exact.isEmpty ? null : exact.first;
  }
  return matches.single;
}
