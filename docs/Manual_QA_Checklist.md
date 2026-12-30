# Manual QA checklist

These are things automated tests cannot show. Run them on a real iPhone from a TestFlight build
before each release.

## First run
- [ ] The app opens to an empty inventory with "Add a remedy" and "Import"; Import opens the import screen, which says where the file comes from.
- [ ] Light and dark mode both read clearly in both.
- [ ] Inventory: Settings (gear) at the top left; Select, Find and + at the top right; no floating
      button. The title still reads "Inventory" without being cut off.
- [ ] The first time Inventory has products, a one-line tip explains Remedies and Products; × closes
      it for good.
- [ ] With no locations set up, Save adds the remedy straight away and says "No locations yet: set
      them up on the Locations tab." With one or more, Save asks Where is it?.
- [ ] Dynamic Type at the largest size: no clipped text on the inventory, product, or reorder screens.

## Orientation

- [ ] iPhone stays in portrait when turned sideways; iPad turns to every orientation. Lock the
      iPhone with Aurum open, wait a minute, unlock: no squashed view that then expands.

## iPad

- [ ] Sideways: the sidebar (Inventory, Locations, Protocols, To Buy, then Settings) in place of the tab
      bar, gold icons, To Buy's count. Inventory, Locations and Protocols: the list on the left, "Choose a …" on
      the right until something is tapped; then its page, no back button, the chosen card outlined
      (a row tinted, inside its card's corners). Another tap replaces it. A page opened from it has Back.
- [ ] The sidebar button hides the sidebar and brings it back. Upright: folded, over the rest when
      shown (dimmed behind), gone once a tab is chosen. Settings opens over the list, centred at a
      readable width; Back returns. So do Add, Help and the editors opened from the lists' +.
- [ ] Edit on a protocol, guide or product beside its list: the editor takes the page's place, the
      list dimmed and not tappable. Save or Cancel: the page is back, the list as it was. Delete a
      product there: "Choose a remedy" comes back, with Undo. While editing, the sidebar is dimmed
      and does nothing; turned upright into Split View, no tab bar shows under the editor.
- [ ] Scroll a list, go to To Buy and back: still where it was. Tap its tab again: to the top.
      A product found by scanning, or a kit added, opens beside the list, not on top with Back.
- [ ] Split View at a third, and Slide Over: the iPhone layout, tab bar at the bottom. Light and dark.

## Capture
- [ ] Scan asks for camera permission once, using the wording from Info.plist.
- [ ] Scanning a Boiron or Hyland's tube fills in name, potency and maker from openFDA. Note
      every barcode that does not; this coverage has not been verified.
- [ ] A barcode saved once is recognised instantly the next time, even offline, filling the
      maker, form, size and pellet size too (under More details). Saving a product with that
      barcode and no pellet size keeps the pellet size the barcode had.
- [ ] Boiron SinusCalm (barcode 3 06969 33804 9) is found in the FDA directory, though its barcode
      carries 0696 where its FDA code has 0220.
- [ ] Find on a known barcode you don't have shows "Not in inventory" with the product's name, maker
      and form, and Add it.
- [ ] Editing a product, the scan button by Barcode (More details) scans with the camera and fills
      only the barcode; after saving, scanning that barcode finds the product.
- [ ] Settings › Privacy Policy, under Help, opens xaleth.com/aurum-privacy in Safari.
- [ ] Sheets (Locations › Kits, Filter, the paywall) start right under the handle, with no empty band above the title.
- [ ] Unlock Pro with RevenueCat or the App Store misconfigured names the RevenueCat error code.
- [ ] Pro bought on the iPhone; install on the iPad (same Apple ID), open it, no Restore: within a
      moment Settings reads Pro unlocked, and no Apple ID sign-in is asked for. With the iPad
      shared to someone, they stay covered throughout (the iPad never tells them "no Pro").
- [ ] Install on a device first, then buy Pro on the other device: after both sync, the first
      unlocks on its own.
- [ ] Read label works on a curved tube and on a flat box. Lot and expiry lines are ignored.
- [ ] Read label from a photo-library image works (Photos, on the label camera).
- [ ] The label camera shows a frame with dimmed surroundings. Text outside the frame (a second
      label, a shelf tag) is not read; text slightly over the edge still is.
- [ ] Scan a product you own: the sheet says how many you have and where, with − and + beside each
      location (tap one to move it), Add to To Buy and Open product. Taking the last one shows "…: out"
      in the sheet with Undo and To Buy.
- [ ] Press and hold a product on a remedy page opens the menu (with a haptic), not the product.
- [ ] The barcode scanner only scans a barcode inside its frame: hold two tubes so one code is
      outside the frame and check the inside one is the one found.
- [ ] Light toggles the torch on both camera screens.
- [ ] Read label on "Calcarea 30C" asks Which remedy? with each Calcarea listed. Choosing one
      fills the name; Other lets you type it; Skip leaves it blank.
- [ ] Read label reads a European name (Natrium chloratum D6) and an abbreviation (Nat-m. 30C)
      as Natrum muriaticum.
- [ ] In airplane mode, a scan falls back to typing with no hang longer than about 8 s.
- [ ] A Boiron single-remedy tube or a Newton bottle carries a store barcode with no NDC in it
      (Boiron 3 06960 07513 4, Newton 7 88199 …). Most are not found and say "Barcode not
      found. Enter it once to remember it."; a few the FDA lists by UPC are found. Entering one
      once, then scanning it again, fills everything.
- [ ] Add product: type "Boi" in Brand, then tap a potency chip, the Form row or scroll: the
      Brand suggestions close every time, and do not come back after the Form sheet closes.
- [ ] Combination: in a remedy's potency, type "3" and "4X, 3": suggestions show; tap one. Type
      "arn 30" in a remedy's name: Arnica montana 30C fills name and potency.

- [ ] More details shows Pellet size only with Pellets or Globules chosen (or one already entered).
- [ ] On the add screen, Form → Other: type "suppositories". It saves as "Suppositories" and
      shows as a chip on the next product. Size unit → Other works the same way.
- [ ] After Save and add another, the "Saved" message shows on the fresh form, scrolled back to
      the top where Name is.
- [ ] Save and add another into a case: the next product shows "Slot N · next free", and Save
      saves it there without asking ("Saved … · Slot N.").
- [ ] "Brand" (not Maker) on the Add and Edit forms, in Filter, and as the CSV export column.
- [ ] The home-screen icon is the gold corked vial with an "Au" label on a charcoal gradient. It still reads as
      a remedy vial at the smallest size (Settings and Spotlight).

## Places, counts and the two views
- [ ] The Inventory tab opens on Remedies. Each remedy shows only the potencies held; one with none
      left has a dot. Tapping one opens its page, grouped by potency, with each product's place.
- [ ] Products lists every product A to Z. A product in several places reads "Kitchen 4 · +2
      more"; one with none reads Out. The view choice is remembered after quitting the app.
- [ ] On a product, − and + beside a location change only that location; tapping the number lets
      you type 40. "N in all" adds them up.
- [ ] Taking the last one: the product stays (notes, barcode kept) and shows Out; the message reads
      "…: out · Kept in Kitchen" with Undo and To Buy. To Buy puts it on the list.
- [ ] An out product's place stays, marked Out: on its product page (Kitchen at 0, + restocks it
      there), on the Kitchen page, and in a case slot (faded, red Out; next free slot skips it).
      Remove from Kitchen, or a slot's Remove from slot, lets it go and frees the slot.
