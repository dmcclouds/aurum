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
    'Tap + and type the name. Abbreviations work: "arn" finds Arnica montana '
        'and "nat-m" finds Natrum muriaticum.',
    'Type it all in one line to save time: "arn 200 boi" fills Arnica '
        'montana, 200C and Boiron. A number on its own reads as C.',
    'Scan barcode fills the details from a barcode you have saved before, or '
        'from the FDA directory. Many remedies are not listed there; fill it in '
        'once and Aurum knows that barcode from then on.',
    'Read label takes a photo of the label and reads it on your phone. Check '
        'each field before saving.',
    'Save and add another keeps the maker, form, size and place, and moves to '
        'the next free slot, so a shelf or a case goes in quickly.',
    'Not seeing the form or unit you need? Choose Other and type it. Aurum '
        'offers it again next time.',
    'Choose Combination for a product with several remedies, and Other for '
        'supplements, flower essences, tinctures and oils.',
  ]),
  HelpSection('Levels and the shopping list', [
    'Each product is Full, Half, Low or Empty. Change it on the product with '
        'one tap.',
    'Setting a product to Low or Empty adds it to the shopping list in the '
        'Reorder tab. You can also add anything by hand.',
    'On the list, tap Ordered when you order it and Received when it arrives. '
        'Received sets it to Full and asks where it is going.',
    'The list is grouped by shop. Share sends it as text. Add a "Link to buy '
        'again" to a product to open its shop page from the list.',
    'Products expiring within three months are shown under Expiring.',
  ]),
  HelpSection('Places and cases', [
    'In Places, add where you keep things. Places can sit inside other places, '
        'as deep as you like: Office › Cabinet › Top shelf.',
    'Turn on Numbered slots for a case or box. The case shows every slot, with '
        'the remedy in each and the empty ones marked. Tap an empty slot to '
        'add a remedy to it.',
    'When you add to a case, Aurum suggests the first free slot.',
    'Save a filled case as a template, then use Fill from a template on '
        'another case to fill its empty slots in one step.',
    'Deleting a place moves what was in it up one level. Nothing else is '
        'deleted.',
  ]),
  HelpSection('Finding things', [
    'Search by any mix of words: "arnica 1m", "kitchen low" or "boiron 30c". '
        'A potency in the search matches that potency exactly.',
    'Filter narrows by status, type, potency, place, maker, form and tags. A '
        'place includes everything inside it.',
    'Save a filter as a view to come back to it with one tap. Press and hold a '
        'view to rename or delete it.',
    'By remedy shows each remedy once, with every potency you hold in a row. '
        'Outlined potencies are common steps you do not have; tap one to add it.',
    'The scan button on the Inventory tab finds where a product is from its '
        'barcode.',
    'Press and hold a product to select several, then change their level, '
        'move them, add them to the list or delete them together.',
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
    'Deleted products do not count. Empty ones do, because they are still on '
        'your shelf and your list.',
    'Without Pro, you can still view, edit, move and reorder everything you '
        'have, however many that is.',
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
