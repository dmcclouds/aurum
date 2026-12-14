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
    'Tap + and type the name. Abbreviations and other names work: "arn" '
        'finds Arnica montana, and "nat-m" or "Natrium chloratum" finds Natrum '
        'muriaticum.',
    'Type it all in one line to save time: "arn 200 boi" fills Arnica '
        'montana, 200C and Boiron. A number on its own reads as C.',
    'Scan barcode fills the details from a barcode you have saved before, or '
        'from the FDA directory. Many remedies are not listed there; fill it in '
        'once and Aurum knows that barcode from then on.',
    'Read label takes a photo of the label and reads it on your phone. Fit '
        'the remedy name in the frame; only what is inside it is read. It '
        'knows full names, other names and abbreviations, and allows for a '
        'misread letter. If the name could be '
        'more than one remedy, choose it from the list or tap Other. Check each '
        'field before saving.',
    'Save and add another keeps the maker, form, size and place, and moves to '
        'the next free slot, so a shelf or a case goes in quickly.',
    'Not seeing the form or unit you need? Choose Other and type it. Aurum '
        'offers it again next time.',
    'Choose Combination for a product with several remedies, and Other for '
        'supplements, flower essences, tinctures and oils.',
    'Type a known combination, such as ColdCalm, Calms Forté or Traumeel, '
        'and Aurum fills in its remedies, as its maker lists them with the '
        'FDA. Check them against your label. For any other, tap Combination '
        'remedy: only the name is needed; adding its remedies is optional.',
    'Where a label gives one remedy at several potencies, type them '
        'together: 4X, 10X, 30X.',
    'A remedy page lists the combinations it is also in.',
  ]),
  HelpSection('Quantity', [
    'Identical bottles in the same place are one product with a quantity. '
        'Set it with − and + on the product, or tap the number to type it.',
    'Adding something you already have in the same place asks whether to add '
        'to it, so one thing is never two entries. The same remedy in another '
        'place, or from another maker or in another size, is its own product.',
    'The level is for the one in use. With more than one, setting Empty opens '
        'the next: the quantity drops by one and the level is cleared.',
    'The count at the top of the Inventory tab includes every bottle: three '
        'products with a quantity of five each make 15.',
  ]),
  HelpSection('Levels and the shopping list', [
    'Level is optional. Set Full, Half, Low or Empty on the product with one '
        'tap; tap it again to clear it. Only a level you set is shown.',
    'Setting the last one of a product to Low or Empty adds it to the '
        'shopping list in the Reorder tab. You can also add anything by hand.',
    'On the list, tap Ordered when you order it and Received when it arrives, '
        'and choose its location. An empty one is replaced and its level '
        'cleared; otherwise the new one adds one to the quantity.',
    'The list is grouped by shop. Share sends it as text. Add a "Link to buy '
        'again" to a product to open its shop page from the list.',
    'Products expiring within three months are shown under Expiring.',
    'Expiry reminders are off unless you turn them on in Settings. Then, on '
        'the 1st of a month, a notification lists what expires that month. '
        'They are set on this device only.',
  ]),
  HelpSection('Places and cases', [
    'In Places, add where you keep things. Places can sit inside other places, '
        'as deep as you like: Office › Cabinet › Top shelf.',
    'Turn on Numbered slots for a case or box. The case shows every slot, with '
        'the remedy in each and the empty ones marked. Tap an empty slot to '
        'add a remedy to it.',
    'When you add to a case, Aurum suggests the first free slot.',
    'To rename a place or put it somewhere else, use Edit place; everything '
        'in it goes with it. To empty it into another place, use Move '
        'contents. Into a case, remedies keep their slot numbers where those '
        'are free.',
    'Save a filled case as a template, then use Fill from a template on '
        'another case to fill its empty slots in one step.',
    "Have a kit from Boiron, Helios or Washington Homeopathic? The kit button "
        'in Places adds it as a case with every remedy in place. Slots follow '
        "the maker's list, which may differ from your case; move any remedy "
        'to its real slot. Check the contents against your kit.',
    'Deleting a place that holds anything asks first: Delete all deletes '
        'what is in it too; Keep keeps it, moved up one level.',
  ]),
  HelpSection('Finding things', [
    'Search by any mix of words: "arnica 1m", "kitchen low" or "boiron 30c". '
        'A potency in the search matches that potency exactly.',
    'Filter narrows by status, type, potency, place, maker, form and tags. A '
        'place includes everything inside it.',
    'Save a filter as a view to come back to it with one tap. Press and hold a '
        'view to rename or delete it.',
    'Remedies, at the top of the Inventory tab, shows each remedy once, with '
        'a chip for each potency you have. Chips are coloured by range: Ø, '
        'X, below 30C, 30C, 200C, 1M and up, and LM. A dot marks one that is '
        'Low or Empty. ×3 means three bottles in all. Ø is mother tincture. Tap a '
        'remedy to see every '
        'product of it and where each one is. Products lists them all, in the '
        'order you choose.',
    'The scan button on the Inventory tab finds where a product is from its '
        'barcode. Then tap Empty, Low or Add to list right there; with spares, '
        'Used one opens the next.',
    'Press and hold a product on a remedy page, or after a scan, to set its '
        'level or quantity, move it, change the list or delete it without '
        'opening it.',
    'To change or delete several at once, tap Select on the Inventory tab, '
        'or press and hold a product in the Products view. Then choose them '
        'and change their level, move them, add them to the list or delete '
        'them.',
  ]),
  HelpSection('iCloud', [
    'Your inventory is kept on your iPhone or iPad and copied through your '
        'own iCloud account to your other devices signed in to the same '
        'account. There is no Aurum account and no Aurum server.',
    'Settings shows when your devices last synced. If iCloud is off, '
        'everything still works on this device and catches up when it is on.',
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
    'Need help with a purchase? The Customer ID at the bottom of Settings '
        'identifies it. Tap it to copy.',
  ]),
  HelpSection('Spreadsheets', [
    'Settings › Export makes a CSV file of everything, which opens in Excel, '
        'Numbers or Google Sheets.',
    'Settings › Import reads a CSV file. Only a Name column is needed. Places '
        'are matched by name and created if they are new; write nested places '
        'as "Office > Cabinet".',
  ]),
  HelpSection('Privacy', [
    'Aurum has no account, no ads and no tracking.',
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