- [ ] Tapping a location with 3 asks How many?; with 1 it goes straight to where. Undo puts it
      back. On a product page, "Basement" and similar names fit on one line.
- [ ] A product in three locations, one four levels deep: each row shows where it sits in bold
      (Container A · Slot 14) over what it is in (Kitchen › Desk), with − and + on every row.
      VoiceOver reads the whole path, then Move.
- [ ] Add to another location, then Received on the To Buy list: it starts where the last one was.
- [ ] Add something you have (same remedy, potency, maker): "You have this · Saving adds to it."
      shows with its current locations; saving adds the new location. "Save as new product
      instead" keeps it separate. Another maker or size is not a match.
- [ ] The count at the top includes every one: three products of five show "15 products".
- [ ] VoiceOver reads a product with several as "…, 3 of them", and each − and + names its
      location.

## Places and cases
- [ ] Create a case with 50 slots. The grid shows Arn., Nat-m. and so on for single remedies, and
      full names for combinations and others; VoiceOver reads the full name.
- [ ] Tap an empty slot: Your products comes first with search, then New product. A product kept
      elsewhere asks "Also in Kitchen": Moved from Kitchen, or Add new.
- [ ] Press and hold a filled slot: Remove, Move, Add to To Buy, Open product. Removing the
      last one keeps the slot as Out; its press and hold offers Restock and Remove from slot.
      No Delete.
- [ ] Add from the + shows Choose a location, never the last one used. Saving without choosing asks
      Where is it?, with the last location highlighted and No location as a choice.
- [ ] Add from inside a case suggests "Slot N · next free"; Save asks Which slot?, with Slot N
      one tap away. A full case asks for a slot to share.
- [ ] "Save and add another" suggests the next free slot, confirmed the same way.
- [ ] Turning a plain location with products into a case gives them the free slots.
- [ ] Locations tab: each row has its type icon (teal house, amber box, indigo grid); the arrow
      opens and closes a level; Edit shows ⋯ on each row and Done hides it. Check light and dark.
- [ ] A case's grid is four across on an iPhone, with the potency in its badge; at the largest
      Dynamic Type sizes the names shrink rather than overflow. Empty slots are quiet outlines.
- [ ] Set a location's type on one device and open it on a device still on the previous build:
      it shows and edits normally (the type is ignored there); saving it there resets the type
      to the default.
- [ ] To Buy: rows sit in a card, each with its potency badge; Received is a small gold capsule.

## Sync (two devices, same Apple ID)
- [ ] Check the CloudKit Console's **Production** environment, not Development: it lists Product,
      Location, Barcode, Protocol, ToBuyItem, Guide and Plan, each with a `payloadJSON` String field.
      Protocol, ToBuyItem, Guide and Plan are new: deploy them to Production before a build with them
      reaches TestFlight. (Plan alone missing doesn't fail sync, but members can't see the owner's
      Pro until it's deployed.) (CaseTemplate and SavedView
      from earlier builds can stay; nothing uses them.) If
      any is missing, every save of that type fails with "Cannot create new type X in production
      schema". Family sharing also needs `cloudkit.share` (fields `cloudkit.title`,
      `cloudkit.type` String, `cloudkit.thumbnailImageData` Bytes): Production never creates it, so add
      it in Development and deploy.
- [ ] An edit on device A shows on B after B is opened. Deletes sync too.
- [ ] Editing the same field of the same product on both while offline keeps the later edit on
      both devices.
- [ ] Offline on both, take one of the same product on each (− in Kitchen), then go online: both
      show two fewer, not one. A note added on one and a count changed on the other both stay.
- [ ] A location renamed on one and its type changed on the other, offline: the later edit wins
      whole (only products merge field by field).
- [ ] Install this build over the previous one with data in it: everything is there, and the
      first sync uploads nothing that was not changed (the database moved to version 2).
- [ ] Make a case smaller on one device while the other puts a product in a slot past the new
      end: after syncing, it shows under Not in a slot on the case's page.
- [ ] Signed out of iCloud: Settings says so, and the app keeps working locally.
- [ ] Switching Apple ID re-uploads local data to the new account and leaves nothing behind.

## Family sharing (two iPhones, two Apple IDs)

Device A owns the inventory; device B is signed in to a different Apple ID and has a few products
of its own.

- [ ] A: Settings › Share with family opens Apple's sharing screen; invite B by Messages with
  **Can make changes**. Afterwards the row reads "Shared with 1 person".
- [ ] B, Aurum closed: tap the invitation. Aurum opens and asks "Join …'s inventory?". Join shows
  A's inventory; B's own products are gone from the screen.
- [ ] B, Aurum open in the background: same, from a second invitation (after leaving).
- [ ] "Join and add my N products" puts B's products into A's inventory; A sees them.
- [ ] Edits on either device reach the other within a minute.
- [ ] A changes B to **View only**: on B's next sync, Add, Edit, Delete, Select, Import and the
  Locations add buttons are gone; press and hold opens the product; Settings says View only.
- [ ] With B offline, edit on B, then A makes B View only; B back online shows A's version.
- [ ] B: Settings › the shared row › Leave. B's own inventory returns unchanged; A's is untouched
  and A's row shows one fewer person.
- [ ] A stops sharing: B goes back to its own inventory and Settings says "Sharing ended".
- [ ] A has Pro (sandbox), B doesn't: B, joined with Can make changes, adds past 20 products with
      no paywall; Settings on B reads "Pro unlocked · Covered by A's Pro". After B leaves, B's own
      inventory is back on the free limits.
- [ ] A without Pro, B with Pro, A's inventory at 20 products: B's Add shows "Free version … When
      A unlocks Pro, everyone sharing it can add more", with nothing to buy; Settings on B reads
      "Free version · In A's inventory, their Pro decides". A buys Pro: after both sync, B adds
      freely.
- [ ] A on the previous build (writes no Plan): B's own purchase still decides, as before.
- [ ] A: Delete all data warns it deletes for the people it is shared with.
- [ ] B signs out of iCloud / into another Apple ID while a member: B shows that account's own
  inventory; nothing of A's is uploaded to it.
- [ ] B, with Add product open (a name typed), taps an invitation and joins: the form closes and
  A's inventory shows. Nothing typed reaches A.
- [ ] B (Can make changes), Aurum closed: open a .aurum backup from Files. Aurum says a backup can
  be restored only in your own inventory, even straight after launch; A's inventory is untouched.
- [ ] B opens a product's Edit; A changes its count and syncs; B pulls to refresh, changes only
  the notes and saves. A's count change is still there on both.

## Layout and Help

- [ ] Add screen: Potency shows six chips under the field. Tap Form: your most-used forms come
      first, then a line, then every other form, Other and (once one is set) None.
- [ ] Places and a place's contents use rounded cards like the rest of the app. Kits and Find are
      labelled in words.
- [ ] The tab and every label say Location, not Place.
- [ ] A location's ⋯ menu has Add a location inside, Edit, Move to, Move contents and Delete
      location; a case's has no Add a location inside.
- [ ] With a filter on, Filter reads "Filter · 1" in bold and Clear beside it clears it, leaving the
      search text. Filter and Clear look like iOS text buttons, not chips.
