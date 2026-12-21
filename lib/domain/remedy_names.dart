/// Aurum's remedy dictionary: canonical names, the repertory abbreviations
/// that stand for them, and other names the same remedy is sold under.
///
/// One line per remedy: `Name | abbreviations | other names`, with
/// abbreviations separated by commas and other names by semicolons.
///
/// - **Name** is what Aurum stores. Names VeraLume also lists are spelled
///   exactly as VeraLume spells them, so the two apps agree.
/// - **Abbreviations** are standard repertory short forms ("Nat-m.").
///   Shorthand that is just the start of each word ("Nat mur", "Rhus tox")
///   needs no entry: the matcher reads it from the name itself.
/// - **Other names** are what labels print instead: European names
///   ("Natrium chloratum"), botanical synonyms ("Actaea racemosa"), and
///   common names ("Silica").
///
/// Names only, by design: nothing here says what a remedy is for.
const remedyNameData = r'''
Abies canadensis | abies-c |
Abies nigra | abies-n |
Abrotanum | abrot | Artemisia abrotanum
Abrus precatorius | abr | Jequirity
Absinthium | absin | Artemisia absinthium
Acalypha indica | acal |
Aceticum acidum | acet-ac | Acetic acid
Aconitum napellus | acon | Aconite; Aconitum
Actaea spicata | act-sp |
Adonis vernalis | adon |
Adrenalinum | adren | Adrenalin
Aesculus hippocastanum | aesc | Aesculus
Aethusa cynapium | aeth | Aethusa
Agaricus muscarius | agar | Amanita muscaria; Agaricus
Agnus castus | agn | Vitex agnus-castus
Agraphis nutans | agra |
Ailanthus glandulosa | ail | Ailanthus altissima
Aletris farinosa | alet |
Alfalfa | alf | Medicago sativa
Allium cepa | all-c | Cepa
Allium sativum | all-s |
Alnus rubra | aln |
Aloe socotrina | aloe | Aloe
Alpha-lipoicum acidum | alpha-l-ac | Alpha lipoic acid; Acidum alpha-liponicum
Alstonia scholaris | alst |
Alumina | alum | Aluminium oxydatum
Alumina phosphorica | alum-p |
Alumina silicata | alum-sil |
Aluminium metallicum | alumn | Aluminium
Ambra grisea | ambr | Ambra
Ambrosia artemisiaefolia | ambro | Ambrosia
Ammonium benzoicum | am-be |
Ammonium bromatum | am-br |
Ammonium carbonicum | am-c |
Ammonium causticum | am-caust |
Ammonium iodatum | am-i |
Ammonium muriaticum | am-m | Ammonium chloratum
Ammonium phosphoricum | am-p |
Amyl nitrosum | aml-ns | Amylenum nitrosum
Anacardium occidentale | anac-oc |
Anacardium orientale | anac | Semecarpus anacardium; Anacardium
Anas barbariae hepatis et cordis extractum | anas | Oscillococcinum
Angelica sinensis | | Dong quai
Angustura vera | ang |
Anthemis nobilis | anth | Chamaemelum nobile
Anthracinum | anthraci |
Antimonium arsenicosum | ant-ar |
Antimonium crudum | ant-c | Stibium sulfuratum nigrum
Antimonium sulphuratum aureum | ant-s-aur |
Antimonium tartaricum | ant-t | Tartarus stibiatus; Tartar emetic
Apis mellifica | apis | Apis mellifera; Apis
Apocynum cannabinum | apoc |
Aralia racemosa | aral |
Aranea diadema | aran |
Argentum metallicum | arg-met | Argentum
Argentum nitricum | arg-n | Silver nitrate
Aristolochia clematis | arist-cl |
Arnica montana | arn | Arnica
Arsenicum album | ars | Arsenicum; Arsenicum alb
Arsenicum bromatum | ars-br |
Arsenicum iodatum | ars-i |
Arsenicum metallicum | ars-met |
Arsenicum sulphuratum flavum | ars-s-f |
Artemisia vulgaris | art-v |
Arum dracontium | arum-d | Arisaema dracontium
Arum triphyllum | arum-t |
Arundo mauritanica | arund |
Asafoetida | asaf | Ferula assa-foetida
Asarum europaeum | asar |
Asclepias tuberosa | asc-t |
Ascorbicum acidum | | Ascorbic acid; Vitamin C
Asparagus officinalis | aspar |
Aspergillus niger | |
Astacus fluviatilis | astac | Astacus astacus
Asterias rubens | aster |
Aurum arsenicicum | aur-ar | Aurum arsenicum
Aurum iodatum | aur-i |
Aurum metallicum | aur | Aurum
Aurum muriaticum | aur-m |
Aurum muriaticum natronatum | aur-m-n |
Aurum sulphuratum | aur-s |
Avena sativa | aven | Avena
Azadirachta indica | aza | Neem
Bacillinum | bac |
Badiaga | bad | Spongilla fluviatilis
Baptisia tinctoria | bapt | Baptisia
Baryta acetica | bar-act |
Baryta carbonica | bar-c | Barium carbonicum; Baryta carbonicum
Baryta iodata | bar-i |
Baryta muriatica | bar-m | Barium chloratum
Baryta sulphurica | bar-s |
Belladonna | bell | Atropa belladonna
Bellis perennis | bell-p | Bellis
Benzoicum acidum | benz-ac | Benzoic acid
Berberis aquifolium | berb-a | Mahonia aquifolium
Berberis vulgaris | berb | Berberis
Beryllium metallicum | | Beryllium
Bismuthum | bism | Bismuthum subnitricum
Blatta orientalis | blatta |
Boracicum acidum | bor-ac |
Borax | bor | Natrum boracicum
Bothrops lanceolatus | both |
Bovista | bov | Lycoperdon bovista
Bromium | brom | Bromum
Bryonia alba | bry | Bryonia
Bufo rana | bufo | Bufo
Cactus grandiflorus | cact | Selenicereus grandiflorus; Cactus
Cadmium metallicum | cadm-met |
Cadmium sulphuratum | cadm-s |
Caffeinum | | Caffeine
Cajuputum | caj | Cajuput
Caladium seguinum | calad | Caladium
Calcarea acetica | calc-act |
Calcarea arsenicosa | calc-ar |
Calcarea bromata | calc-br |
Calcarea carbonica | calc, calc-c | Calcium carbonicum; Calcium carbonicum Hahnemanni; Calcarea ostrearum
Calcarea caustica | calc-caust |
Calcarea fluorica | calc-f | Calcium fluoratum; Calc fluor
Calcarea hypophosphorosa | calc-hp |
Calcarea iodata | calc-i | Calcium iodatum
Calcarea muriatica | calc-m |
Calcarea phosphorica | calc-p | Calcium phosphoricum; Calc phos
Calcarea picrata | calc-pic |
Calcarea silicata | calc-sil |
Calcarea sulphurica | calc-s | Calcium sulfuricum; Calc sulph
Calendula officinalis | calen | Calendula
Calluna vulgaris | |
Calotropis gigantea | calo |
Camphora | camph | Camphor
Candida albicans | cand-a |
Cannabis indica | cann-i |
Cannabis sativa | cann-s |
Cantharis | canth | Lytta vesicatoria; Cantharis vesicatoria
Capsicum annuum | caps | Capsicum
Carbo animalis | carb-an |
Carbo vegetabilis | carb-v | Carbo veg
Carbolicum acidum | carb-ac | Phenolum
Carboneum sulphuratum | carbn-s |
Carcinosin | carc | Carcinosinum
Carduus benedictus | card-b | Cnicus benedictus; Centaurea benedicta
Carduus marianus | card-m | Silybum marianum
Cartilago suis | cart-s |
Cascara sagrada | casc | Rhamnus purshiana
Castanea vesca | castn-v |
Castor equi | castor-eq |
Castoreum | castm |
Cat hair | | Felis catus
Caulophyllum thalictroides | caul | Caulophyllum
Causticum | caust | Causticum Hahnemanni
Ceanothus americanus | cean |
Cedron | cedr | Simaba cedron
Cenchris contortrix | cench |
Chamomilla | cham | Matricaria chamomilla; Matricaria recutita
Chelidonium majus | chel | Chelidonium
Chelone glabra | chelo |
Chenopodium anthelminticum | chen-a |
Chimaphila umbellata | chim |
China officinalis | chin | Cinchona officinalis; Cinchona; China
Chininum arsenicosum | chin-ar |
Chininum sulphuricum | chin-s |
Chionanthus virginica | chion |
Cholesterinum | chol | Cholesterol
Cicuta virosa | cic | Cicuta
Cimex lectularius | cimx |
Cimicifuga racemosa | cimic | Actaea racemosa; Cimicifuga
Cina | cina | Artemisia cina
Cineraria maritima | cine | Cineraria
Cinnabaris | cinnb | Mercurius sulphuratus ruber
Cinnamomum | cinnm | Cinnamomum zeylanicum
Cistus canadensis | cist |
Citricum acidum | cit-ac |
Citrus vulgaris | citrus-v |
Cladosporium herbarum | |
Clematis erecta | clem |
Cobaltum metallicum | cob | Cobaltum
Coca | coca | Erythroxylum coca
Cocculus indicus | cocc | Anamirta cocculus; Cocculus
Coccus cacti | coc-c |
Cochlearia armoracia | coch | Armoracia rusticana
Coenzyme A | coenz-a | Coenzymum A
Coffea cruda | coff | Coffea arabica; Coffea
Coffea tosta | coff-t |
Colchicum autumnale | colch | Colchicum
Collinsonia canadensis | coll | Collinsonia
Colocynthis | coloc | Citrullus colocynthis
Comocladia dentata | com |
Condurango | cund | Marsdenia condurango
Conium maculatum | con | Conium
Convallaria majalis | conv |
Corallium rubrum | cor-r |
Coriandrum sativum | coriand | Coriander
Cornus circinata | corn |
Cortisone | cortiso |
Crataegus oxyacantha | crat | Crataegus
Crocus sativus | croc |
Crotalus cascavella | crot-c |
Crotalus horridus | crot-h |
Croton tiglium | crot-t |
Cucumis sativus | cucum | Cucumber
Cuprum aceticum | cupr-act |
Cuprum arsenicosum | cupr-ar |
Cuprum metallicum | cupr | Cuprum
Cuprum sulphuricum | cupr-s |
Curare | cur |
Cyclamen europaeum | cycl | Cyclamen
Cynara scolymus | cyn-s | Cynara
Cypripedium pubescens | cyp |
Damiana | dam | Turnera diffusa
Daphne indica | daph | Daphne odora
Digitalis purpurea | dig | Digitalis
Dioscorea villosa | dios | Dioscorea
Diphtherinum | diph |
Dog hair | | Canis familiaris
Dolichos pruriens | dol | Mucuna pruriens
Drosera rotundifolia | dros | Drosera
Dulcamara | dulc | Solanum dulcamara
Echinacea angustifolia | echi | Echinacea
Echinacea purpurea | echi-p |
Elaps corallinus | elaps |
Elaterium | elat | Ecballium elaterium; Momordica elaterium
Embryo suis | embr-s |
Equisetum hyemale | equis | Equisetum
Erigeron canadensis | erig |
Eriodictyon californicum | erio |
Eucalyptus globulus | eucal | Eucalyptus
Eugenia jambosa | | Syzygium jambos
Eupatorium perfoliatum | eup-per |
Eupatorium purpureum | eup-pur |
Euphorbium officinarum | euph |
Euphrasia officinalis | euphr | Euphrasia; Euphrasia stricta
Fagopyrum esculentum | fago |
Fagus sylvatica | |
Ferrum aceticum | ferr-act |
Ferrum arsenicosum | ferr-ar |
Ferrum iodatum | ferr-i |
Ferrum metallicum | ferr | Ferrum
Ferrum muriaticum | ferr-m |
Ferrum phosphoricum | ferr-p | Ferrum phos
Ferrum picricum | ferr-pic |
Ficus religiosa | fic |
Filix mas | fil | Dryopteris filix-mas; Aspidium filix-mas
Fluoricum acidum | fl-ac | Acidum fluoricum; Hydrofluoricum acidum
Folliculinum | foll |
Formica rufa | form | Formica
Formicum acidum | form-ac |
Fragaria vesca | frag | Fragaria
Fraxinus americana | frax |
Funiculus umbilicalis suis | funic-s |
Galphimia glauca | galph |
Gaultheria procumbens | gaul |
Gelsemium sempervirens | gels | Gelsemium
Gentiana lutea | gent-l |
Geranium maculatum | ger |
Ginkgo biloba | gink |
Ginseng | gins | Panax ginseng
Ginseng quinquefolium | | Aralia quinquefolia; Panax quinquefolius; American ginseng
Glonoinum | glon | Nitroglycerinum; Glonoine
Glycyrrhiza glabra | | Liquorice; Licorice
Gnaphalium polycephalum | gnaph |
Gossypium herbaceum | goss |
Granatum | gran | Punica granatum
Graphites | graph | Graphites naturalis
Grindelia robusta | grin |
Guaiacum | guaj | Guaiacum officinale
Gunpowder | | Gun powder
Hamamelis virginiana | ham | Hamamelis; Hamamelis virginica
Harpagophytum procumbens | harp | Devil's claw
Harpagophytum zeyheri | harp-z |
Hedera helix | hed |
Hekla lava | hecla |
Helleborus niger | hell | Helleborus
Heloderma | helo |
Helonias dioica | helon | Chamaelirium luteum
Hepar sulphuris calcareum | hep | Hepar sulphuris; Hepar sulfuris; Hepar sulph
Hippozaeninum | hippoz |
Histaminum | hist |
House dust | |
Humulus lupulus | lupul | Hops; Lupulus
Hura brasiliensis | hura | Hura crepitans
Hydrangea arborescens | hydrang |
Hydrastis canadensis | hydr | Hydrastis
Hydrocotyle asiatica | hydrc | Centella asiatica
Hydrocyanicum acidum | hydr-ac |
Hydrophobinum | hydrophob | Lyssinum; Lyssin
Hyoscyamus niger | hyos | Hyoscyamus
Hypericum perforatum | hyper | Hypericum
Iberis amara | iber |
Ichthyolum | ichth | Ichthammol
Ignatia amara | ign | Ignatia; Strychnos ignatii
Impatiens glandulifera | |
Influenzinum | influ |
Iodum | iod | Iodium
Ipecacuanha | ip | Ipeca; Cephaelis ipecacuanha
Iris versicolor | iris | Iris
Jaborandi | jab | Pilocarpus
Jalapa | jal |
Juglans regia | jug-r |
Juniperus communis | juni-c |
Juniperus virginiana | juni-v |
Justicia adhatoda | just |
Kali arsenicosum | kali-ar |
Kali bichromicum | kali-bi | Kalium bichromicum
Kali bromatum | kali-br | Kalium bromatum
Kali carbonicum | kali-c | Kalium carbonicum
Kali chloricum | kali-chl |
Kali cyanatum | kali-cy |
Kali iodatum | kali-i | Kalium iodatum
Kali muriaticum | kali-m | Kalium chloratum; Kalium muriaticum; Kali mur
Kali nitricum | kali-n | Kalium nitricum
Kali permanganicum | kali-perm |
Kali phosphoricum | kali-p | Kalium phosphoricum; Kali phos
Kali silicatum | kali-sil |
Kali sulphuricum | kali-s | Kalium sulfuricum; Kali sulph
Kalmia latifolia | kalm | Kalmia
Kreosotum | kreos | Creosotum; Kreosote
Lac caninum | lac-c |
Lac defloratum | lac-d |
Lac felinum | lac-f |
Lac humanum | lac-h |
Lac vaccinum | lac-v |
Lachesis mutus | lach | Lachesis muta; Lachesis
Lachnanthes tinctoria | lachn |
Lacticum acidum | lac-ac |
Lactuca virosa | lact |
Lappa major | lappa | Arctium lappa
Lathyrus sativus | lath |
Latrodectus mactans | lat-m |
Laurocerasus | laur | Prunus laurocerasus
Ledum palustre | led | Rhododendron tomentosum; Ledum
Lemna minor | lem-m |
Leptandra virginica | lept |
Lilium tigrinum | lil-t | Lilium lancifolium
Lithium carbonicum | lith-c |
Lobelia inflata | lob | Lobelia
Luffa operculata | luf-op | Luffa
Lycopersicum esculentum | lycpr | Solanum lycopersicum
Lycopodium clavatum | lyc | Lycopodium
Lycopus virginicus | lycps |
Magnesia carbonica | mag-c | Magnesium carbonicum
Magnesia muriatica | mag-m | Magnesium chloratum
Magnesia phosphorica | mag-p | Magnesium phosphoricum; Mag phos
Magnesia sulphurica | mag-s | Magnesium sulfuricum
Magnolia grandiflora | magn-gr |
Malandrinum | maland |
Mandragora officinarum | mand |
Manganum aceticum | mang | Manganum
Manganum metallicum | mang-met |
Medorrhinum | med |
Medusa | medus |
Melilotus officinalis | meli |
Mentha piperita | menth | Peppermint
Menyanthes trifoliata | meny |
Mephitis putorius | meph |
Mercurius corrosivus | merc-c | Mercurius sublimatus corrosivus
Mercurius cyanatus | merc-cy |
Mercurius dulcis | merc-d | Calomel
Mercurius iodatus flavus | merc-i-f | Mercurius protoiodatus; Mercurius proto iodide
Mercurius iodatus ruber | merc-i-r | Mercurius biniodatus
Mercurius solubilis | merc | Mercurius solubilis Hahnemanni; Mercurius
Mercurius vivus | merc-v |
Mezereum | mez | Daphne mezereum
Millefolium | mill | Achillea millefolium
Mitchella repens | mit |
Morbillinum | morb |
Moschus | mosch |
Murex purpurea | murx |
Muriaticum acidum | mur-ac | Acidum hydrochloricum
Mygale lasiodora | mygal |
Myrica cerifera | myric |
Myrrha | myrrh | Commiphora myrrha; Myrrh
Nadidum | nadid | NAD
Naja tripudians | naja | Naja naja
Naphthalinum | naphtin |
Natrum arsenicosum | nat-ar |
Natrum carbonicum | nat-c | Natrium carbonicum
Natrum iodatum | nat-i |
Natrum muriaticum | nat-m | Natrium muriaticum; Natrium chloratum; Nat mur
Natrum nitricum | nat-n |
Natrum nitrosum | |
Natrum oxalaceticum | nat-oxal | Sodium diethyl oxalacetate
Natrum phosphoricum | nat-p | Natrium phosphoricum; Nat phos
Natrum salicylicum | nat-sal |
Natrum sulphuricum | nat-s | Natrium sulfuricum; Nat sulph
Niccolum metallicum | nicc | Niccolum
Nicotinum | nicot | Nicotine
Nitricum acidum | nit-ac | Acidum nitricum
Nux moschata | nux-m | Myristica fragrans
Nux vomica | nux-v | Strychnos nux-vomica
Ocimum sanctum | oci-sa | Tulsi
Oenanthe crocata | oena |
Oleander | olnd | Nerium oleander
Oleum animale | ol-an |
Oleum jecoris aselli | ol-j |
Onosmodium virginianum | onos |
Opium | op | Papaver somniferum
Origanum majorana | orig |
Ornithogalum umbellatum | orni | Ornithogalum
Osmium metallicum | osm | Osmium
Ova tosta | ova-t |
Oxalicum acidum | ox-ac |
Paeonia officinalis | paeon | Paeonia
Pareira brava | pareir |
Paris quadrifolia | par |
Parotidinum | parot |
Parthenium hysterophorus | parth | Parthenium
Passiflora incarnata | passi | Passiflora
Pertussin | pert | Pertussinum
Petroleum | petr |
Petroselinum sativum | petros |
Phellandrium aquaticum | phel |
Phosphoricum acidum | ph-ac | Acidum phosphoricum
Phosphorus | phos |
Physostigma venenosum | phys |
Phytolacca decandra | phyt | Phytolacca americana; Phytolacca
Picricum acidum | pic-ac |
Placenta suis | plac-s |
Plantago major | plan | Plantago
Platina | plat | Platinum metallicum; Platinum
Plumbum aceticum | plb-act |
Plumbum metallicum | plb | Plumbum
Podophyllum peltatum | podo | Podophyllum
Populus candicans | pop-c |
Populus tremuloides | pop |
Proteus | |
Prunus spinosa | prun |
Psorinum | psor |
Ptelea trifoliata | ptel |
Pulex irritans | pulx |
Pulsatilla nigricans | puls | Pulsatilla pratensis; Pulsatilla
Pulsatilla nuttalliana | puls-n | Pulsatilla patens
Pyrogenium | pyrog | Pyrogen
Quassia amara | quas |
Quercus glandium spiritus | querc |
Radium bromatum | rad-br |
Ranunculus bulbosus | ran-b |
Ranunculus sceleratus | ran-s |
Raphanus sativus | raph |
Ratanhia | rat | Krameria triandra; Krameria lappacea
Rauwolfia serpentina | rauw |
Rheum | rheum | Rheum palmatum
Rhododendron chrysanthum | rhod |
Rhus aromatica | rhus-a |
Rhus toxicodendron | rhus-t | Toxicodendron pubescens; Rhus tox
Rhus venenata | rhus-v |
Ricinus communis | ric |
Robinia | rob | Robinia pseudoacacia
Rosa damascena | |
Rosmarinus officinalis | ros-o |
Rumex crispus | rumx | Rumex
Ruta graveolens | ruta | Ruta
Sabadilla | sabad | Schoenocaulon officinale
Sabal serrulata | sabal | Serenoa repens; Saw palmetto
Sabina | sabin | Juniperus sabina
Saccharinum | | Saccharin
Saccharum lactis | sacch-l | Lactose
Saccharum officinale | sacch | Saccharum album
Salicylicum acidum | sal-ac |
Salix nigra | sal-n |
Salvia officinalis | salv | Salvia
Sambucus nigra | samb | Sambucus
Sanguinaria canadensis | sang | Sanguinaria
Sanicula aqua | sanic |
Santoninum | santin | Santonin
Sarcolacticum acidum | sarcol-ac |
Sarracenia purpurea | sarr |
Sarsaparilla | sars | Smilax; Sarsaparilla officinalis
Scarlatinum | scarl |
Scrophularia nodosa | scroph-n |
Scutellaria lateriflora | scut |
Secale cornutum | sec | Claviceps purpurea
Selenium | sel | Selenium metallicum
Senecio aureus | senec |
Senega | seneg | Polygala senega
Senna | senn |
Sepia | sep | Sepia officinalis
Silicea | sil | Silica; Silicea terra; Acidum silicicum
Sinapis nigra | sin-n |
Sinusitisinum | |
Solanum nigrum | sol-n |
Solanum tuberosum | sol-t |
Solidago virgaurea | solid | Solidago
Spigelia anthelmia | spig | Spigelia
Spongia tosta | spong | Spongia
Squilla maritima | squil | Scilla; Urginea maritima
Stannum metallicum | stann | Stannum
Staphylococcinum | staphycoc |
Staphysagria | staph | Delphinium staphisagria; Staphisagria
Stellaria media | stel |
Sticta pulmonaria | stict | Lobaria pulmonaria
Stigmata maydis | stigm |
Stramonium | stram | Datura stramonium
Streptococcinum | streptoc |
Strontium carbonicum | stront-c |
Strophanthus hispidus | stroph-h |
Strychninum | stry | Strychnine
Sulphur | sulph | Sulfur
Sulphur iodatum | sul-i |
Sulphuricum acidum | sul-ac | Acidum sulfuricum
Symphoricarpus racemosus | sym-r |
Symphytum officinale | symph | Symphytum
Syphilinum | syph | Luesinum; Lueticum
Syzygium jambolanum | syzyg | Syzygium cumini
Tabacum | tab | Nicotiana tabacum
Tanacetum vulgare | tanac |
Taraxacum officinale | tarax | Taraxacum
Tarentula cubensis | tarent-c |
Tarentula hispanica | tarent | Lycosa tarantula; Tarentula hispana
Tellurium | tell |
Terebinthina | ter | Terebinthinae oleum
Teucrium marum | teucr | Teucrium marum verum
Thallium | thal |
Theridion | ther | Theridion curassavicum
Thiosinaminum | thiosin |
Thlaspi bursa pastoris | thlas | Capsella bursa-pastoris
Thuja occidentalis | thuj | Thuja
Thymolum | thymol | Thymol
Thymus serpyllum | thymu |
Thyroidinum | thyr |
Tilia europaea | til |
Titanium metallicum | titan | Titanium
Torula cerevisiae | tor | Saccharomyces cerevisiae
Toxicophis pugnax | toxi |
Trifolium pratense | trif-p |
Trillium pendulum | tril |
Triticum repens | trit | Agropyron repens; Elymus repens; Triticum
Tuberculinum | tub | Tuberculinum Koch
Tuberculinum bovinum | tub-bov | Tuberculinum bovinum Kent
Tussilago farfara | tus-fa |
Ulmus fulva | ulm | Ulmus rubra
Uranium nitricum | uran-n |
Uricum acidum | uric-ac | Uric acid
Urtica urens | urt-u | Urtica
Usnea barbata | usn |
Ustilago maydis | ust |
Uva ursi | uva | Arctostaphylos uva-ursi
Vaccininum | vac |
Vaccinium myrtillus | vacc-m |
Valeriana officinalis | valer | Valeriana
Variolinum | vario |
Veratrum album | verat |
Veratrum viride | verat-v |
Verbascum thapsus | verb | Verbascum
Vespa crabro | vesp |
Viburnum opulus | vib |
Viburnum prunifolium | vib-p |
Vinca minor | vinc |
Viola odorata | viol-o |
Viola tricolor | viol-t |
Vipera berus | vip |
Viscum album | visc |
Wyethia helenioides | wye |
Xanthoxylum fraxineum | xan | Zanthoxylum americanum
Xerophyllum asphodeloides | xero | Xerophyllum
Yucca filamentosa | yuc |
Zincum gluconicum | zinc-gl | Zinc gluconate
Zincum metallicum | zinc | Zincum
Zincum oxydatum | zinc-o | Zinc oxide
Zincum phosphoricum | zinc-p |
Zincum valerianicum | zinc-val |
Zingiber officinale | zing | Zingiber
''';

