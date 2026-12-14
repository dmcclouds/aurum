import 'package:collection/collection.dart';

import 'remedy_catalog.dart';
import 'text_normalize.dart';

/// The FDA (openFDA, DailyMed) names a homeopathic ingredient by its
/// substance: "ONION", "POTASSIUM DICHROMATE", "STRYCHNOS NUX-VOMICA SEED".
/// This turns that into the remedy name a homeopath uses: Allium cepa, Kali
/// bichromicum, Nux vomica. An unknown substance is returned tidied, never
/// dropped.
String remedyNameFromFda(String raw) {
  final cleaned = tidy(
    raw.replaceAll(RegExp(r'\s*\(.*?\)'), '').replaceAll(',', ' '),
  ).toUpperCase();
  if (cleaned.isEmpty) return '';
  final words = cleaned.split(' ');
  // Try the whole name, then without each trailing plant part or salt form
  // in turn: "ARNICA MONTANA FLOWER" → "ARNICA MONTANA".
  for (var end = words.length; end > 0; end--) {
    final candidate = words.sublist(0, end).join(' ');
    final named = fdaSubstanceNames[candidate] ?? _inCatalog(candidate);
    if (named != null) return named;
    if (!_partWords.contains(words[end - 1])) break;
  }
  var end = words.length;
  while (end > 1 && _partWords.contains(words[end - 1])) {
    end--;
  }
  final stripped = words.sublist(0, end).join(' ').toLowerCase();
  return stripped[0].toUpperCase() + stripped.substring(1);
}

String? _inCatalog(String name) {
  final key = compactKey(name);
  return remedyCatalog.firstWhereOrNull((n) => compactKey(n) == key) ??
      remedyOtherNames[key];
}

/// Plant parts and salt forms the FDA appends to a substance name.
const _partWords = {
  'ROOT',
  'SEED',
  'FLOWER',
  'FLOWERING',
  'TOP',
  'WHOLE',
  'LEAF',
  'LEAFY',
  'TWIG',
  'BARK',
  'BARK/STEM',
  'STEM',
  'FRUIT',
  'FRUITING',
  'PULP',
  'SPORE',
  'RESIN',
  'JUICE',
  'SKELETON',
  'ROASTED',
  'SCLEROTIUM',
  'VENOM',
  'HERB',
  'AERIAL',
  'PARTS',
  'RHIZOME',
  'TUBER',
  'BULB',
  'BEAN',
  'DIBASIC',
  'TRIBASIC',
  'MONOBASIC',
  'TRIHYDRATE',
  'HEPTAHYDRATE',
  'DIHYDRATE',
  'MONOHYDRATE',
  'ANHYDROUS',
  'CRUDE',
  'UNSPECIFIED',
  'FORM',
};