- [ ] A location page's ⋯ opens the same sheet as ⋯ in the outline.
- [ ] A protocol with shorthand (2D, e3H, VMB): the cards show it as written, with no added
      sentence. Shorthand, at the end, lists each once. Tapping a join (AND, ALTERNATE WITH…)
      opens How they are taken with that one marked.
- [ ] A How often of more than three words sits on its own line under the card's heading, wrapped,
      never cut off; short ones stay at the top right. On a location's page, ×N counts those kept there.
- [ ] Importing a file of 9 or more protocols: a search field above the list. A word with no
      match ("ankle" for "Sprains") still finds it by meaning on a device; ticks stay through searches.
- [ ] Editing How often: typing 2D shows "Reads as: twice a day (morning and evening)"; typing
      BP shows that it will be shown as typed, and what to do; plain words show nothing.
- [ ] Settings, at the foot: "Aurum 1.0.0 (N)" with this TestFlight build's number.
- [ ] Locations › Edit: each row has ⋯ and a drag handle. Dragging a handle moves the location
      among those beside it (an open location carries what is inside it); open a level and drag
      inside it. Done keeps the order, after relaunch and on a second device.
- [ ] With 30 or more remedies, the A–Z index shows down the right of Remedies, beside (not over)
      the cards. Tapping a letter lands on its first remedy; dragging scrolls with the finger, with a
      light tick per letter. Fewer than 30: no index. With at least one combination, a gold + ends
      the index and lands on Combinations; VoiceOver reads "Jump to Combinations". With none
      (even with Other products): no +.
- [ ] The same index on Products (sorted A to Z, 30 or more products; none when sorted Recently
      added) and on Protocols (30 or more conditions). On Protocols, search and Filter stay put
      above the list as it scrolls, and a letter lands on its first condition, open or closed.
- [ ] Remedies, search a remedy held alone and in a combination with others: only that remedy
      shows, with the combination under it and in Combinations; the combination's other remedies
      do not. Search the combination's brand or location: every remedy in it shows.
- [ ] Products › Sort › Recently added: an import or kit you just added is at the top. The choice
      stays after relaunch. At the largest text size, Filter and Sort shorten, never overlap.
- [ ] Settings › Import on the free version says it holds 20 products before a file is chosen.
- [ ] On a product page, tap a tag: Inventory opens showing everything with that tag, with the
      search box empty and Filter · 1.
- [ ] Messages read short: "Arnica montana 30C · 4 in all", "Moved to Car".
- [ ] A location's page has no + button. Tapping an empty slot, then New product, opens Add with
      no glitch in the transition.
- [ ] On Add or Edit, Cancel with nothing changed closes at once. After typing anything, it asks
      Discard changes? with Keep editing and Discard.
- [ ] Remedies › a remedy › its only product › Delete product: you land on the list, not an empty
      page, and Undo brings it back.
- [ ] Swiping a product row does nothing. On the To Buy list, swipe left shows Off list; it doesn't
      fight the iOS back swipe or vertical scrolling.
- [ ] Press and hold a product row, a location row and a filled slot: each opens its menu. A product
      row's menu has no Delete; Delete product is at the foot of its page and asks first.
- [ ] Select › Move: "Move 3 products to Car?" moves every one of each, with Undo. Into a case
      without a free slot for every bottle, "Not enough room" shows and nothing moves.
- [ ] [REGRESSION] Select › All turns to None, which clears the selection. Select › All › Delete,
      then Undo: every product is back, and stays after the next iCloud sync, also on a second
      device.
- [ ] Settings › Delete all data: Delete stays off until ERASE is typed. After it, a second device
      empties at its next sync; learned barcodes still fill a scan.
- [ ] Settings › iCloud sync: on after a fresh install. Off asks first; edits made while off don't
      reach the other device, and appear there after turning it back on.
- [ ] Import a CSV saved by Excel with semicolons (European region): rows come in. Import the same
      file again: Skip changes nothing.
- [ ] Move a product into a filled slot: both share it; Undo puts it back.
- [ ] A 50-slot case: List shows one slot per row with full names; Grid marks a shared slot "+1
      more". The choice stays after leaving.
- [ ] Type HemCalm, pick the Pellets suggestion, then choose Ointment: the remedies change to the
      ointment's.
- [ ] Choose Tablets, then type Traumeel: the button reads "Fill in Traumeel's ointment remedies
      (14)", the form stays Tablets, and a note says the list is for the ointment.
- [ ] Settings › Display is Automatic on a fresh install, with the iPhone in Dark mode or Light.
      Light and Dark switch at once and stay after relaunch; Automatic follows
      the iPhone's Display & Brightness, including when it changes while Aurum is open.
- [ ] [REGRESSION] Swipe a product off the To Buy list: "Off To Buy" with Undo shows, then goes
      away by itself after a few seconds. The same for Deleted messages.
- [ ] Settings shows Help first; Help's contents jump to each section.
- [ ] Delete Aurum and reinstall with the same iCloud account: everything returns.

## Combinations

- [ ] Typing ColdCalm suggests "ColdCalm · Boiron · 9 remedies"; choosing it fills in each remedy.
- [ ] Scanning a ColdCalm (or other US combination) barcode names its remedies as homeopaths do
      (Allium cepa, not Onion).
- [ ] A barcode that is not found stays in the form: type ColdCalm, choose it, Save. Scanning it
      again finds the product.
- [ ] A photo of a ColdCalm front label is read as ColdCalm with its remedies.
- [ ] An unknown name offers Combination remedy; it saves with only the name.
- [ ] Scanning Newton's Nervousness - Anxiety (NDC 55714-2491-1) fills 22 remedies, with
      Valeriana officinalis "6X, 15X" in one row. Typed with Liquid chosen, Fill in asks which is
      on the label (NDC 55714-2491 at 15X, 6X or NDC 55714-4783 at 20X, 11X).
- [ ] A remedy page lists the combinations it is in, under Also in.
- [ ] Korsakovian potencies show as CK (Joette Calabrese kit: 200CK).

## Conditions and their types (Cough › Gagging)

- [ ] Protocols tab: under search and Filter, "N protocols · N guides" in the same place and look
      as Inventory's count; searching reads "N of N protocols".
- [ ] A remedy's page (Remedies view › Arnica): In protocols lists every protocol with Arnica at
      any potency, each showing its potency ("200C", "Any potency"); tap opens it.
- [ ] Protocols tab: protocols for Cough › Gagging and Cough › Phlegm sit under one Cough heading,
      each row titled by its type with source · reference under it. Two of one type sit together.
- [ ] Tap a heading: it closes with its types on one grey line (Gagging · Phlegm); the gold › turns.
      Quit and reopen Aurum: it is still closed. With more than 10 conditions, all start closed.
      A search shows everything found, open.
- [ ] VoiceOver on a heading reads "Cough, 3 protocols", a heading and button, expanded or
      collapsed; double-tap opens or closes it. Its actions (swipe up or down) include "More for
      Cough", which opens its menu.
- [ ] Collapse All, at the right of the Filter row, closes every condition and becomes Expand
      All; quit and reopen Aurum, and they stay so. It is not there while searching, or with one
      condition. View-only members have it too.
- [ ] Press and hold a heading: a firm tap is felt and Rename and Move Under open. View-only
      members get no menu. The heading's gold chevron is on the left; a row's › on the right.
