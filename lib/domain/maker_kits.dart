import 'package:meta/meta.dart';

import 'potency.dart';
import 'product.dart';

/// A commercial remedy kit: what a maker sells in one case.
///
/// Contents are as each maker lists them (sources in [makerKitsSource]),
/// written with Aurum's remedy names so a kit's products match the rest of
/// the inventory. Slots follow the order the maker prints, which is usually
/// alphabetical rather than the order in the case; the user can move any
/// remedy afterwards. Names identify the kit the user owns; Aurum is not
/// affiliated with any maker.
@immutable
class MakerKit {
  const MakerKit({
    required this.id,
    required this.maker,
    required this.name,
    required this.remedies,
    this.form = 'Pellets',
  });

  final String id;
  final String maker;

  /// The kit's name as the maker sells it, without the maker's name.
  final String name;

  /// One entry per bottle or tube, in slot order: (remedy, potency).
  final List<(String, String)> remedies;
  final String form;

  /// "Helios Basic 36 Kit".
  String get title => '$maker $name';

  /// The potencies in the kit, for showing at a glance: "30C", "6C, 30C".
  String get potencies {
    final seen = <String>[];
    for (final (_, potency) in remedies) {
      final label = Potency.tryParse(potency)?.label ?? potency;
      if (!seen.contains(label)) seen.add(label);
    }
    return seen.join(', ');
  }

  /// The kit's bottles as products in [caseLocationId], one per slot in
  /// the maker's order.
  List<Product> products({
    required String caseLocationId,
    required String Function() newId,
    required DateTime now,
  }) => [
    for (final (index, (name, potency)) in remedies.indexed)
      Product(
        id: newId(),
        kind: ProductKind.single,
        name: name,
        potency: Potency.tryParse(potency),
        maker: maker,
        form: form,
        places: [Stock(locationId: caseLocationId, slot: index + 1)],
        createdAt: now,
        updatedAt: now,
      ),
  ];
}

/// Where the contents come from, and when they were read.
const makerKitsSource =
    'Contents as listed by each maker in December 2026. Makers change kits '
    'from time to time; check against yours. Not affiliated with any maker.';

List<(String, String)> _all(String potency, List<String> names) => [
  for (final name in names) (name, potency),
];

/// helios.co.uk, kit pages.
final _helios = <MakerKit>[
  MakerKit(
    id: 'helios-basic-18',
    maker: 'Helios',
    name: 'Basic 18 Kit',
    remedies: _all('30C', [
      'Aconitum napellus',
      'Apis mellifica',
      'Arnica montana',
      'Arsenicum album',
      'Belladonna',
      'Bryonia alba',
      'Cantharis',
      'Chamomilla',
      'Gelsemium sempervirens',
      'Hypericum perforatum',
      'Ignatia amara',
      'Ledum palustre',
      'Mercurius solubilis',
      'Nux vomica',
      'Pulsatilla nigricans',
      'Rhus toxicodendron',
      'Ruta graveolens',
      'Silicea',
    ]),
  ),
  MakerKit(
    id: 'helios-basic-36',
    maker: 'Helios',
    name: 'Basic 36 Kit',
    remedies: _all('30C', [
      'Aconitum napellus',
      'Antimonium tartaricum',
      'Apis mellifica',
      'Argentum nitricum',
      'Arnica montana',
      'Arsenicum album',
      'Belladonna',
      'Bryonia alba',
      'Calcarea carbonica',
      'Calendula officinalis',
      'Cantharis',
      'Carbo vegetabilis',
      'Chamomilla',
      'China officinalis',
      'Drosera rotundifolia',
      'Gelsemium sempervirens',
      'Hepar sulphuris calcareum',
      'Hypericum perforatum',
      'Ignatia amara',
      'Ipecacuanha',
      'Kali bichromicum',
      'Lachesis mutus',
      'Ledum palustre',
      'Lycopodium clavatum',
      'Magnesia phosphorica',
      'Mercurius solubilis',
      'Natrum muriaticum',
      'Nux vomica',
      'Phosphorus',
      'Pulsatilla nigricans',
      'Rhus toxicodendron',
      'Ruta graveolens',
      'Sepia',
      'Silicea',
      'Staphysagria',
      'Sulphur',
    ]),
  ),
  MakerKit(
    id: 'helios-travel-36',
    maker: 'Helios',
    name: 'Travel Kit',
    remedies: _all('30C', [
      'Aconitum napellus',
      'Aloe socotrina',
      'Apis mellifica',
      'Argentum nitricum',
      'Arnica montana',
      'Arsenicum album',
      'Belladonna',
      'Bellis perennis',
      'Bryonia alba',
      'Camphora',
      'Cantharis',
      'Carbo vegetabilis',
      'Chamomilla',
      'Chelidonium majus',
      'China officinalis',
      'Cocculus indicus',
      'Cuprum metallicum',
      'Eupatorium perfoliatum',
      'Gelsemium sempervirens',
      'Hepar sulphuris calcareum',
      'Hypericum perforatum',
      'Ignatia amara',
      'Ipecacuanha',
      'Ledum palustre',
      'Manganum aceticum',
      'Mercurius vivus',
      'Natrum muriaticum',
      'Nux vomica',
      'Podophyllum peltatum',
      'Pulsatilla nigricans',
      'Rhus toxicodendron',
      'Ruta graveolens',
      'Staphysagria',
      'Silicea',
      'Urtica urens',
      'Veratrum album',
    ]),
  ),
  MakerKit(
    id: 'helios-childbirth-18',
    maker: 'Helios',
    name: 'Childbirth Kit',
    remedies: _all('200C', [
      'Aconitum napellus',
      'Arnica montana',
      'Bellis perennis',
      'Calendula officinalis',
      'Carbo vegetabilis',
      'Caulophyllum thalictroides',
      'Chamomilla',
      'Cimicifuga racemosa',
      'Gelsemium sempervirens',
      'Hypericum perforatum',
      'Ipecacuanha',
      'Kali carbonicum',
      'Kali phosphoricum',
      'Phytolacca decandra',
      'Pulsatilla nigricans',
      'Secale cornutum',
      'Sepia',
      'Staphysagria',
    ]),
  ),
  MakerKit(
    id: 'helios-accident-emergency-18',
    maker: 'Helios',
    name: 'Accident & Emergency Kit',
    remedies: _all('200C', [
      'Aconitum napellus',
      'Arnica montana',
      'Apis mellifica',
      'Arsenicum album',
      'Belladonna',
      'Bellis perennis',
      'Bryonia alba',
      'Calendula officinalis',
      'Cantharis',
      'Carbo vegetabilis',
      'China officinalis',
      'Gelsemium sempervirens',
      'Hypericum perforatum',
      'Ignatia amara',
      'Ipecacuanha',
      'Phosphorus',
      'Pulsatilla nigricans',
      'Silicea',
    ]),
  ),
];

