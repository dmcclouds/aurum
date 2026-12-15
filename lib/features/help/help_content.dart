import '../../domain/free_limit.dart';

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

const helpSections = <HelpSection>[
  HelpSection('What Aurum does', [
    'Aurum keeps track of the remedies you have: what each one is, where it '
        'is, and how much is left. It does not suggest remedies or doses.',
  ]),
  HelpSection('Adding a remedy', [
    'Tap + and type the name. Abbreviations work: "arn" finds Arnica '
        'montana, and "nat-m" finds Natrum muriaticum.',
    'Type it all in one line to save time: "arn 200 boi" fills Arnica '
        'montana, 200C and Boiron. A number on its own reads as C.',
    'Scan barcode fills the details from a barcode you have saved before, or '
        'from the FDA directory. Many remedies are not listed there; fill it in '
        'once and Aurum knows that barcode from then on. To give a product '
        'you entered by hand its barcode, tap the scan button by Barcode, '
        'under More details; only the barcode changes.',
    'Read label takes a photo and reads it on your phone. Fit the remedy name '
        'in the frame; only what is inside it is read. If the name could be '
        'more than one remedy, choose it from the list or tap Other. Check each '
        'field before saving.',
    'The chips under Potency and Form are the ones you use most. More… lists '
        'every form, and Other… adds your own.',
    'Save and add another keeps the maker, form, size and location, and moves to '
        'the next free slot, so a shelf or a case goes in quickly.',
    'Choose Other at the top for supplements, flower essences and oils.',
  ]),
  HelpSection('Combinations', [
    'For a product with several remedies, choose Combination at the top, or '
        'tap Combination remedy under a name Aurum does not know. Only the '
        'name is needed; adding the remedies in it is optional.',
    'Type a known combination, such as ColdCalm, Calms Forté or Traumeel, '
        'and Aurum fills in its remedies, as its maker lists them with the '
        "FDA. Where a brand's forms differ, such as HemCalm pellets and "
        'ointment, the form you choose picks the right list. If Aurum only '
        'knows another form, such as Traumeel ointment for your tablets, it '
        'says so.',
    'Check them against your label.',
    'Where a label gives one remedy at several potencies, type them '
        'together: 4X, 10X, 30X.',
    'A remedy page lists the combinations it is also in, under Also in.',
  ]),
  HelpSection('Potencies', [
    'Remedies, at the top of the Inventory tab, shows each remedy once with '
        'a chip for each potency you have. ×3 means three bottles in all.',
    'Chips are coloured by range: Ø (mother tincture), X, below 30C, 30C, '
        '200C, 1M and up, and LM. A dot marks one that is Low or Empty.',
    'CK is Korsakovian, as Boiron prints it: 200CK. Typing 200K works too.',
  ]),
  HelpSection('Quantity', [
    'Identical bottles in the same location are one product with a quantity. '
        'Set it with − and + on the product, or tap the number to type it.',
    'Adding something you already have in the same location asks whether to add '
        'to it, so one thing is never two entries. The same remedy in another '
        'location, or from another maker or in another size, is its own product.',
    'The level is for the one in use. With more than one, setting Empty opens '
        'the next: the quantity drops by one and the level is cleared.',
    'The count at the top of the Inventory tab includes every bottle: three '
        'products with a quantity of five each make 15.',
  ]),
  HelpSection('Levels and the Reorder list', [
    'Level is optional. Set Full, Half, Low or Empty on the product with one '
        'tap; tap it again to clear it. Only a level you set is shown.',
    'Setting the last one of a product to Low or Empty adds it to the '
        'Reorder list, on the Reorder tab. You can also add anything by hand.',
    'On the list, tap Ordered when you order it and Received when it arrives, '
        'and choose its location. An empty one is replaced and its level '
        'cleared; otherwise the new one adds one to the quantity.',
    'The list is grouped by shop. Share sends it as text. Add a "Link to buy '
        'again" to a product to open its shop page from the list.',
    'Products expiring within three months are shown under Expiring.',
    'Expiration reminders are off unless you turn them on in Settings. Then, on '
        'the 1st of a month, a notification lists what expires that month. '
        'They are set on this device only.',
  ]),
  HelpSection('Locations and cases', [
    'In Locations, tap + to add where you keep things. Locations can sit inside '
        'other locations, as deep as you like: Office › Cabinet › Top shelf. Set '
        'this with Located in.',
    'Turn on Numbered slots for a case or box. The case shows every slot, with '
        'the remedy in each and the empty ones marked. Tap an empty slot to '
        'add a remedy to it. Aurum suggests the first free slot.',
    'List shows a case one slot per row, with full names; Grid shows it as '
        'the box looks. Aurum remembers your choice.',
    'A slot can hold more than one. Saving or moving into a filled slot '
        'asks: Keep '
        'both, Replace (the other stays in the case, out of its slot) or the '
        'next free slot.',
    'To rename a location or put it somewhere else, use Edit location; everything '
        'in it goes with it. To empty it into another location, use Move '
        'contents. Into a case, remedies keep their slot numbers where those '
        'are free.',
    'Save a filled case as a template, then use Fill from a template on '
        'another case to fill its empty slots in one step.',
    'Deleting a location that holds anything asks first. Delete all deletes '
        'what is in it too; Keep products moves them up one level.',
  ]),
  HelpSection('Kits', [
    'Have a kit from Boiron, Helios or Washington Homeopathic? Tap Kits in '
        "Locations, or Add a kit here in a location's menu, and choose it. "
        'Aurum adds it as a case with every remedy in its slot.',
    "Slots follow the maker's list, which may differ from your case; move "
        'any remedy to its real slot. Check the contents against your kit.',
  ]),
  HelpSection('Finding things', [
    'Search by any mix of words: "arnica 1m", "kitchen low" or "boiron 30c". '
        'A potency in the search matches that potency exactly.',
    'Filter narrows by status, type, potency, location, maker, form and tags. A '
        'location includes everything inside it. The × on Filter clears '
        'them all.',
    'Save a filter as a view to come back to it with one tap. Press and hold a '
        'view to rename or delete it.',
    'Find, at the top of the Inventory tab, scans a barcode and shows where '
        'that product is, or what it is if you have none. Tap Empty, Low or '
        'Add to Reorder list right there; with spares, Used one opens the '
        'next.',
  ]),
  HelpSection('Changing and deleting', [
    'Open a product and tap Edit to change it. Delete is at the bottom of '
        'its page.',
    'Swipe a product left and tap Delete. On the Reorder list, the same '
        'swipe takes it off the list.',
    'Press and hold a product, a filled slot or a location for a quick '
        'menu: level, quantity, move, the Reorder list, or delete. Delete '
        'asks first, because it deletes the product, not just its slot.',
    'To change or delete several at once, tap Select on the Inventory tab, '
        'tap each one, then choose what to do.',
    'After a delete, Undo puts it back.',
    'To start over, Settings › Delete all data deletes every product, '
        'location and template on all your devices. Type ERASE to confirm. '
        'Barcodes Aurum has learned are kept.',
  ]),
  HelpSection('Light and dark', [
    'Settings › Display picks Light or Dark. Automatic follows your '
        'iPhone.',
  ]),
  HelpSection('iCloud', [
    'Your inventory is kept on your iPhone or iPad and copied through your '
        'own iCloud account to your other devices signed in to the same '
        'account. There is no Aurum account and no Aurum server.',
    'Settings shows when your devices last synced. iCloud sync is on '
        'unless you turn it off there. Off, this device stops syncing; your '
        'iCloud copy and other devices keep everything, and turning it on '
        'again catches up.',
    'Deleting Aurum from this device leaves the copy in iCloud. Install it '
        'again, signed in to the same account, and everything returns. '
        'Without iCloud, export first: Settings › Export.',
  ]),
  HelpSection('Sharing with family', [
    'Settings › Share with family invites people through Messages or Mail. '
        'For each person, choose Can make changes or View only. They need '
        'Aurum and their own iCloud account.',
    'When they open the invitation, their iPhone shows your inventory '
        'instead of theirs. Theirs stays in their iCloud and comes back if '
        'they leave. With Can make changes, they can add the products they '
        'already have to yours when they join.',
    'View only shows everything but changes nothing: there is no Add, Edit '
        'or Delete.',
    "To change someone's permission or stop sharing, open Share with family "
        'again. To leave an inventory shared with you, tap it in Settings.',
  ]),
  HelpSection('Free and Pro', [
    'The free version holds $freeProductLimit products, with every feature. '
        'Pro is a single payment that removes the limit, on all your devices '
        'and for your Family Sharing group.',
    'A product counts once, whatever its quantity. Deleted products do not '
        'count. Empty ones do, because they are still on your shelf and your '
        'list.',
    'Without Pro, you can still view, edit, move and reorder everything you '
        'have, however many that is.',
    'Bought Pro on another device, or reinstalled? Settings › Restore '
        'purchase.',
    'Need help with a purchase? The Customer ID at the bottom of Settings '
        'identifies it. Tap it to copy.',
  ]),
  HelpSection('Import and export', [
    'Settings › Export makes a CSV file of everything, which opens in Excel, '
        'Numbers or Google Sheets.',
    'Settings › Import reads a CSV file, such as a list saved from one of '
        'those. Only a Name column is needed. Locations '
        'are matched by name and created if they are new; write nested locations '
        'as "Office > Cabinet". Commas, semicolons or tabs all work.',
    'Dates can be written 2027-12, 12/2027, 12/31/2027 or Dec 2027. A date '
        'that cannot be read is left blank and listed after the import.',
    'Anything already in your inventory, in the same location, is not added '
        'twice: choose Add quantities or Skip.',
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