- [ ] Hold › Rename: every protocol under it changes, types kept, on every synced device; Undo puts
      them back. Hold › Move Under: Colds becomes a type under Colds and Flu; a condition with
      types shows Move Under greyed, "Unavailable when it has types".
- [ ] New protocol: type Cough, and Type shows "Cough ›" with your Cough types as chips; typing
      narrows them; a chip fills Type. Large text: the chips wrap, nothing is cut.
- [ ] A device on the previous build, syncing: the protocol shows under one heading "Cough ›
      Gagging", and nothing of it changes. A view-only member sees the headings but no ⋯.
- [ ] iPad sideways: the list beside the page opens and closes conditions the same.

## Select on Protocols: Share and Delete

- [ ] Protocols tab › Select: tick two protocols and a guide; the bar says what Share sends;
      Share opens the share sheet with one .aurum file. AirDrop it to another iPhone: import
      lists every protocol and the guide.
- [ ] Select › Delete with a guide and a protocol ticked: it asks first; only the ticked ones go
      (the guide's other protocols stay), on every synced device. Undo brings both back
      everywhere.
- [ ] As a view-only member, Select offers Share but no Delete.

## To Buy notes

- [ ] Swipe a To Buy row left: Note (grey) and Remove (red). A note shows under the name and syncs to
      the other device; Received or Remove clears it; Undo brings it back; Share list includes it.
- [ ] Tap + on To Buy: the keyboard is up in Remedy. Type "arn", pick Arnica montana from the
      suggestions; the potency chips show (yours green). Tap 200C: back on To Buy, "Added to To Buy"
      shows just above the tabs and the row is there. Add it again: "Already on To Buy".
- [ ] As a view-only member, To Buy shows no +.
- [ ] [REGRESSION] Messages ("Saved", "Copied") sit just above the tab bar on every tab and in
      Settings, not partway up the screen.

## Colour and layout (light and dark)

- [ ] Potency chips are all one neutral colour and read clearly in light and dark mode. The out dot
      stands out on them.
- [ ] Light mode: white cells on a warm grey ground. Dark mode: dark grey cells on black. Every
      button, link and the selected tab is gold; nothing else is.
- [ ] Each tab's title is large, on its own line, and never cut short ("Inventory" in full on the
      smallest iPhone and with the largest text size).
- [ ] Section headings are bold, in sentence case.
- [ ] The tab bar stays on a product, remedy, protocol, guide, tag and Settings page. Tapping the
      tab you are on goes back to its list. Edit, Add and New open full screen over the tabs.

## Locations outline

- [ ] Locations shows an outline. + adds at the top level; ⋯ › Add a location inside adds under it,
      its parent opens and the new row glows briefly. Open levels stay open after relaunch.
