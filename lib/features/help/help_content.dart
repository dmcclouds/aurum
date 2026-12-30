import '../../domain/free_limit.dart';
import '../../domain/guide.dart';

/// The complete user guide, shown in Settings › Help.
///
/// This is the one written source for how Aurum works. Any change to a
/// feature a user would need to know about updates this file in the same
/// change (see CLAUDE.md).
class HelpSection {
  const HelpSection(this.title, this.paragraphs);

  final String title;
  final List<String> paragraphs;
}

/// The topics in groups, as Help lists them. Every section is in exactly
/// one group (a test checks).
const helpGroups = <(String, List<String>)>[
  (
    'Getting started',
    ['What Aurum does', 'Adding a remedy', 'Combinations', 'Potencies'],
  ),
  (
    'Your inventory',
    [
      'How many, and where',
      'Locations and cases',
      'Kits',
      'To Buy',
      'Finding things',
      'Changing and deleting',
    ],
  ),
  ('Protocols and guides', ['Protocols', 'Protocols as text', 'Guides']),
  (
    'Your data',
    ['iCloud', 'Sharing with family', 'Import and export', 'Privacy'],
  ),
  ('Aurum', ['On iPad', 'Light and dark', 'Free and Pro', 'VeraLume']),
];

/// Topics to read next, listed at the end of a topic.
const helpRelated = <String, List<String>>{
  'What Aurum does': ['Adding a remedy'],
  'Adding a remedy': ['Combinations', 'Potencies'],
  'Combinations': ['Adding a remedy', 'Potencies'],
  'Potencies': ['Adding a remedy'],
  'How many, and where': ['Locations and cases', 'To Buy'],
  'Locations and cases': ['Kits', 'How many, and where'],
  'Kits': ['Locations and cases'],
  'To Buy': ['How many, and where'],
  'Finding things': ['Changing and deleting'],
  'Changing and deleting': ['Finding things'],
  'Protocols': ['Protocols as text', 'Guides'],
  'Protocols as text': ['Protocols', 'Import and export'],
  'Guides': ['Protocols'],
  'iCloud': ['Sharing with family', 'Privacy'],
  'Sharing with family': ['iCloud'],
  'Import and export': ['Protocols as text', 'iCloud'],
  'Privacy': ['iCloud'],
};

/// The text of an example as written in a file, when [paragraph] is one
/// (between ``` lines); else null.
String? helpExample(String paragraph) {
  const fence = '```';
  if (!paragraph.startsWith('$fence\n') || !paragraph.endsWith('\n$fence')) {
    return null;
  }
  return paragraph.substring(4, paragraph.length - 4);
}

/// The section with [title], or null.
HelpSection? helpSection(String title) {
  for (final section in helpSections) {
    if (section.title == title) return section;
  }
  return null;
}

/// Each paragraph holding every word of [query], with its section, in the
/// guide's order. A title that holds them all counts too, as its first
/// paragraph.
List<(HelpSection, String)> searchHelp(String query) {
  final words = query.toLowerCase().split(RegExp(r'\s+'))
    ..removeWhere((w) => w.isEmpty);
  if (words.isEmpty) return const [];
  bool hasAll(String text) {
    final lower = text.toLowerCase();
    return words.every(lower.contains);
  }

  return [
    for (final section in helpSections)
      if (hasAll(section.title))
        (section, section.paragraphs.first)
      else
        for (final paragraph in section.paragraphs)
          if (hasAll(paragraph)) (section, paragraph),
  ];
}

