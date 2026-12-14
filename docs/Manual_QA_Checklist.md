# Manual QA checklist

These are things automated tests cannot show. Run them on a real iPhone from a TestFlight build
before each release.

## First run
- [ ] The app opens to an empty inventory with "Add a remedy" and "Import a spreadsheet".
- [ ] Light and dark mode both read clearly, and the gold accent looks right on both.
- [ ] Dynamic Type at the largest size: no clipped text on the inventory, product, or reorder screens.

## Capture
- [ ] Scan asks for camera permission once, using the wording from Info.plist.
- [ ] Scanning a Boiron or Hyland's tube fills in name, potency and maker from openFDA. Note
      every barcode that does not; this coverage has not been verified.
- [ ] A barcode saved once is recognised instantly the next time, even offline.
- [ ] Read label works on a curved tube and on a flat box. Lot and expiry lines are ignored.
- [ ] Read label from a photo-library image works.
- [ ] In airplane mode, a scan falls back to typing with no hang longer than about 8 s.

- [ ] On the add screen, Form → Other: type "suppositories". It saves as "Suppositories" and
      shows as a chip on the next product. Size unit → Other works the same way.
- [ ] **[REGRESSION]** Right after saving a product, the "Saved" message sits above the + button,
      not over it, so + can be tapped straight away.
- [ ] The home-screen icon is the gold "Au" tile and stays clear at the smallest size (Settings
      and Spotlight).

## Places and cases
- [ ] Create a case with 50 slots. The grid is readable, and tapping an empty slot adds into it.
- [ ] "Save and add another" moves on to the next free slot.

## Sync (two devices, same Apple ID)
- [ ] Check the CloudKit Console's **Production** environment, not Development: it lists Product,
      Location, Barcode, CaseTemplate and SavedView, each with a `payloadJSON` String field. If
      any is missing, every save of that type fails with "Cannot create new type X in production
      schema".
- [ ] An edit on device A shows on B after B is opened. Deletes sync too.
- [ ] Editing the same product on both while offline keeps the later edit on both devices.
- [ ] Signed out of iCloud: Settings says so, and the app keeps working locally.
- [ ] Switching Apple ID re-uploads local data to the new account and leaves nothing behind.

## Purchases (sandbox account)
- [ ] Adding the 21st product shows the paywall with the App Store price.
- [ ] Buying unlocks at once and survives a relaunch while offline.
- [ ] "Restore purchase" works on a second device.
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