- [ ] A five-level outline (Kitchen › Desk › Container A › …) still fits; names wrap, not cut off.
- [ ] The location pickers (Add's Where is it?, Move to) have no New location button, and say
      locations are set up on the Locations tab.
- [ ] Move to: the picker leaves out the location itself, what is inside it, and cases; Top level
      is a choice. The location moves with everything in it; Undo puts it back.

## Move contents

- [ ] ⋯ › Move contents moves every product and inner location to the chosen place, then asks
      whether to delete the emptied one. Into a case too small (Container B with 15 into Container
      A with 5 free), "Not enough room in Container A" shows, nothing moves, and Choose another
      reopens the picker. Into a case, a location holding other locations is refused.

## Adding into places

- [ ] A location without slots (Kitchen): its page lists its products with Add a product at the
      end. It offers your products or New product; New product opens Add with Kitchen set.
- [ ] Press and hold a filled slot: Add to slot puts a second product in it (yours or a new one).
      The Remove row is just "Remove", with nothing beside it.

## Maker kits

- [ ] Locations › Kits ("Add a manufacturer's kit") lists Boiron, Helios and Washington Homeopathic kits. Adding one creates a
      case with a slot per bottle, fills it, and opens it. A remedy you already have is added to
      that product, not made a second time.
- [ ] On the free version, a large kit offers Pro, or adding only what fits. Not now adds nothing,
      not even the case.
- [ ] Deleting a place that holds anything offers Delete all, Keep products (or Keep contents), or Cancel.
- [ ] Compare one real kit you own against its list. Note any slot-order differences.

## After the places redesign (once, on test devices)

- [ ] Before installing this build, Settings › Delete all data on each test device (or delete and
      reinstall), so no record in the old format is left. Expiry notifications scheduled by an
      earlier build can no longer be cancelled from the app; deleting the app removes them.
- [ ] The To Buy tab is one A to Z list with Received and Share list; Received asks how many and
      where, then takes it off the list.

## Purchases (sandbox account)
- [ ] Adding the 21st product shows the paywall with the App Store price.
- [ ] Buying unlocks at once and survives a relaunch while offline.
- [ ] "Restore purchase" works on a second device.
- [ ] Settings › Aurum Pro › Copy ID copies the ID, which matches the customer in RevenueCat. The
      ID itself is not shown anywhere. The row is hidden in builds without a RevenueCat key.
- [ ] A Family Sharing member gets Pro.
- [ ] Importing 30 rows on Free offers "Add the first N".
- [ ] With 2 protocols on Free, a 3rd (or an import) shows the Pro paywall; buying Pro removes
      both limits.

## VeraLume link
- [ ] `aurum://app/find?q=arnica` from Safari opens Aurum already searched.
- [ ] After an edit, `aurum_inventory_summary.json` updates in the App Group container. Check
      from VeraLume once it reads the group.

## Sharing and export
- [ ] Sharing the To Buy list gives clean text in Messages and Notes.
- [ ] An exported CSV opens correctly in Numbers and Excel, accents included, with one row per
      location a product is in, and imports back with no changes.

## Protocols as text
- [ ] Settings › Import › Protocols as text opens a sheet: Copy instructions for AI, Get the
      template. Get the template: the share sheet offers "Aurum protocol template.txt".
      Save it to Files, open it in Notes or TextEdit: the indents and capitals look as in Help.
- [ ] Choose the template unchanged in Settings › Import: it goes straight to choosing, with two
      protocols (Muscle pain with three lines, Cough › Dry), and Import adds them. Check the Muscle pain
      page: the group in LINE 2 (Rhus tox MIXED Ruta, alternating with Arnica), the either-potency
      Hypericum in LINE 3, IF and LATER in LINE 1. No remedy in the template shows "?".
- [ ] Joins as words: a file with ALTERNATE and MIXED reads; an older export with # and + reads the
      same; Export writes the words. "Thuja 30C then Cantharis 200C" is refused on its line ("isn't a
      join"), never added as one unknown remedy. Two protocols with no --- between them both read.
- [ ] Break a copy in Files (lowercase "if", "LINE 3" written as "LINE 4", "Arnica 200", a ","
      between remedies) and choose it: every problem is listed with its line, nothing is added.
      Read "200" as 200C fixes only the number; Choose again with the file fixed goes on.
- [ ] A file written on Windows (CRLF line ends) and one saved by Notes as .txt both read.
- [ ] Settings › Backup & Export › Protocols: the share sheet offers "Aurum protocols <date>.txt";
      choosing that file in Import shows every protocol as "Already in your …", unticked.
- [ ] Help › Protocols as text: the examples sit in a fixed-width box that scrolls sideways when a
      line is long, in light and dark and at the largest Dynamic Type.
- [ ] Choose a .aurum file and a backup in Settings › Import: they open as when tapped in Files.
- [ ] Copy instructions for AI, then paste them into ChatGPT, Claude or Gemini on the phone, with a
      few protocols from your own notes after them. The reply is one code block. Copy it (the
      chat's Copy button, or the whole reply), back in Aurum tap Paste protocols: iOS asks to
      allow pasting once; allow it. The protocols go on to choosing (or, with potencies written
      as numbers alone, the "Read 200 as 200C" switch first). Check each against your notes.
- [ ] Do the same with notes where one protocol does not say what it is for, and one IF does not
      say when, and one line is unclear (e.g. "Arnica 30C. If acute, e3H."). The chat asks about
      just those, as a numbered list with no code block; not about abbreviations, bare potencies
      or remedies listed without a join. Answer it: its next reply is one code block, and pasting
      it imports with nothing to fix.
- [ ] Paste protocols with nothing copied says so; with ordinary text copied it says it is not
      protocols. A reply with a line to fix shows "Pasted text" and Paste again.
- [ ] Paste two protocols, one with a line to fix (an IF with no when). Import lists "1 can't be
      read" first, with its condition, source and the line in red, and the other below to tick.
      Import adds only the good one. In light and dark, and at the largest Dynamic Type.
- [ ] Import a file where one protocol has FLAG: under its CONDITION: (and lines that would not
      read). It has no row and no problem listed; Found says "1 flagged, left out · Marked FLAG:
      in the file", aligned with the other counts. A file of flagged protocols alone says there
      is nothing to import. In the AI chat, leave a question unanswered: its reply marks that
      protocol FLAG:. On a device still on the previous build, the flagged one is listed as
      can't be read and is not imported.
- [ ] On the import list, tap the eye, then Edit: the editor opens as "Edit before importing",
      with Done. Change the source, tap Done: the row says Edited in gold and nothing is saved
      yet (Protocols tab unchanged). Cancel with a change asks to discard. Import saves the
      edited one. Edit one that shows Already in your …: after a change it is ticked.

## Backup and restore
- [ ] Settings › Backup & Export › Back up opens the share sheet with "Aurum backup <date>.aurumbackup".
      Save to Files: it shows Aurum's name and icon, not a blank one.
- [ ] Tap the saved backup in Files, and send one by Mail and AirDrop and open it there: each
      opens Aurum (cold and while running) and asks "Replace everything?" with the right counts.
- [ ] Replace on a phone with other data: products, places, protocols, guides, To Buy and the
      Display and Protocols settings match the phone the backup came from. iCloud sync and
      family sharing are unchanged.
- [ ] With a second device on the same Apple ID: after a restore, it shows the restored data, and
      nothing deleted comes back.
- [ ] Settings › Import › Choose a file lists .aurumbackup files and restores one the same way.
- [ ] As a member of a shared inventory, opening a backup says it restores only in your own.

## Protocols

- [ ] Every protocol row with a reference shows it under the source in grey, on one line, a long
      one cut with "…" and never wrapping; a protocol without one has no extra line. Also on
      Favorites and tag pages. Largest Dynamic Type too.
- [ ] Editor: remedies are rows (potency, name, whether you have it). With two or more, Taken shows
      And · Alternate · Mixed · Or, and How often reads "How often, for all". Tapping a remedy shows
      the How often for all in grey with "All"; typing gives it its own, shown on its row.
      Then "How often, for all" is gone, every remedy row shows its own, and One How often for
      all brings it back at once, keeping the first remedy's. Alternate stays on one line, also at
      large text sizes.
- [ ] + Add under a line opens a menu: If ("Only when something happens"), Later ("After a
      time, or once something changes") and, in a Multi-line protocol, "Note for the 2nd line".
      It looks like an iOS pull-down menu (rounded, shadowed, light and dark), opens near the
      button and closes on a tap outside. A one-line protocol offers no line note, only the
      Protocol note. A Later takes an optional when (after 3 days). No + Amount.
- [ ] One Source field (no separate Name) suggests sources already used; the protocol shows
      "Protocol · Source" small above a large condition.
- [ ] Owned potencies in the picker are green with a dot, none pre-chosen; one tap adds.
- [ ] Protocol page: a remedy with another potency is amber, ≈ (never ⇄, which means alternate), "You have 30C"; on hand is green ✓.
      Two or more lines show as tabs, one at a time. Also for lists other protocols for the condition.
- [ ] A new install shows the Protocols tab, between Locations and To Buy. Settings › Protocols
      turns it off: the tab hides while it is open (Inventory is selected) and every protocol is
      kept.
- [ ] New protocol: Condition suggests conditions you already use; "bell 30" offers Belladonna 30C and
      Bellis perennis 30C as suggestions; typing a remedy and tapping ⊕ without choosing leaves an
      unclear name as a ? chip.
- [ ] Editor with the keyboard up: type "bella", tap Belladonna; the potency chips show the ones
      you have first (✓), then common ones, Other and Any, all above the keyboard. Tap the How
      often field: its suggestions list is not hidden by the keyboard. Add If, Next… and
      Instructions; an If left without a when or a remedy shows what it lacks on Save. Check in
      Dark mode and at the largest Dynamic Type size.
- [ ] Remedy chips read clearly in light and dark: ✓ gold on hand, ≈ another potency with "You have
      30C" under it, + not on hand, ? to choose. VoiceOver reads the name and the state.
- [ ] A long How often wraps and stays readable on the protocol page; an If (If pain) and a Next
      each show in a tinted box with their remedies; Instructions show last, under a line.
- [ ] Tapping a remedy you have opens it (or its remedy page when you have it in several products);
      Add to inventory opens Add filled in with the name and potency.
- [ ] The protocol and guide limits show the same Pro unlock and App Store price as products.
- [ ] A product page lists "In protocols" (only with Protocols on); each opens its protocol.
- [ ] A protocol remedy with Form › Cream shows as not on hand when you have that remedy only as
      pellets; adding a cream product of it makes it on hand. Arnica with no form ignores an
      Arnica gel.
- [ ] Multi-line protocol is always in the editor. On with one line: headed 1st line, Add 2nd
      line below. Off with 2+ lines asks "Keep only the 1st line?"; Cancel keeps them all.
- [ ] Protocol page: 2–4 lines show as tabs; 5+ lines show a menu button with ‹ ›, "2 of 5"
      under it; the menu ticks the line shown. A line's ⋯ in Edit moves or removes it; there is
      no Rename.
- [ ] Group with: in a step of Thuja, Cantharis and Arsenicum (Alternate), tap Cantharis › Group
      with…, tick Arsenicum, choose Mixed, Group. In Edit and on the page the two sit set in with a
      rail and MIXED between, ALTERNATE above them; Taken no longer offers Mixed. Try And and Or
      groups too, and a group of three in a step of four. Check the sheet and the group in light,
      dark, the largest Dynamic Type and VoiceOver. The group's ⋯ › Separate: three remedies again.
- [ ] Mix with: in a step of Arnica AND (Bryonia ALTERNATE Rhus tox ALTERNATE Ruta), tap Rhus tox
      in the group › Mix with, tick Ruta, Mix. In Edit and on the page, Rhus tox and Ruta sit in
      a lighter "Mixed together" box inside the Alternating box, which still reads as the whole.
      Check light, dark, the largest Dynamic Type and VoiceOver (each box's heading is read). The
      mix's ⋯ › Separate: three in the group again. Import Coronary Artery Disease from the Banerji
      file and compare its page with the book (p. 17).
- [ ] Tap a remedy in Edit › Or another potency › 200C: the row reads "30C or 200C"; the sheet
      then offers One potency only. The prompt's button says Add.
- [ ] On a protocol's page, tap a missing "30C or 200C" remedy › Add to To Buy: "Which potency
      to buy?" lists both; the one picked goes on To Buy with its potency and the row reads
      "Missing · On To Buy". Add to inventory asks the same way. Same from a guide's ending.
      (All covered by workflow tests; on device, check the sheet's look and swipe-to-cancel.)
- [ ] Tap into a step's How often with two or more remedies: "To give one remedy its own, tap
      it." shows under it, and goes when you leave the field. Never with one remedy.
- [ ] Type "Cuprum met 6C", "Aurum met 200C", "Argentum nit 200C": each reads at once, no ?.
      "Arsenicum 200C" alone still asks which.
- [ ] Tap one remedy inside a group: its own sheet (Change remedy, Change potency, Take out of
      the group, Remove), with no Separate. Take out: it follows the group on its own. Remove one of
      two: the other stays, no longer boxed. The ⋯ beside the group's heading is easy to hit and
      reads "Group" in VoiceOver.
- [ ] A group's How often sits in its heading, top right beside the ⋯ (Edit) or the label (page),
      and still fits beside "ALTERNATING" at the largest Dynamic Type. In an Or or And group, tap
      a remedy and type its own: each remedy shows its own, the heading none, and the group's ⋯
      has no How often. Clear each remedy's: the group's ⋯ offers How often again. A Mixed or
      Alternate group's remedies
      offer no How often. Export as text: the group is written over lines, ( and ) on their own,
      and imports back the same. On a device still on the previous build, such a protocol opens,
      showing the group without each remedy's own How often.
- [ ] Tap the tab you're on: from a page, back to the tab's list where it was; there, smoothly
      to the top (Inventory in both views, Locations, Protocols, To Buy); with Reduce Motion on,
      at once.
- [ ] Reference: "p. 60" shows small under Source at the bottom of the protocol; a web address
      shows as a link with ↗ and opens in Safari. A guide's Source and Reference show under its
      first question, the same way.
- [ ] Open the same .aurum file twice: the second time every protocol shows "Already in your …",
      unticked. The eye opens a readable preview with yours below it. A name Aurum is unsure of
      must be chosen (or kept as written) before Import is enabled.
- [ ] Star a protocol: it shows under Favorites at the top of the Protocols tab.
- [ ] Share a protocol by Messages to another iPhone with this build. Tapping the attachment there
      offers Aurum (it may open a preview first: use the share button › Aurum); Aurum opens straight
      to the import with the protocol listed. Also try Mail, AirDrop and the Files app, with Aurum
      closed and with it open. A .aurum file shows Aurum's name, not a blank icon.
- [ ] Protocols search by meaning (device only, Apple NaturalLanguage): with protocols for
      Hangover, Sore muscles and Fever, search "too much wine", "achy legs after a run" and
      "high temperature". Close matches should be sensible and few. If too many or too few appear,
      tune `within` in `nearestInMeaning` (now 0.85). Works in Airplane Mode.
- [ ] Choose another remedy opens a search with the keyboard up; your remedies are listed first.
- [ ] Add to To Buy… on a protocol lists remedies you don't keep on the To Buy tab ("Not in
      your inventory yet"), and the tab badge counts them. Received opens Add filled in; saving takes
      the entry off. It syncs to the other device.

## Guides
- [ ] Protocols tab: guides are indigo tiles, two to a row; a long title wraps to two lines, then
      …; with more than four, All N shows the rest. White text reads clearly in light and dark.
- [ ] Guide editor: the depth bar fills to the question shown; each answer's icon and colour say
      where it leads (question, remedies, protocols, note, or + when not filled in).
- [ ] Map: legend at the top; questions square indigo, steps round and coloured, ringed only
      where the guide ends. A Go to is a dashed chip with where it goes on one line under it
      ("… › After midnight: Yes"), never wrapping, even five questions deep with long words;
      tapping it scrolls to the step and outlines it. "Also from N places" lists every way in.
      A Go to another guide opens that guide's map. VoiceOver reads a chip's whole path.
- [ ] Guide (record type) is deployed to CloudKit Production. Make a guide on one device: it
      appears on the other, and on a Family sharing member's phone (view only: it runs, no Edit).
      A fresh install shows the Protocols tab; turning it off in Settings keeps it off after
      relaunch and after sync.
- [ ] Run a guide one-handed: the answer buttons are easy to hit, the question is large, and the
      answers line at the top takes you back. Check in Dark mode and at the largest Dynamic Type size.
- [ ] At the largest accessibility text size: each tab's large title shows whole (it stops
      growing at twice its size), guide tiles take a row each, and a guide's ⋯ menu scrolls.
- [ ] A remedies ending shows where each remedy you have is kept; tapping one you lack offers To
      Buy and Add to inventory.
- [ ] A protocols ending lists the condition's protocols; each opens.
- [ ] Share a guide by Messages to another iPhone: opening it asks to add the guide, then the
      import lists the protocols it opens. On a free install that already has a guide, the
      paywall shows first.
- [ ] Editor: remedies endings add remedies as in a protocol (potency chips, If, Next…,
      + Or); an If left unfinished on another ending opens that ending on Save.
- [ ] Editor: rename answers, add Not sure, nest three questions deep, Go to a step in this
      guide, Unlink, Copy from, Try it from a middle question, Map (tap a step to edit it).
      Cancel after a change asks before discarding.
- [ ] Follow-ups: on a step, Add a follow-up adds "No better"; rename it, add a second, tap › to
      give each what follows. Run it: the follow-ups are buttons under the step, no heading; a
      step with none ends the guide. One that goes back to an earlier question loops, and Back
      retraces each step.
- [ ] Editor › Starts with: choose A note on a guide with questions; they follow it under Next.
      Run it: the note comes first. Starts with › Remove the first step puts it back as it was.
- [ ] A guide starting with a step syncs to a device on 1.1.0 or earlier: it shows "Ready to
      start?", Yes leads to the step, and starring it there loses nothing on either device.
- [ ] A step with two or more protocols: turn on Choose one; the run says it above the cards.
- [ ] Go to another guide: the run carries on at that guide's start with "From
      <guide> · …" on the answers line, and the list shows each guide's name over its answers;
      Back and the list return. Share the guide by Messages: the other
      phone adds both guides, and the link opens its copy. Delete the linked-to guide: it asks
      first, naming the guides that go to it; running into the link then says it was deleted.

## Product badges and Delete remedy

- [ ] Inventory › Products: every row starts with a badge of one width (30C, 6X, Ø, LM12
      shrunk to fit), COMBO outlined in gold for a combination, an outlined bottle for an
      Other product; names line up in one column, light and dark mode, at large text sizes.
- [ ] VoiceOver on a badge reads "30C", "Mother tincture", "Combination" or "Other product".
- [ ] A remedy page: each potency heading is the badge, with "2 products" beside it when more
      than one; Also in rows show COMBO.
- [ ] Delete remedy (or Delete product, with one) at the bottom of a remedy page asks first,
      deletes every product of it on all devices, leaves combinations that contain it, returns
      to Inventory; Undo puts them back, also on the other device.
- [ ] A protocol listing "Vitamin D3" (owned as an Other product) shows it as on hand, with no
      3X potency; a To Buy entry for it comes off the list when it is received.
- [ ] Inventory › Remedies: no combination or Other product cards among the remedies; they are
      under Combinations and Other products at the end (the A–Z index's + jumps to Combinations). A remedy held
      only in a combination has a card with no count. A potency only in a combination is an
      outlined gold pill with ◆; one you also have a bottle of is the usual grey pill.
- [ ] Its page: a combination sits under the potency it holds the remedy at ("6C ◆ in a
      combination" when you have no bottle of 6C); one with no potency is under Also in.

## Protocol page cards

- [ ] A protocol page: the line's remedies first in a card with a plum edge and no heading; each If (amber
      band and edge, "↳ If blisters") and each Later (blue band and edge, "→ Later · after 3
      days") in its own card. Light and dark mode, at large text sizes; no "X of Y on hand" line.
- [ ] A remedy with a form (import a remedy with FORM: liquid under it, or tap the remedy in the editor › Form):
      "Arnica montana · liquid", the form in lighter grey, on the page and in the editor, light and dark, at
      large text sizes. Held as 200C pellets it is still on hand. Add to To Buy: the entry reads Arnica montana 200C (liquid). Long names with a form wrap cleanly.
- [ ] A remedy with a dose (DOSE: two drops under it, or the remedy in the editor › Dose): "two drops"
      under the name, with the medication icon, above its own How often, on the page and in the editor;
      light and dark, large text. Saved empty, it is gone. On hand and To Buy are as without it.
- [ ] Under the title, once: Source · Reference (a web address is a link that opens Safari); no
      Source card at the bottom. The line note ("→ Next line if no change in 2 days") sits above
      the cards; no repeated "1st line" heading under the tabs. Notes read from the left.
- [ ] How often for all is bold at the right of the band, or at the top right of the first card
      (long text wraps, never clips, never drifts to the middle); each its own shows a clock line
      under each remedy and nothing at the top.
- [ ] Between remedies, bold capitals: AND, ALTERNATE WITH, MIXED WITH, OR. A group is a box with a
      plum border (no bar) headed MIXED TOGETHER (or BOTH, EITHER ONE, ALTERNATING), with + between mixed
      remedies. VoiceOver reads the join as a word.
- [ ] The editor matches: the first card's plum edge, If and Later cards with the same bands and edges, "then take" under an
      If, ✕ in the band; "Note for the 1st line" in its own card with ✕; + Add under the cards.
- [ ] Notes name their level: PROTOCOL NOTE has its own section; a line's says which line; a
      guide ending has NOTE FOR THIS ENDING, and "Note for these remedies" only with two or more
      sets of remedies. Tapping into the protocol note shows iOS's grey ⓧ, which clears it.
- [ ] Multi-line on, the 1st line with a note: turning it off says the note moves; afterwards
      it is at the end of the protocol note and "Note moved to the protocol note" shows.
- [ ] In a step with a Mixed group, Taken shows Mixed greyed, with "Used by the group: Mixed.";
      ticking every remedy in Group with says "Leave at least one remedy out of the group."
- [ ] ⓘ beside Taken (and beside "Taken in the group") is easy to tap and opens a sheet: And, Alternate,
      Mixed, Or, each in a few words; Done closes it. VoiceOver reads it as "What these mean".
- [ ] Type "Cold" in a step: ColdCalm is offered; choosing it (or typing "Boiron AllergyCalm" and +)
      adds it at once, badge COMBO, no potency picker. On the page it is Missing, then ✓ once a
      ColdCalm combination is in the inventory. A text file with "OR AllergyCalm" imports the same.
- [ ] With three or more ungrouped remedies in a step, "Group" shows under + Add a remedy; it opens
      "Group remedies", needs two ticked and one left out, and goes once nothing more can be grouped.
- [ ] Rows: potency badge, name, then 📍 where it is; Have 200C · 📍 where; Missing, or
      Missing · On To Buy; ? to choose. Tapping a missing remedy offers Add to To Buy.
- [ ] VoiceOver reads each card's title as a heading, and each row with its state and where.
- [ ] Guides: a guide's ending shows its remedies in the same cards as a protocol page.

## Duplicate

- [ ] A protocol's ⋯ › Duplicate opens the editor headed Copy of protocol, filled in (condition, source, lines, notes,
      tags); Cancel adds nothing; Save adds a second protocol for the condition, unstarred.
- [ ] A guide's ⋯ › Duplicate opens the editor titled "… (copy)"; Save adds it; the original is
      unchanged. With the free version full, the paywall comes first. Both sync to a second
      device.

## Guides: running and endings

- [ ] Running: a thin progress bar under the title on each question; under it one line with the
      last answer and "N answers ›", the same height after 10 answers as after 1, so the question
      never moves down. Tapping it opens "Your answers": each question small, its answer under it,
      a pencil at the side; tapping one goes back to that question. Long lists scroll; Done
      closes. VoiceOver reads the line as "Your answers, N. Last: …".
- [ ] An ending with protocols shows each as a card (plum header with its source and shape, its
      first remedies with ✓ ⇄ +, "+ If … · Later …", Open protocol ›); tapping opens it. A
      multi-line one says "1st line shown".
- [ ] Editor: Protocols | Remedies is the iOS segmented control. Protocols opens the picker:
      every condition as a card (plum header). Tick a condition: "All · new ones too". Open
      another (tap its name) and tick one protocol: "1 of 3" with –. Unused conditions stay
      folded. Search narrows to matching conditions and protocols. Another condition adds one
      with no protocols yet. Done is off until something is chosen.
- [ ] Back in the editor and when running: the chosen protocols as cards, under a heading for
      each condition when there is more than one; the ending is named "Croup, Chest cold"
      unless it has a title. A protocol added later to a condition ticked whole shows too.
- [ ] Share a guide that opens single protocols from two conditions: the other phone gets
      those protocols and shows the same cards.
- [ ] With a phone on the previous version syncing: the ending opens all of one condition
      (the first ticked whole, else that of the first protocol chosen).

## iOS controls

- [ ] Size unit (Add product), a column's field (Import protocols) and the line menu (protocol
      with 5+ lines) open an iOS action sheet with the current one ticked.
- [ ] Join a shared inventory and Delete all data show iOS alerts; Delete all data's text field
      types normally. Import's Read as C / X / Ask each is the iOS segmented control.

## Remedy and product pages

- [ ] Remedy page: a header card (a white tile with a gold bottle, the name, Remedy) with counts:
      products, potencies, locations, combinations. The white tile reads clearly on the light gold
      band, and is plainly not the solid gold tile of a product page. Each potency is a card: a
      solid gold badge and "2 products" on a light gold band, then each bottle with a green pin
      and where, and a green ×N pill; one that is out says Out. A potency whose bottles are all
      out is headed "Out" with a red dot ("Out · in a combination" when one holds it), never "in
      0 combinations". A potency only in a combination: an outlined card with the ◆ badge. Light
      and dark.
- [ ] Product page: the potency in a big gold tile (COMBO outlined for a combination, a bottle
      for anything else), the name beside it, maker · form · size, then counts. Each location
      has a teal pin. A combination lists its remedies with their potency badges; tapping one
      opens that remedy. In protocols rows have a plum edge; notes sit on a light gold card.
- [ ] Remedy page: + at the top right opens Add with the name filled in (hidden when view
      only); the page ends with Delete remedy, no big button.
- [ ] Add to To Buy is a small link at the bottom, above Delete product; once added it reads
      On To Buy with Remove. Hidden when view only.
- [ ] The Location(s) card lines up with the cards above and below it (here and in the press-
      and-hold sheet).
- [ ] Remedies view: the first remedy of each letter has the gold letter over it; tapping a
      letter in the A–Z index lands on its heading.
- [ ] Products view, A to Z: a card per letter under a gold letter; Recently added: one card.
      Each row ends with a green ×N pill, or a red Out pill, and a rust To Buy pill when listed.
      Light and dark; the cards on the remedy and product pages have the same hairline edge and
      soft shadow as the other cards.

## Add and Edit product form (sections)

- [ ] Add product, light and dark: Scan barcode, Read label and Add kit are three white tiles,
      each an icon over its label, none cut off at the largest text size; below the
      Remedy / Combination / Other switch come REMEDY, DETAILS, LOCATION and MORE sections, each a
      white card with the labels in one column and the values lined up.
- [ ] On an iPhone SE and a 16, Add opens with the keyboard up and Name, Potency and the potency
      chips all visible without scrolling.
- [ ] Add kit with nothing typed: after Add, the kit's case opens and Add is gone. Opened from a
      location's Add a product, the kit is located in that location.
- [ ] Type "arn 200 boi" in Name: the suggestion list opens under the field, not cut off, and
      choosing it fills Name, Potency and Maker. Maker suggests your makers when tapped empty.
- [ ] Size: type 4, tap the unit (g ⇅) to change it; the number and unit stay on one line.
- [ ] Location: the row shows the location's type icon (place, container or case), the − and +
      stay on one line, and "+ Another location" sits in the same card.
- [ ] Tags: tap the row, add a tag in the sheet, Done; the row lists it. Notes grows as you type.
- [ ] More details opens Pellet size (pellets and globules only) and Barcode with its scan button.
- [ ] Edit a product: the title says Edit product and every field shows what was saved.
- [ ] Larger text (Settings › Accessibility › Larger Text, two steps up): labels like "Pellet size"
      wrap rather than overlap the value.
- [ ] Protocols list: still grouped under each condition; each row has a plum book, the source (or
      first remedies) and its shape, with no on-hand status.
- [ ] Run a guide to a protocol ending: each protocol card is its plum title (Condition · Source,
      or the condition alone) and shape, then Open protocol. No remedy rows.

## Protocol editor and Settings (grouped rows)
- [ ] Protocol editor: Condition, Source and Multi-line in one card; each line is a card under its
      heading with ⋯; If, Later and Notes add below; Add a remedy is a row.
- [ ] More: Notes, Tags and Also called rows. Tags and Also called open a sheet; Done shows them on
      the row. Also called says it is shared by every protocol for the condition.
- [ ] Settings: large title; icon tiles (Help grey, Pro and data gold, Protocols plum, iCloud
      teal); Protocols under Features with its footer; Appearance segmented control.
- [ ] iCloud sync shows its status under the switch (Synced 2 min ago. Tap to sync now.); a tap
      syncs; a spinner shows while syncing. Delete all data stays red, in its own card.
- [ ] All of the above in Dark mode: tiles and text readable.

## Import, Help and sheets
- [ ] Settings › Import: what it is for, Columns Aurum reads (Name required) and one gold Choose
      file. Without Pro, the free limit shows under it.
- [ ] Choose a CSV: the file is a row with Change; In this file lists the first products with their
      potency, maker and place, then "and N more"; rows it could not read fully are in Notes.
- [ ] Import with notes: it stays open on Imported and the notes, until Done.
- [ ] Settings › Help: Search Help, then topics in five groups with coloured tiles. A topic opens its
      own page with Related at the end. Searching "barcode" lists each paragraph, under its topic.
- [ ] **[REGRESSION]** Any sheet (Tags, Form, a remedy's actions, the paywall) sits on the bottom
      edge, over the tab bar; a message like "Saved" never covers its last option.

## Empty tabs, protocol import and tag pages
- [ ] Empty Protocols: a book icon, No protocols yet, a rounded Add a protocol button, then Make a
      guide and Import. Empty To Buy: a basket icon, Nothing to buy, and how things get there.
- [ ] Import protocols starts like product Import: what it is for, Columns Aurum reads (Condition,
      Remedies, Line), Choose a file, and Paste text instead below it.
- [ ] The import preview: small uppercase headings (Columns, Found, Numbers with no scale, N of N
      protocols with Select all beside it); gold tick circles, never blue boxes; the eye opens one.
- [ ] A tag's page counts only what it has (never "0 products"); protocols read Condition · Source,
      without the tag again.
- [ ] The Aurum Pro sheet is led by a gold star in a rounded square, as Unlock Pro in Settings.

## Filters and the guide editor
- [ ] Inventory › Filter: small uppercase headings; From and To are rows in a card; Location is a
      row with › (Anywhere, or the place with "Includes locations inside it.").
- [ ] Filter › Location offers Anywhere, then No location: No location shows only products kept
      in no location; Anywhere shows all again.
- [ ] Filter › Potency shows only the scales your products use; a 30CK product shows a CK chip.
- [ ] Protocols › Filter: Clear · Tags · Done at the top, "For protocols and guides.", no big button.
- [ ] A protocol's ⋯ menu has no "Add missing to To Buy…"; each missing remedy's own sheet adds it.
- [ ] Guide editor: Title, then the question and its answers in one card; tapping an answer's
      words renames it, › opens what follows; Add an answer and Add a hint are rows; Tags opens the
      tag sheet; Try it and Map are outlined buttons.
- [ ] Guide "Leads to": Protocols/Remedies and Title in one card; the protocols under their name
      with Change beside it; Remedies keeps its lines and "+ Or"; a shared ending still offers
      Unlink; Note is a row.

## Sharing
- [ ] After joining an inventory (Can make changes or View only), Inventory shows "Shared with you ·
      …" under its title; tapping it opens Settings. On your own inventory, no line.
- [ ] Opening a guide file sent from another iPhone: "Add the guide …?" with "Includes N protocols.";
      Add adds the guide and every protocol at once, no list to tick. Free version past the limit:
      Pro is offered first, and Not now adds nothing.

## Copying titles, potency choices and import names

- [ ] Press and hold the title of a protocol, a remedy and a product page: iOS's menu shows Copy;
      Copy puts the whole title on the clipboard (paste it in Notes to check), however much the
      press selected.
- [ ] A remedy written "Apis 30C or 200C or 1M": its badge on the protocol page shows the three
      stacked, each readable, also with Larger Text on; with one of them on hand the row says
      "Have 200C".
- [ ] Protocol editor: give two remedies their own How often, then tap One How often for all; the
      message offers Undo, which puts each remedy's own back.
- [ ] Importing a file with a name Aurum asks about: under the name, the protocols it is in (3,
      then Show all); tapping one opens its preview, and closing it keeps the choice made.