/// FDA substance names whose remedy name differs from the substance: common
/// names, chemical names and botanical synonyms.
const fdaSubstanceNames = <String, String>{
  'ACHILLEA MILLEFOLIUM': 'Millefolium',
  'ACTIVATED CHARCOAL': 'Carbo vegetabilis',
  'ALLYLTHIOUREA': 'Thiosinaminum',
  'AMBROSIA ARTEMISIIFOLIA': 'Ambrosia artemisiaefolia',
  'AMMONIUM CARBONATE': 'Ammonium carbonicum',
  'ANAMIRTA COCCULUS': 'Cocculus indicus',
  'ANEMONE PULSATILLA': 'Pulsatilla nigricans',
  'ANTIMONY POTASSIUM TARTRATE': 'Antimonium tartaricum',
  'ANTIMONY TRISULFIDE': 'Antimonium crudum',
  'APIS MELLIFERA': 'Apis mellifica',
  'ARABICA COFFEE': 'Coffea cruda',
  'ARISAEMA TRIPHYLLUM': 'Arum triphyllum',
  'ARSENIC TRIIODIDE': 'Arsenicum iodatum',
  'ARSENIC TRIOXIDE': 'Arsenicum album',
  'ATROPA BELLADONNA': 'Belladonna',
  'BARIUM CARBONATE': 'Baryta carbonica',
  'BLACK COHOSH': 'Cimicifuga racemosa',
  'BROMINE': 'Bromium',
  'CALCIUM CARBONATE': 'Calcarea carbonica',
  'CALCIUM FLUORIDE': 'Calcarea fluorica',
  'CALCIUM PHOSPHATE': 'Calcarea phosphorica',
  'CALCIUM SULFATE': 'Calcarea sulphurica',
  'CALCIUM SULFIDE': 'Hepar sulphuris calcareum',
  'CHAMOMILE': 'Chamomilla',
  'CINCHONA OFFICINALIS': 'China officinalis',
  'CITRULLUS COLOCYNTHIS': 'Colocynthis',
  'CLAVICEPS PURPUREA': 'Secale cornutum',
  'COMFREY': 'Symphytum officinale',
  'COPPER': 'Cuprum metallicum',
  'DATURA STRAMONIUM': 'Stramonium',
  'DICHROMATE ION': 'Kali bichromicum',
  'ESTRONE': 'Folliculinum',
  'EUPHRASIA STRICTA': 'Euphrasia officinalis',
  'FERROSOFERRIC PHOSPHATE': 'Ferrum phosphoricum',
  'GOLD': 'Aurum metallicum',
  'GOLDENSEAL': 'Hydrastis canadensis',
  'GRAPHITE': 'Graphites',
  'HISTAMINE DIHYDROCHLORIDE': 'Histaminum',
  'HORSE CHESTNUT': 'Aesculus hippocastanum',
  'IPECAC': 'Ipecacuanha',
  'IRON': 'Ferrum metallicum',
  'KEROSENE': 'Petroleum',
  'LACHESIS MUTA': 'Lachesis mutus',
  'LEAD': 'Plumbum metallicum',
  'MAGNESIUM CARBONATE': 'Magnesia carbonica',
  'MAGNESIUM PHOSPHATE': 'Magnesia phosphorica',
  'MATRICARIA CHAMOMILLA': 'Chamomilla',
  'MATRICARIA RECUTITA': 'Chamomilla',
  'MERCURY': 'Mercurius vivus',
  'NITRIC ACID': 'Nitricum acidum',
  'NITROGLYCERIN': 'Glonoinum',
  'NUTMEG': 'Nux moschata',
  'ONION': 'Allium cepa',
  'OYSTER SHELL CALCIUM CARBONATE': 'Calcarea carbonica',
  'PHYTOLACCA AMERICANA': 'Phytolacca decandra',
  'PICEA MARIANA': 'Abies nigra',
  'PODOPHYLLUM': 'Podophyllum peltatum',
  'POTASSIUM BROMIDE': 'Kali bromatum',
  'POTASSIUM CARBONATE': 'Kali carbonicum',
  'POTASSIUM CHLORIDE': 'Kali muriaticum',
  'POTASSIUM DICHROMATE': 'Kali bichromicum',
  'POTASSIUM IODIDE': 'Kali iodatum',
  'POTASSIUM PHOSPHATE': 'Kali phosphoricum',
  'POTASSIUM SULFATE': 'Kali sulphuricum',
  'PULSATILLA VULGARIS': 'Pulsatilla nigricans',
  'QUININE SULFATE': 'Chininum sulphuricum',
  'RADISH': 'Raphanus sativus',
  'DAIKON': 'Raphanus sativus',
  'KRAMERIA LAPPACEA ROOT': 'Ratanhia',
  'RHUBARB': 'Rheum',
  'SCHOENOCAULON OFFICINALE': 'Sabadilla',
  'SEPIA OFFICINALIS': 'Sepia',
  'SILICA DIMETHYL SILYLATE': 'Silicea',
  'SILICON DIOXIDE': 'Silicea',
  'SILVER NITRATE': 'Argentum nitricum',
  'SODIUM CARBONATE': 'Natrum carbonicum',
  'SODIUM CHLORIDE': 'Natrum muriaticum',
  'SODIUM PHOSPHATE': 'Natrum phosphoricum',
  'SODIUM SULFATE': 'Natrum sulphuricum',
  'SOLANUM DULCAMARA': 'Dulcamara',
  'SPONGIA OFFICINALIS': 'Spongia tosta',
  'STRYCHNOS IGNATII': 'Ignatia amara',
  'STRYCHNOS NUX-VOMICA': 'Nux vomica',
  'SULFUR': 'Sulphur',
  'TIN': 'Stannum metallicum',
  'TOBACCO': 'Tabacum',
  'TOXICODENDRON PUBESCENS': 'Rhus toxicodendron',
  'TRIBASIC CALCIUM PHOSPHATE': 'Calcarea phosphorica',
  'ZINC': 'Zincum metallicum',
  'ZINC GLUCONATE': 'Zincum gluconicum',
  'RHODODENDRON AUREUM': 'Rhododendron chrysanthum',
  'PSEUDOGNAPHALIUM OBTUSIFOLIUM': 'Gnaphalium polycephalum',
  'PULSATILLA PATENS': 'Pulsatilla nuttalliana',
  'SUS SCROFA CARTILAGE': 'Cartilago suis',
  'SUS SCROFA EMBRYO': 'Embryo suis',
  'SUS SCROFA PLACENTA': 'Placenta suis',
  'SUS SCROFA UMBILICAL CORD': 'Funiculus umbilicalis suis',
  'SODIUM DIETHYL OXALACETATE': 'Natrum oxalaceticum',
  'NADIDE': 'Nadidum',
};