const helpSections = <HelpSection>[
  HelpSection('What Aurum does', [
    'Aurum keeps track of the remedies you have: what each one is, where it '
        'is, and how many. It does not suggest remedies or doses.',
  ]),
  HelpSection('Adding a remedy', [
    'Tap + and type the name. Abbreviations work: "arn" finds Arnica '
        'montana, and "nat-m" finds Natrum muriaticum.',
    'Type it all in one line to save time: "arn 200 boi" fills Arnica '
        'montana, 200C and Boiron. A number on its own reads as C.',
    'Scan barcode fills the details from a barcode you have saved before, or '
        'from the FDA directory. Many remedies are not listed there; fill it in '
        'once and Aurum knows that barcode from then on: the remedy, potency, '
        'brand, form, size and pellet size. A pellet size is never needed; '
        'one left out later does not clear the one it knows. To give a product '
        'you entered by hand its barcode, tap the scan button by Barcode, '
        'under More details; only the barcode changes.',
    'The FDA directory finds a barcode only when it holds the product’s '
        'NDC, the US drug code. Many do not: Boiron’s single remedy tubes, '
        'Newton’s bottles and some combinations carry a store code instead, '
        'and products sold outside the US are not listed. When a scan finds '
        'nothing, the barcode stays in the form: type the name, and a '
        'combination Aurum knows, such as ColdCalm, fills in its remedies. '
        'Save, and the next scan finds it.',
    'Read label takes a photo and reads it on your phone. Fit the remedy name '
        'in the frame; only what is inside it is read. If the name could be '
        'more than one remedy, choose it from the list or tap Other. Check each '
        'field before saving.',
    'The potency chips are the common ones: 6X, 6C, 12C, 30C, 200C and 1M. '
        'Type any other. Tap Form for the list: the forms you use most come '
        'first, Other lets you add your own, and None clears it.',
    'Notes and Tags are under More. Tap Tags to add one, or choose one you '
        'have used before.',
    'If you already have it, Aurum says You have this, and saving adds to '
        'it. Tap Save as new product instead to keep it separate, such as a '
        'different batch you want to tell apart.',
    'Choose where it goes under Location. If you have not, Save asks, '
        'with your last location highlighted and No location as a choice. '
        'Until you set up locations, there is nothing to ask.',
    'Save and add another keeps the brand, form, size and location, and '
        'puts the next one in the next free slot, so a shelf or a case goes '
        'in quickly. Tap the location to choose another.',
    'Choose Other at the top for supplements, flower essences and oils. '
        'A protocol can list one by its name, such as Vitamin D3, and Aurum '
        'checks it against your inventory too.',
  ]),
  HelpSection('Combinations', [
    'For a product with several remedies, choose Combination at the top, or '
        'tap Combination remedy under a name Aurum does not know. Only the '
        'name is needed; adding the remedies in it is optional.',
    'Type a known combination, such as ColdCalm, Calms Forté or a Newton '
        'formula, and Aurum fills in its remedies, as printed on its label. '
        "Where a brand's forms differ, such as HemCalm pellets and ointment, "
        'the form you choose picks the right list. If Aurum only knows '
        'another form, such as Camilia liquid for your tablets, it says so.',
    'Where a brand has two formulas of one name in the same form, Aurum '
        'asks which is on your label, by its NDC (printed as NDC '
        '55714-2491-1) and its potencies. Scanning the barcode picks it '
        'for you.',
    'Check them against your label.',
    'Where a label gives one remedy at several potencies, type them '
        'together: 4X, 10X, 30X. Potencies are suggested as you type, and '
        '"arn 30" in the name of one of its remedies fills Arnica montana at '
        '30C.',
    'Remedies lists single remedies. A potency you have only in a '
        'combination shows outlined with a diamond (6C ◆), and the '
        'combinations themselves are at the end, under Combinations, then '
        'anything else under Other products.',
    'A remedy page lists each combination under the potency it holds the '
        'remedy at; one that gives no potency is under Also in. A potency '
        'whose bottles are all used up says Out, with a red dot.',
    'A remedy page has a white tile with a bottle; a product page has the '
        'gold tile with its potency.',
  ]),
  HelpSection('Potencies', [
    'Remedies, at the top of the Inventory tab, shows each remedy once with '
        'a chip for each potency you have, under its letter. 30C ×3 means '
        'three of 30C.',
    'Ø is a mother tincture. A red dot marks a potency that is out.',
    'CK is Korsakovian, as Boiron prints it: 200CK. Typing 200K works too.',
  ]),
  HelpSection('How many, and where', [
    'Each product is one entry, however many you have and wherever they '
        'are. Location lists each place and how many are there: Container A '
        '· Slot 14, in Kitchen › Desk.',
    'Use − and + beside a location as you use one up or add one. Add to '
        'another location keeps some somewhere else. Tap a location to move '
        'what is there; it asks how many if there is more than one.',
    'When the last one goes, the product shows Out and is kept, with its '
        'notes and barcode. The message offers To Buy to put it on the list.',
    'Its place is kept too, marked Out, so you can see where it goes: in a '
        'case its slot stays taken. On the product page, + on that place '
        'restocks it. If you are not replacing it, tap Remove from there.',
    'In Products, the count at the top includes every one: a product with '
        'five in the kitchen and three in the car counts 8.',
  ]),
  HelpSection('To Buy', [
    'Tap Add to To Buy at the bottom of a product, or To Buy when the '
        'last one goes. '
        'The To Buy tab lists everything to buy, A to Z.',
    'To add any remedy, kept or not, tap + on To Buy: type its name, '
        'then tap a potency, or Any.',
    'Remedies you do not keep yet, from a protocol or +, are listed after '
        'them. Received opens Add filled in; saving takes them off.',
    'When it arrives, tap Received: choose how many and where they go. It '
        'starts where the last one was, and the product comes off the list.',
    'Swipe left for Note or Remove. A note (for eczema, 2nd line) shows '
        'under the name and goes once it is received or removed. Share list '
        'sends it as text, notes too.',
  ]),
  HelpSection('Locations and cases', [
    'Locations are set up only on the Locations tab, as an outline: tap + '
        'for a room or a bag, then open it and tap + for a shelf, a box or a '
        'case in it, as deep as you like: Office › Cabinet › Top shelf. Tap '
        'the arrow to open or close a level; tap a row to open it.',
    'Each location has a type, shown by its icon: Place (a room), '
        'Container (a cabinet, shelf, bag or box) or Case. A new one is a '
        'Place at the top level and a Container inside another; change it '
        'when you add or edit it.',
    'Choose Case for a case with numbered slots: one bottle to a slot. A '
        'case holds slots, not other locations. Everything in a case has a '
        'slot. The grid shows the standard abbreviation of each remedy, such '
        'as Arn. or Nat-m.; combinations and other products show their name.',
    'Tap an empty slot to put a product there: one you have, or a new one. '
        'If that product is also somewhere else, choose Moved from there or '
        'Add another. On a location without slots, tap Add a product, which '
        'works the same way. When you add to a case, Aurum puts it in the '
        'next free slot, shown under Location; tap it to choose another. '
        'When the case is full, choose a slot to share.',
    'A slot can hold more than one product: press and hold it and tap Add '
        'to slot.',
    'Press and hold a filled slot for Remove, Move, Add to slot, Add to To '
        'Buy and Open product. Removing the last one keeps the slot, marked Out; press and '
        'hold it again for Restock, or Remove from slot to free it.',
    'List shows a case one slot per row, with full names; Grid shows it as '
        'the box looks. Aurum remembers your choice.',
    "A location's ⋯ menu (on its page, or tap Edit on the Locations tab, "
        'or press and hold its row): Add a location inside; Edit renames it '
        'or changes its type; Move to puts it, with everything in it, inside '
        'another location or at the top level; Move contents empties it '
        'into another location; Delete location.',
    'To change the order, tap Edit on the Locations tab and drag a '
        "location by its handle, among those beside it. Open a location's "
        'level to change the order inside it.',
    'Moving into a case is checked first: every bottle needs an empty slot. '
        'If they do not all fit, nothing moves and Aurum says how many slots '
        'are free. The same goes for Select › Move.',
    'Deleting a location that holds anything asks first. Delete all deletes '
        'what is in it too; Keep products (Keep contents, when it holds '
        'locations) moves them up one level.',
  ]),
  HelpSection('Kits', [
    "Have a manufacturer's kit from Boiron, Helios or Washington "
        'Homeopathic? Tap Add kit at the top of Add, or Kits in Locations, '
        'and choose it. Aurum adds it as a case with every remedy in its '
        'slot, then opens it. A remedy you already have is added to that '
        'product.',
    "Slots follow the brand's list, which may differ from your case; move "
        'any remedy to its real slot. Check the contents against your kit.',
  ]),
  HelpSection('Finding things', [
    'Search by any mix of words: "arnica 1m", "kitchen boiron" or "out". '
        'A potency in the search matches that potency exactly. A misspelled '
        'name (Brionia) shows what it is close to under Close matches.',
    'In Remedies, a search for a remedy shows it and the combinations it '
        'is in, but not the other remedies in them. A search for a place or '
        'a brand shows every remedy in what it finds.',
    'To copy a name, press and hold the title of '
        'a remedy, product or protocol page, then tap Copy.',
    'With many remedies, the letters down the right of Remedies jump to '
        'that letter: tap one, or drag along them. With combinations, a + at the '
        'bottom jumps to them. Products sorted A to Z has them too.',
    'In Products, each row starts with its potency (30C, Ø for a mother '
        'tincture), COMBO for a combination, or a bottle for anything else, '
        'and ends with how many (×2), or Out, and To Buy. Sorted A to Z, '
        'they are in a card for each letter. On a location, ×2 counts '
        'those kept there.',
    'A remedy page groups its products under each potency, lowest first, '
        'a card each: where each is, and how many (×2). + at the top adds '
        'another, its name filled in.',
    'Products can be sorted A to Z or Recently added, to check an import or '
        'a kit you just added. Aurum remembers your choice.',
    'Filter narrows by To Buy or Out, type, potency, location, brand, form '
        'and tags. A location includes everything inside it; No location '
        'shows what has none. Clear, beside '
        'Filter, clears them all.',
    'Tap a tag on a product to see everything with that tag.',
    'Each product shows where most of it is, and how many other locations: '
        'Kitchen 4 · +2 more.',
    'Find, at the top of the Inventory tab, scans a barcode and shows how '
        'many you have and where, with − and + beside each location. Open '
        'product shows the rest. If you have none, Add it adds it.',
  ]),
  HelpSection('Changing and deleting', [
    'Open a product and tap Edit to change it or add a note.',
    'Press and hold a product for its locations with − and + (tap one to '
        'move it), Add to To Buy and Open product.',
    'To move or delete several at once, tap Select on the Inventory tab, '
        'tap each one (or All, which then turns to None), then choose Move, '
        'To Buy or Delete. Move moves every one of each product. Undo puts '
        'deleted products back.',
    'Delete remedy, at the bottom of a remedy page, deletes every product '
        'of it. Combinations that contain it stay. It asks first, and Undo '
        'puts them back.',
    'Delete product is at the bottom of its page. It asks first, and Undo '
        'puts it back.',
    'To start over, Settings › Delete all data deletes every product, '
        'location, protocol, guide and To Buy item, on all your devices and '
        'for everyone you share with. Type ERASE to confirm. Barcodes Aurum '
        'has learned are kept.',
  ]),
  HelpSection('Light and dark', [
    'Settings › Appearance picks Light or Dark. Automatic follows your '
        'iPhone.',
  ]),
  HelpSection('On iPad', [
    'Held sideways, a sidebar takes the place of the tabs at the bottom; '
        'its button at the top hides it and brings it back. Upright, it '
        'stays hidden until you tap that button.',
    'Inventory, Locations and Protocols keep their list on the left and '
        'open what you tap beside it, outlined in the list. Edit opens in '
        'its place; the list waits until you save or cancel.',
    'In Split View at a third of the screen, Aurum looks as it does on '
        'iPhone.',
  ]),
  HelpSection('iCloud', [
    'Your inventory is kept on your iPhone or iPad and copied through your '
        'own iCloud account to your other devices signed in to the same '
        'account. There is no Aurum account and no Aurum server.',
    'Settings shows when this device last synced, under iCloud sync; tap '
        'it to sync now. iCloud sync is on '
        'unless you turn it off there. Off, this device stops syncing; your '
        'iCloud copy and other devices keep everything, and turning it on '
        'again catches up.',
    'Deleting Aurum from this device leaves the copy in iCloud. Install it '
        'again, signed in to the same account, and everything returns. '
        'Without iCloud, back up first: Settings › Backup & Export.',
  ]),
  HelpSection('Sharing with family', [
    'Settings › Share with family invites people through Messages or Mail. '
        'For each person, choose Can make changes or View only. They need '
        'Aurum and their own iCloud account, and you need iCloud sync on.',
    'When they open the invitation, their iPhone shows your inventory '
        'instead of theirs. Theirs stays in their iCloud and comes back if '
        'they leave. With Can make changes, Join and add my products '
        'brings the ones they already have into yours.',
    'View only shows everything but changes nothing: there is no Add, Edit '
        'or Delete. Under Inventory it says Shared with you · View only; '
        'tap that to open Settings.',
    "To change someone's permission or stop sharing, open Share with family "
        'again. To leave an inventory shared with you, tap it in Settings.',
    'Your Pro covers everyone you share with: with Can make changes, they '
        'add as many products, protocols and guides as you can.',
  ]),
  HelpSection('Protocols', [
    'Protocols and guides have their own tab. Not using them? Turn them '
        'off in Settings › Protocols: the tab goes, and everything in it is '
        'kept. Importing or opening a shared protocol turns them back on.',
    'A protocol is your own record of remedies for a condition. Aurum keeps '
        'what you enter and checks it against your inventory. It never '
        'suggests one.',
    'Tap + on the Protocols tab and choose New protocol. Add its condition, '
        'then its remedies as in Add: "bry 30" is Bryonia alba 30C, or pick '
        'the name and tap a potency (ones you have come first, in green). '
        'With two remedies or more, Taken says how: And (each separately), '
        'Alternate (one, then the other at the next dose), Mixed (together, '
        'in one dose, or at the same time) or Or (choose one); ⓘ explains. '
        'How often takes any words ("2D, 10 drops"), and Reads as spells out '
        'its shorthand (2D: twice a day). Shorthand Aurum does not know is '
        'shown as typed.',
    'A combination Aurum knows (ColdCalm, Traumeel) can be a remedy: type '
        'its name. It shows COMBO in place of a potency, and counts as on '
        'hand when you have a combination of that name.',
    'If a protocol says the form to take (Arnica 200C, in liquid), tap the '
        'remedy and choose Form: Arnica montana · liquid. Pellets, tablets '
        'and liquid stand in for each other, as pellets can be dissolved in '
        'water. A cream, ointment, gel, lotion, oil or spray counts as on '
        'hand only when you have it in that form, and stands in for nothing '
        'else. On To Buy, the form becomes its note.',
    'For how much to take each time (two drops, five tablets), tap the '
        'remedy and choose Dose. It shows under the name.',
    'Some remedies in a step can be taken their own way: Arnica, '
        'alternating with Rhus tox and Ruta mixed. Add all three, tap Group, '
        'tick Rhus tox and Ruta, choose Mixed and tap Group (or tap Rhus tox '
        'and choose Group with). A group is And, Mixed, Or or Alternate, '
        'never the same as its step, and at least one remedy stays outside '
        'it. Tap a remedy in a group to change it, take it out or remove it; '
        "a group left with one remedy is that remedy again. The group's ⋯ "
        'sets its How often, or chooses Separate or Remove.',
    'Inside a group, remedies can be mixed as one side of it: tap Rhus tox, '
        'choose Mix with, tick Ruta and tap Mix. The mix has a box and a ⋯ '
        'of its own, and holds remedies only.',
    'How often is one for all the remedies, or each its own: tap a remedy '
        'and type one, and the others keep the one for all. One How often '
        "for all goes back, keeping the first remedy's; Undo puts each one's "
        'own back.',
    "A group's How often is at its top. In an And or Or group, each remedy "
        'can have its own instead. A Mixed group is one dose, and an '
        'Alternate group takes turns, so each has one How often.',
    'Under the remedies, + Add offers If, for what to take if something '
        'applies (If worse from any movement, then take Bryonia alba 30C), '
        'and Later, for what comes after (after 3 days).',
    'Each note says what it is for: Protocol note for the whole protocol, '
        'Note for the 2nd line for that line. In a Multi-line protocol, a '
        "line's note says when to move on (Next line if no change in 2 "
        "days). ✕ removes a line's note, an If or a Later.",
    'A number alone reads as C: 200 is 200C. 3, 6 and 12 alone are asked, '
        'as they are as often X. To change the scale, tap the remedy and '
        'choose Change potency.',
    'When more than one potency will do, tap the remedy in Edit and choose '
        'Or another potency: Hypericum perforatum 30C or 200C. One potency '
        'only goes back to one. Adding it to To Buy asks Which potency to '
        'buy?, and to the inventory which to add.',
    'Source says who or what a protocol came from (Banerji, a book, My '
        'notes); the ones you have used are suggested. Reference says '
        'exactly where: a page, a lesson or a web address, which opens in '
        'Safari. In the list, each protocol is titled by its type or '
        'condition, with its source and reference under it.',
    'For lines tried in order, as Banerji gives them, turn on Multi-line '
        'protocol and tap Add 2nd line. On the protocol, tap 2nd line to '
        'see it; with five lines or more, a menu lists them and ‹ › step '
        "through. Lines are numbered by their order; a line's ⋯ moves or "
        'removes it. Turning Multi-line off keeps only the 1st line, after '
        'asking, and moves its note to the protocol note.',
    'Several protocols for one condition? Make each its own: ⋯ › Add '
        'another for Fever starts one, and the list groups them. Each lists '
        'the others under Also for.',
    'A condition can have types, as a repertory does: Cough › Gagging, '
        'Cough › Phlegm. In Edit, type the condition, then its Type; the '
        'types you already use are offered. In the list, they sit under '
        'Cough. A type is optional, and goes one level only.',
    'Tap a condition’s heading to open or close it; closed, it lists its '
        'types, as many as fit. Aurum remembers which are open; with more than 10 '
        'conditions, they start closed, and a search shows everything open. '
        'Collapse All, at the right of the Filter row, closes them all, and '
        'Expand All opens them. Under them, how many protocols and guides '
        'there are, or how many a search finds. With many conditions, the '
        'letters down the right jump to them, as on Inventory.',
    'Press and hold a heading for Rename, which changes the condition on '
        'all its protocols, or Move Under, which makes it a type of another: '
        'Colds under Colds and Flu becomes Colds and Flu › Colds. A '
        'condition with types of its own cannot move.',
    'In Edit, tap a remedy to change it (search every remedy), change its '
        'potency, or remove it.',
    'Tap the star on a protocol to add it to Favorites, at the top of the '
        'Protocols tab. With family sharing, everyone sees the same '
        'Favorites.',
    'Other names for a condition (Common cold, Coryza) go in Edit › Also '
        'called: type each and tap +. Every protocol for the condition is '
        'found by them.',
    'To start from a protocol or guide you have, open it and choose ⋯ › '
        'Duplicate. Nothing is added until you tap Save.',
    'To send a protocol to someone with Aurum, open it and choose ⋯ › '
        'Share. It goes as a file (Fever.aurum), with its notes but not your '
        'tags. Opening it on their iPhone opens Aurum’s import.',
    'To send several, tap Select at the top of the Protocols tab, tick '
        'protocols and guides (or Select all), then Share. A guide brings '
        'the protocols it opens, lightly ticked as Shared with the guide, '
        'not deleted.',
    'To delete several, tap Select, tick them, then Delete. Only what you '
        'tick is deleted: a guide’s protocols stay. Undo brings them back.',
    'Opening a guide someone sent adds it with all its protocols. Ones you '
        'already have word for word are not added twice.',
    'Protocols take tags like products, from the same list. Filter on the '
        'Protocols tab shows the ones with a tag.',
    'Search on the Protocols tab looks through everything in your '
        'protocols. It forgives typos and other forms of a word, and lists '
        'protocols worded differently under Close matches: muscle aches '
        'finds Sore muscles. When no words match, your iPhone’s own '
        'language model suggests protocols close in meaning; nothing leaves '
        'the phone.',
    'Tap a tag that protocols share to see its protocols and products on '
        'one page. Search either tab for a tag: Inventory offers its '
        'protocols, and Protocols its products, in one line that opens it.',
    'With Protocols on, a product’s page lists the protocols that use its '
        'remedy, at its potency or any. A remedy’s page lists every protocol '
        'with it, at any potency, each with the potency it gives. Tap one to '
        'open it.',
    'A protocol page shows a line’s remedies first, then each If (amber) '
        'and Later (blue) in a card of its own, with the line’s note at the '
        'top. How often is at the top right of a card when it is for all, '
        'and under each remedy when each has its own. Between remedies: '
        'AND, ALTERNATE WITH, MIXED WITH or OR; tap one for what it means. A '
        'group is a box headed by how it is taken, e.g. MIXED TOGETHER.',
    'Shorthand, at the end, spells out each one the protocol uses: 1D to '
        '12D, eH, e3H, e15min, eoD, e3D, e2W, VMB (very much better), SOS '
        '(as needed, in an acute situation) and prn, and the Latin BID (or '
        'BD), TID, QID and q4h. Anything else is shown as written, never '
        'guessed.',
    'Each remedy shows whether you have it: a green tick and where it is '
        '(Case B · Slot 14, +1 when in more than one place), an amber ≈ for '
        'another potency (Have 200C, to use until you get the right one), '
        'Missing with + when you have none, and ? for something to confirm. '
        'Tap one you have to open it, or one you do not have to add it to '
        'To Buy or your inventory.',
    'Aurum never guesses: a name it would have to correct, one that could '
        'be several remedies, or a list of potencies ("30C, 200C") shows ? '
        'until you tap it and choose. "30C or 200C" means either will do: '
        'having one counts as on hand.',
    'To bring in protocols you have written down, write them as text and '
        'choose the file in Settings › Import: see Protocols as text.',
    'Importing only ever adds. A protocol for a condition you already have '
        'shows Adds to your Fever and goes beside yours; untick it if you '
        'did not mean to. One word for word the same as yours shows Already '
        'in your Fever and is left unticked, so importing a file again '
        'makes no copies.',
    'A file of many protocols can be searched, as on Protocols: tick the '
        'ones you want, search again, then import them together. Select all '
        'and Select none are for those found.',
    'Tap the eye on a protocol to see it in full before importing, beside '
        'your own for the same condition. Edit there changes it first, in '
        'the usual editor: Done takes you back to the list, where it shows '
        'Edited. Nothing is saved until you tap Import.',
    'Names Aurum is not sure of are asked once each before anything is '
        'added: choose the remedy, search every remedy with Choose another '
        'remedy, or keep the name as written. Above the choices are the '
        'protocols it is in: tap one to read it first. A name you settle is '
        'settled the same way next time.',
  ]),
  HelpSection('Protocols as text', [
    'Have protocols in notes, a document or on paper? Write them as text '
        'and import them all at once, or enter each one in the editor (+ on '
        'the Protocols tab). Either way they are the same protocols.',
    'Let an AI chat write them: in Settings › Import, tap Protocols as '
        'text › Copy instructions for AI. Paste them into the chat you use, '
        'then your notes. If your notes leave out what a protocol is for, '
        'or could be read more than one way, the chat asks you first, and '
        'marks FLAG: whatever stays unclear. Copy its reply and tap Paste '
        'protocols. Aurum '
        'reads it as it would a file, and asks about anything unsure; '
        'check each protocol before importing. Aurum sends nothing '
        'anywhere itself.',
    'You can paste several protocols at once, from any app. Text inside '
        'a code block is read on its own, so the words around it do no '
        'harm.',
    'Get the template in Settings › Import › Protocols as text. It is a '
        'filled-in example: change it in Notes or any app that saves plain '
        'text (.txt), then choose it in Settings › Import.',
    'Each protocol starts with CONDITION:, and the next CONDITION: starts '
        'the next (a line of --- between them is optional). Keywords are in '
        'capitals. Only CONDITION: is needed; the others are AKA: (other '
        'names), SOURCE: (who or what it came from), REFERENCE: (a page or a '
        'web address), TAGS:, NOTE: and FAVORITE: yes. Separate several with '
        '";". More lines of a note go indented under NOTE:. At the top, '
        'NOTE: is the protocol note; last in a LINE, that line’s note. A '
        'protocol of one line has one NOTE:, at the top or after its '
        'remedies, not both.',
    '```\nCONDITION: Cold; Chills\nAKA: Coryza\nSOURCE: Dr. Lee\nREFERENCE: p. 12\nTAGS: winter\nNOTE: Rest.\n  Keep warm.\n```',
    'A condition’s type follows it after ›, as in the editor; > reads the '
        'same. One › at most:',
    '```\nCONDITION: Cough › Gagging\n```',
    'Write each remedy with its potency: Arnica 30C. Between remedies, the '
        'words of Taken in the editor: AND (each, separately), OR (any one), '
        'MIXED (together, in one dose) or ALTERNATE: one kind in a step. '
        'FREQUENCY:, indented under the remedies, says how often. Older '
        'files with + for mixed and # for alternate still read.',
    '```\nBryonia 30C ALTERNATE Rhus tox 30C\n  FREQUENCY: e2H\n```',
    'A combination product goes by its name alone, as one remedy: '
        'Arsenicum album 6C OR AllergyCalm.',
    'When a protocol says what form to take a remedy in, write FORM: under '
        'it, like FREQUENCY:; leave it out for any form. A remedy with a '
        'form goes on a line of its own; the forms are those of Add '
        '(pellets, tablets, liquid, cream and the rest). A topical keeps its '
        'name as written, with no FORM: Calendula cream is a remedy of its '
        'own, for you to confirm.',
    'How much to take each time goes on DOSE:, under the remedy, in the '
        'words of the protocol. Like FORM:, a remedy with DOSE: goes on a '
        'line of its own.',
    '```\nHelleborus niger 30C\n  FORM: liquid\n  DOSE: two drops\n  FREQUENCY: two doses daily\n```',
    '```\nArnica montana 200C\n  FORM: liquid\n  FREQUENCY: e2H\nALTERNATE Bellis perennis 30C\n  FREQUENCY: e2H\n```',
    'A small "or" between potencies means any of them will do: Arnica 30C '
        'or 200C or 1M. A number alone, like 200, is read as 200C only if '
        'you turn that on when importing.',
    'To give each remedy its own frequency, put each on a line of its own, '
        'starting with the join:',
    '```\nPulsatilla nigricans 30C\n  FREQUENCY: 3 times a day\nOR Kali bichromicum 30C\n  FREQUENCY: e4H\n```',
    'Brackets make a group taken its own way: Arnica, '
        'alternating with Rhus tox and Ruta mixed together. A group '
        'is never joined the same way as the remedies around it.',
    '```\nArnica montana 30C ALTERNATE (Rhus tox 30C MIXED Ruta graveolens 30C)\n  FREQUENCY: e3H\n```',
    'Inside a group, remedies mixed together can be one side of it, in '
        'brackets of their own. Only a mix goes inside a group, and nothing '
        'deeper:',
    '```\nArnica montana 30C AND (Bryonia alba 30C ALTERNATE (Rhus tox 30C MIXED Ruta graveolens 30C))\n  FREQUENCY: e3H\n```',
    'To give each remedy of an AND or OR group its own frequency, put ( '
        'and ) on lines of their own, with the remedies indented between '
        'them:',
    '```\nArnica montana 30C\n  FREQUENCY: 3 times a day\nAND (\n  Bryonia alba 30C\n    FREQUENCY: every 2 hours\n  OR Rhus tox 30C\n    FREQUENCY: every 4 hours\n)\n```',
    'IF, with when, is what to take if something applies; LATER, with when '
        'if you like, is what comes after. Their remedies go indented under '
        'them.',
    '```\nRhus tox 30C\n  FREQUENCY: 3 times a day\nIF worse from any movement\n  Bryonia alba 30C\n    FREQUENCY: as needed\nLATER after 2 weeks\n  Calcarea fluorica 6X\n    FREQUENCY: twice a day\n```',
    'A protocol can be IFs alone, with nothing before them: each IF is '
        'then a case of its own.',
    'For lines tried in order, write LINE 1, LINE 2 and so on, with what '
        'is in each line indented under it and NOTE: last for its note. '
        'Leave LINE out for a protocol of one line.',
    '```\nLINE 1\n  Aconitum napellus 30C\n    FREQUENCY: e2H\n  NOTE: Next line if no change in a day\nLINE 2\n  Spongia tosta 30C\n    FREQUENCY: 3 times a day\n```',
    'From notes: a nickname ("Sprain mix") becomes the remedies it stands '
        'for. Words that are not remedies ("warm salt water gargle") go in '
        'NOTE:. A choice between two groups becomes two protocols for the '
        'condition, each with its own SOURCE:.',
    'Aurum reads every line before adding anything. What it cannot read is '
        'listed by line number, in plain words: fix those lines and choose '
        'the file again. When only some protocols have a problem, the others '
        'can be imported now, and the ones to fix are listed above them. '
        'Names Aurum is unsure of are yours to confirm.',
    'A protocol that is not ready can wait in the file: write FLAG: under '
        'its CONDITION:, with what it needs. Aurum leaves it out of the '
        'import, whatever the rest of it says, and counts it as flagged. '
        'Delete the FLAG: line once it is fixed.',
    '```\nCONDITION: Abscess\nFLAG: Which remedy alternates with Hepar sulph?\n```',
    'Export › Protocols in Settings › Backup & Export writes all your '
        'protocols this way, to read, print or change anywhere.',
  ]),
  HelpSection('Guides', [
    'A guide is your own questions, leading to the remedies or protocols '
        'you choose, for when you need to decide quickly. Aurum ships no '
        'guides and never suggests what one should say. Guides live at the '
        'top of the Protocols tab.',
    'Tap + on the Protocols tab and choose New guide. Give it a title, then '
        'write the first question. Answers start as Yes and No: rename '
        'them (Not sure is just another answer), and add up to $maxAnswers. '
        'Source, Reference and Tags go at the bottom: where the guide came '
        'from, shown on its first screen.',
    'A guide can start with a step instead: tap Starts with and choose '
        'Remedies, Protocols or A note. What was first follows it, under '
        'Next. To take the first step away again, tap Starts with and '
        'choose Remove the first step.',
    'Tap › on an answer to say what follows: another question, or a step '
        '(remedies, protocols, or a note). Questions can go as deep as you '
        'like. The path above (Cough › Dry › Yes) shows where you are; tap '
        'any part to go back to it.',
    'Remedies can be in groups, as alternatives (+ Or). Taken, '
        'How often and + Add (If, Later) work as in a protocol. With '
        'more than one group, each can have a Note for these remedies; '
        'Note for this step is for the whole step.',
    'A step can lead on: Add a follow-up puts a button under it, named '
        'No better to start (rename it: Next, Still feverish), up to '
        '$maxAnswers. Tap › on it to say what follows, as for an answer. '
        'With no follow-ups, the guide ends at that step.',
    'A step with protocols lists every protocol under its condition, its '
        'types inside it. Tick a condition to open all of its protocols, its '
        'types and new ones too; tick a type for that type only, or single '
        'protocols, from any condition. Changing a protocol changes '
        'what the guide leads to. With more than one, turn on Choose one to '
        'say they are alternatives; or use the note to say which to start '
        'with.',
    'Go to a step in this guide sends an answer to a question or step '
        'already there, to join another path or go back to an earlier one. '
        'It is the same step: changing it changes it for every way to it. '
        'Unlink gives one its own copy. Copy from starts from a copy of a '
        'question (with all that follows it) or a step.',
    'Go to another guide carries on from that guide’s start; '
        'the path above says which guide it came from, and Back returns. '
        'Sharing a guide sends the guides it goes to. Deleting one that '
        'others go to asks first; they then show it as deleted.',
    'Try it runs the guide from the question you are on, without saving. '
        'The bar at the top shows how deep you are; each answer’s icon '
        'and colour say where it leads. Map shows the whole guide at once: '
        'questions are square, steps round and coloured by kind, ringed '
        'where the guide ends. A Go to is a dashed chip saying where it '
        'goes: tap it to go there. Also from shows every way to a step. '
        'Tap a box to edit it. The first '
        'question says how many answers are still to fill in.',
    'Tap a guide to run it: tap the answers, and it shows where your guide '
        'leads: each protocol as a card. Open it to see its remedies and '
        'which you have. The bar at the top shows how far along you are. '
        'Under it, one line shows your last answer and how many: tap it '
        'to see them all, and tap one to answer it again. Back undoes '
        'the last.',
    'Guides take tags and Favorites like protocols, and search finds '
        'them by any word in them. ⋯ › Share sends a guide as a file with '
        'the protocols it opens. Family sharing includes your guides.',
  ]),
  HelpSection('Free and Pro', [
    'The free version holds $freeProductLimit products, $freeProtocolLimit '
        'protocols and $freeGuideLimit guide, with every feature. Pro is a '
        'single payment that removes these limits, on all your devices and '
        'for your Family Sharing group.',
    "In an inventory shared with you, its owner's Pro decides, for "
        'everyone in it: when they have Pro, you add freely; when they '
        "don't, its free limits apply, whatever you bought. Your own "
        'inventory goes by your own.',
    'A product counts once, however many you have. Out ones count, as they '
        'are still in your inventory; deleted ones do not.',
    'Without Pro, you can still view, edit and move everything you have, '
        'and put any of it on To Buy, however many that is.',
    'Bought Pro on another device, or reinstalled? Aurum finds it on its '
        'own; if it does not, Settings › Restore purchase.',
    'On the free version, an import says first how many will come in.',
    'Need help with a purchase? Settings › Copy ID copies the ID that '
        'identifies it, to send with your question.',
  ]),
  HelpSection('Import and export', [
    'Settings › Backup & Export › Back up saves everything in Aurum in one '
        'file: products, locations, learned barcodes, protocols, guides, To '
        'Buy and your choices in Settings. Save it in Files, or send it anywhere.',
    'To restore a backup, open the file, or choose it in Settings › Import. '
        'Aurum asks first: everything in Aurum now is replaced, on every '
        'device. A backup restores only in your own inventory, not one '
        'shared with you.',
    'Export › Inventory saves your inventory as a CSV file: a row for each '
        'place a product is in, then one for each location, empty ones too. '
        'Importing it brings everything back as it was.',
    'In Settings › Import, Choose a file tells what kind it is: a backup, an Aurum file someone sent, protocols as text '
        '(see Protocols as text), or products from a CSV file. Paste '
        'protocols reads protocols you have copied, with no file.',
    'Export › Protocols saves your protocols as text, which Import reads '
        'back.',
    'For products, Import reads a CSV file. Only a Name column is needed. '
        'Locations are matched by name, or created; write nested ones as '
        '"Office > Cabinet".',
    'Before importing, Aurum lists the products the file will add, and a '
        'note for each row it could not read fully: a row with no name is '
        'skipped; a potency it does not know is left blank.',
    'Anything already in your inventory is not added twice: choose Add '
        'quantities or Skip.',
  ]),
  HelpSection('Privacy', [
    'Aurum has no account, no ads and no tracking.',
    "Your inventory is shared only with people you invite, through Apple's "
        'iCloud sharing.',
    'Label photos are read on your device and never sent anywhere.',
    'Scanning a barcode sends only its number to the FDA directory, to look '
        'the product up. Nothing that identifies you is sent with it.',
  ]),
  HelpSection('VeraLume', [
    'If you also use VeraLume, Aurum leaves VeraLume a list of the remedies '
        'you have and where they are, on this device only. Nothing from '
        'VeraLume comes back to Aurum.',
  ]),
];