/// The FDA label of the 30C kit (DailyMed) and the maker's distributor
/// listing of both kits: the same 50 remedies.
const _washington50 = [
  'Aconitum napellus',
  'Aesculus hippocastanum',
  'Allium cepa',
  'Antimonium crudum',
  'Apis mellifica',
  'Arnica montana',
  'Arsenicum album',
  'Belladonna',
  'Bellis perennis',
  'Berberis vulgaris',
  'Bryonia alba',
  'Calcarea carbonica',
  'Caulophyllum thalictroides',
  'Causticum',
  'Chamomilla',
  'Cimicifuga racemosa',
  'Coffea cruda',
  'Drosera rotundifolia',
  'Eupatorium perfoliatum',
  'Euphrasia officinalis',
  'Ferrum phosphoricum',
  'Gelsemium sempervirens',
  'Hamamelis virginiana',
  'Hepar sulphuris calcareum',
  'Hydrastis canadensis',
  'Hypericum perforatum',
  'Ignatia amara',
  'Ipecacuanha',
  'Kali bichromicum',
  'Kali carbonicum',
  'Kali muriaticum',
  'Kali phosphoricum',
  'Lachesis mutus',
  'Ledum palustre',
  'Lycopodium clavatum',
  'Magnesia phosphorica',
  'Natrum muriaticum',
  'Nux vomica',
  'Petroleum',
  'Phosphoricum acidum',
  'Phytolacca decandra',
  'Podophyllum peltatum',
  'Pulsatilla nigricans',
  'Rhus toxicodendron',
  'Ruta graveolens',
  'Sepia',
  'Staphysagria',
  'Sulphur',
  'Symphytum officinale',
  'Thuja occidentalis',
];

final _washington = <MakerKit>[
  MakerKit(
    id: 'washington-30c-50',
    maker: 'Washington Homeopathic Products',
    name: '30C Remedy Kit',
    remedies: _all('30C', _washington50),
  ),
  MakerKit(
    id: 'washington-200c-50',
    maker: 'Washington Homeopathic Products',
    name: '200C Remedy Kit',
    remedies: _all('200C', _washington50),
  ),
];

