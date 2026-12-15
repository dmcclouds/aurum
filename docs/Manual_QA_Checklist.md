# Manual QA checklist

These are things automated tests cannot show. Run them on a real iPhone from a TestFlight build
before each release.

## First run
- [ ] The app opens to an empty inventory with "Add a remedy" and "Import"; Import opens the import screen, which says where the file comes from.
- [ ] Light and dark mode both read clearly. Green text and buttons, and the + button reads as
      metallic gold (not mustard or brown) in both.
- [ ] Dynamic Type at the largest size: no clipped text on the inventory, product, or reorder screens.

## Capture
- [ ] Scan asks for camera permission once, using the wording from Info.plist.
- [ ] Scanning a Boiron or Hyland's tube fills in name, potency and maker from openFDA. Note
      every barcode that does not; this coverage has not been verified.
- [ ] A barcode saved once is recognised instantly the next time, even offline.
- [ ] Boiron SinusCalm (barcode 3 06969 33804 9) is found in the FDA directory, though its barcode
      carries 0696 where its FDA code has 0220.
- [ ] Find on a known barcode you don't have shows "Not in inventory" with the product's name, maker
      and form, and Add it.
- [ ] Editing a product, the scan button by Barcode (More details) scans with the camera and fills
      only the barcode; after saving, scanning that barcode finds the product.
- [ ] Unlock Pro with RevenueCat or the App Store misconfigured names the RevenueCat error code.
- [ ] Read label works on a curved tube and on a flat box. Lot and expiry lines are ignored.
- [ ] Read label from a photo-library image works (Photos, on the label camera).
- [ ] The label camera shows a frame with dimmed surroundings. Text outside the frame (a second
      label, a shelf tag) is not read; text slightly over the edge still is.
- [ ] Scan a product you own: Empty / Used one, Low and Add to list work from the sheet, and the
      result shows in the sheet with Undo. Press and hold the row for the full menu.
- [ ] Press and hold a product on a remedy page opens the menu (with a haptic), not the product.
- [ ] The barcode scanner only scans a barcode inside its frame: hold two tubes so one code is
      outside the frame and check the inside one is the one found.
- [ ] Light toggles the torch on both camera screens.
- [ ] Read label on "Calcarea 30C" asks Which remedy? with each Calcarea listed. Choosing one
      fills the name; Other lets you type it; Skip leaves it blank.
- [ ] Read label reads a European name (Natrium chloratum D6) and an abbreviation (Nat-m. 30C)
      as Natrum muriaticum.
- [ ] In airplane mode, a scan falls back to typing with no hang longer than about 8 s.

- [ ] On the add screen, Form → Other: type "suppositories". It saves as "Suppositories" and
      shows as a chip on the next product. Size unit → Other works the same way.
- [ ] **[REGRESSION]** Right after saving a product, the "Saved" message sits above the + button,
      not over it, so + can be tapped straight away.
- [ ] The home-screen icon is the gold corked vial with an "Au" label on a charcoal gradient. It still reads as
      a remedy vial at the smallest size (Settings and Spotlight).

## Quantity and the two views
- [ ] The Inventory tab opens on Remedies. Each remedy shows only the potencies held, coloured by
      level. Tapping one opens its page, grouped by potency, with each product's place.
- [ ] Products lists every product and sorts. The choice is remembered after quitting the app.
- [ ] On a product, − and + change the quantity; tapping the number lets you type 40.
- [ ] With a quantity of 3, tap Empty: "Next one opened · 2 left" appears, the level is cleared,
      and Undo puts it back.
- [ ] A new product has no level, and no level badge shows anywhere. Tapping a level sets it;
      tapping it again clears it.
- [ ] Two makers of one remedy and potency (say Boiron 80 pieces, Helios 270) are two products. On
      the remedy page each row leads with maker, form and size.
- [ ] Add a product identical to one in the same place: "Already in inventory" offers to add it.
      The same product in a different place is saved separately, with no question.
- [ ] The count at the top includes quantities: three products of five show "15 products".
- [ ] VoiceOver reads a product with a quantity as "…, 3 of them".

## Places and cases
- [ ] Create a case with 50 slots. The grid is readable, and tapping an empty slot adds into it.
- [ ] "Save and add another" moves on to the next free slot.

## Sync (two devices, same Apple ID)
- [ ] Check the CloudKit Console's **Production** environment, not Development: it lists Product,
      Location, Barcode, CaseTemplate and SavedView, each with a `payloadJSON` String field. If
      any is missing, every save of that type fails with "Cannot create new type X in production
      schema". Family sharing also needs `cloudkit.share` (fields `cloudkit.title`,
      `cloudkit.type` String, `cloudkit.thumbnailImageData` Bytes): Production never creates it, so add
      it in Development and deploy.
- [ ] An edit on device A shows on B after B is opened. Deletes sync too.
- [ ] Editing the same product on both while offline keeps the later edit on both devices.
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
- [ ] A: Delete all data warns it deletes for the people it is shared with.
- [ ] B signs out of iCloud / into another Apple ID while a member: B shows that account's own
  inventory; nothing of A's is uploaded to it.

## Layout and Help

- [ ] Add screen: Potency shows six chips and Form four plus More…; More… lists every form and
      Other….