/// The remedy a family name most often means, offered first when a label
/// prints only the family ("Natrum", "Kali"). Keyed by the family word.
const commonestInFamily = <String, String>{
  'abies': 'Abies nigra',
  'allium': 'Allium cepa',
  'ammonium': 'Ammonium carbonicum',
  'anacardium': 'Anacardium orientale',
  'antimonium': 'Antimonium tartaricum',
  'argentum': 'Argentum nitricum',
  'arsenicum': 'Arsenicum album',
  'aurum': 'Aurum metallicum',
  'baryta': 'Baryta carbonica',
  'berberis': 'Berberis vulgaris',
  'cadmium': 'Cadmium sulphuratum',
  'calcarea': 'Calcarea carbonica',
  'cannabis': 'Cannabis indica',
  'carbo': 'Carbo vegetabilis',
  'chininum': 'Chininum sulphuricum',
  'crotalus': 'Crotalus horridus',
  'cuprum': 'Cuprum metallicum',
  'echinacea': 'Echinacea angustifolia',
  'eupatorium': 'Eupatorium perfoliatum',
  'ferrum': 'Ferrum phosphoricum',
  'kali': 'Kali carbonicum',
  'lac': 'Lac caninum',
  'magnesia': 'Magnesia phosphorica',
  'manganum': 'Manganum aceticum',
  'mercurius': 'Mercurius solubilis',
  'natrum': 'Natrum muriaticum',
  'nux': 'Nux vomica',
  'plumbum': 'Plumbum metallicum',
  'ranunculus': 'Ranunculus bulbosus',
  'rhus': 'Rhus toxicodendron',
  'sulphur': 'Sulphur',
  'tarentula': 'Tarentula hispanica',
  'tuberculinum': 'Tuberculinum',
  'veratrum': 'Veratrum album',
  'viburnum': 'Viburnum opulus',
  'viola': 'Viola tricolor',
  'zincum': 'Zincum metallicum',
};