/// boironusa.com, kit pages. HomeoFamily also holds 12 doses of
/// Oscillococcinum, which are not tubes and are left for the user to add.
const _boiron = <MakerKit>[
  MakerKit(
    id: 'boiron-homeofamily',
    maker: 'Boiron',
    name: 'HomeoFamily Kit',
    remedies: [
      ('Aconitum napellus', '6C'),
      ('Apis mellifica', '30C'),
      ('Apis mellifica', '30C'),
      ('Argentum nitricum', '30C'),
      ('Arnica montana', '30C'),
      ('Arnica montana', '30C'),
      ('Arsenicum album', '30C'),
      ('Belladonna', '6C'),
      ('Bryonia alba', '6C'),
      ('Cantharis', '6C'),
      ('China officinalis', '30C'),
      ('Cocculus indicus', '30C'),
      ('Coffea cruda', '30C'),
      ('Cuprum metallicum', '6C'),
      ('Drosera rotundifolia', '30C'),
      ('Euphrasia officinalis', '6C'),
      ('Ferrum phosphoricum', '6C'),
      ('Gelsemium sempervirens', '30C'),
      ('Glonoinum', '6C'),
      ('Histaminum', '30C'),
      ('Ignatia amara', '30C'),
      ('Ipecacuanha', '6C'),
      ('Kali bichromicum', '6C'),
      ('Kali phosphoricum', '30C'),
      ('Ledum palustre', '6C'),
      ('Magnesia phosphorica', '6C'),
      ('Nux vomica', '30C'),
      ('Nux vomica', '30C'),
      ('Podophyllum peltatum', '30C'),
      ('Rhus toxicodendron', '6C'),
      ('Ruta graveolens', '6C'),
      ('Urtica urens', '6C'),
    ],
  ),
  MakerKit(
    id: 'boiron-homeotravel',
    maker: 'Boiron',
    name: 'HomeoTravel Kit',
    remedies: [
      ('Aconitum napellus', '30C'),
      ('Apis mellifica', '30C'),
      ('Arnica montana', '30C'),
      ('Arsenicum album', '30C'),
      ('Belladonna', '6C'),
      ('China officinalis', '30C'),
      ('Cocculus indicus', '6C'),
      ('Coffea cruda', '30C'),
      ('Colocynthis', '6C'),
      ('Ferrum phosphoricum', '6C'),
      ('Gelsemium sempervirens', '30C'),
      ('Histaminum', '30C'),
      ('Hypericum perforatum', '30C'),
      ('Magnesia phosphorica', '30C'),
      ('Nux vomica', '30C'),
      ('Podophyllum peltatum', '30C'),
    ],
  ),
];

/// boironusa.com, Joette Calabrese Practical Homeopathy Home Kit. It also
/// holds 18 doses of Oscillococcinum, left for the user to add.
const _boironPracticalHome = MakerKit(
  id: 'boiron-practical-homeopathy-home',
  maker: 'Boiron',
  name: 'Joette Calabrese Practical Homeopathy Home Kit',
  remedies: [
    ('Aconitum napellus', '200CK'),
    ('Antimonium tartaricum', '200CK'),
    ('Apis mellifica', '200CK'),
    ('Argentum nitricum', '200CK'),
    ('Arnica montana', '200CK'),
    ('Arsenicum album', '200CK'),
    ('Belladonna', '30C'),
    ('Bryonia alba', '30C'),
    ('Calcarea phosphorica', '6C'),
    ('Camphora', '200CK'),
    ('Cantharis', '30C'),
    ('Carbo vegetabilis', '30C'),
    ('Chamomilla', '200CK'),
    ('Cimicifuga racemosa', '30C'),
    ('China officinalis', '200CK'),
    ('Coffea cruda', '200CK'),
    ('Colocynthis', '30C'),
    ('Cuprum metallicum', '200CK'),
    ('Eupatorium perfoliatum', '30C'),
    ('Euphrasia officinalis', '30C'),
    ('Ferrum phosphoricum', '12X'),
    ('Gelsemium sempervirens', '200CK'),
    ('Hamamelis virginiana', '200CK'),
    ('Hepar sulphuris calcareum', '30C'),
    ('Histaminum', '30C'),
    ('Hypericum perforatum', '200CK'),
    ('Ignatia amara', '200CK'),
    ('Ipecacuanha', '30C'),
    ('Kali carbonicum', '200CK'),
    ('Kali iodatum', '6C'),
    ('Kali phosphoricum', '6X'),
    ('Lachesis mutus', '200CK'),
    ('Ledum palustre', '200CK'),
    ('Lycopodium clavatum', '200CK'),
    ('Magnesia phosphorica', '6C'),
    ('Mercurius cyanatus', '30C'),
    ('Mercurius solubilis', '30C'),
    ('Nux vomica', '200CK'),
    ('Pulsatilla nigricans', '30C'),
    ('Pyrogenium', '200CK'),
    ('Rhus toxicodendron', '30C'),
    ('Ruta graveolens', '200CK'),
    ('Sanguinaria canadensis', '200CK'),
    ('Spongia tosta', '30C'),
    ('Tabacum', '30C'),
    ('Thuja occidentalis', '30C'),
    ('Urtica urens', '30C'),
    ('Veratrum album', '200CK'),
  ],
);

/// Every maker kit Aurum knows, grouped by maker.
final List<MakerKit> makerKits = List.unmodifiable([
  ..._boiron,
  _boironPracticalHome,
  ..._helios,
  ..._washington,
]);