- [ ] Places and a place's contents use rounded cards like the rest of the app. Kits and Find are
      labelled in words.
- [ ] The tab and every label say Location, not Place.
- [ ] Kits and a location's menu › Add a kit here: Located in is preset to the location you're in.
- [ ] With a filter on, the × on Filter clears it and leaves the search text.
- [ ] Saving into a filled slot offers Keep both, Replace and Use slot N; Replace leaves the other
      one in the case under Not in a slot.
- [ ] Messages read short: the duplicate note says "Already have 1 · Kitchen".
- [ ] Adding from the + inside a location opens Add with no glitch in the transition.
- [ ] Swipe a product left: a red Delete shows; a swipe alone deletes nothing; Undo restores. It
      doesn't fight the iOS back swipe or vertical scrolling. Works in Inventory, a location and a
      remedy page; on the shopping list it reads Off list.
- [ ] Press and hold a location row, a filled slot and a shopping list row: each opens its menu.
- [ ] Settings › Delete all data: Delete stays off until ERASE is typed. After it, a second device
      empties at its next sync; learned barcodes still fill a scan.
- [ ] Settings › iCloud sync: on after a fresh install. Off asks first; edits made while off don't
      reach the other device, and appear there after turning it back on.
- [ ] Import a CSV saved by Excel with semicolons (European region) and US dates like 12/2027: rows
      and expiry dates come in. Import the same file again: Skip changes nothing.
- [ ] Move a product into a filled slot: Keep both, Replace or Use slot N; Undo puts both back.
- [ ] A 50-slot case: List shows one slot per row with full names; Grid marks a shared slot "+1
      more". The choice stays after leaving.
- [ ] Type HemCalm, pick the Pellets suggestion, then choose Ointment: the remedies change to the
      ointment's.
- [ ] Choose Tablets, then type Traumeel: the button reads "Fill in Traumeel's ointment remedies
      (14)", the form stays Tablets, and a note says the list is for the ointment.
- [ ] Settings › Display: Light and Dark switch at once and stay after relaunch; Automatic follows
      the iPhone's Display & Brightness, including when it changes while Aurum is open.
- [ ] [REGRESSION] Swipe a product off the Reorder list: "Off the Reorder list" with Undo shows, then goes
      away by itself after a few seconds. The same for Deleted messages.
- [ ] Settings shows Help first; Help's contents jump to each section.
- [ ] Delete Aurum and reinstall with the same iCloud account: everything returns.

## Combinations

- [ ] Typing ColdCalm suggests "ColdCalm · Boiron · 9 remedies"; choosing it fills in each remedy.
- [ ] Scanning a ColdCalm (or other US combination) barcode names its remedies as homeopaths do
      (Allium cepa, not Onion).
- [ ] A photo of a ColdCalm front label is read as ColdCalm with its remedies.
- [ ] An unknown name offers Combination remedy; it saves with only the name.
- [ ] A remedy page lists the combinations it is in, under Also in.
- [ ] Korsakovian potencies show as CK (Joette Calabrese kit: 200CK).

## Potency chip colours

- [ ] Chips are coloured by range (Ø, X, below 30C, 30C, 200C, 1M and up, LM) and read clearly in
      light and dark mode. The Low and Empty dots stand out on every colour.

## Move contents

- [ ] Place menu › Move contents moves every product and inner place to the chosen place, then asks
      whether to delete the emptied one.

## Maker kits

- [ ] Places › kit button lists Boiron, Helios and Washington Homeopathic kits. Adding one creates a
      case with a slot per bottle, fills it, and opens it.
- [ ] On the free version, a large kit offers Pro, or adding only what fits. Not now adds nothing,
      not even the case.
- [ ] Deleting a place that holds anything offers Delete all, Keep products (or Keep contents), or Cancel.
- [ ] Compare one real kit you own against its list. Note any slot-order differences.

## Expiration reminders

- [ ] Reminders are off on a fresh install. Turning them on asks for notification permission once.
- [ ] Denying permission leaves the switch off and says to allow it in the Settings app.
- [ ] With a product expiring next month: set the phone's date to the 1st of that month, 8:59, and
      wait. The notification arrives at 9:00 and names the product.
- [ ] Turning reminders off removes pending ones (change the date again: nothing arrives).

## Purchases (sandbox account)
- [ ] Adding the 21st product shows the paywall with the App Store price.
- [ ] Buying unlocks at once and survives a relaunch while offline.
- [ ] "Restore purchase" works on a second device.
- [ ] The Customer ID at the bottom of Settings matches the customer in RevenueCat, and tapping it
      copies it. It is hidden in builds without a RevenueCat key.
- [ ] A Family Sharing member gets Pro.
- [ ] Importing 30 rows on Free offers "Add the first N".

## VeraLume link
- [ ] `aurum://app/find?q=arnica` from Safari opens Aurum already searched.
- [ ] After an edit, `aurum_inventory_summary.json` updates in the App Group container. Check
      from VeraLume once it reads the group.

## Sharing and export
- [ ] Sharing the shopping list gives clean text in Messages and Notes.
- [ ] An exported CSV opens correctly in Numbers and Excel, accents included, and imports back
      with no changes.
