# App Store submission: Aurum Apothecary

Everything to paste into App Store Connect, checked against the app (Help is
the source). No health claims: Aurum is an inventory tool; it never says a
remedy treats or helps anything.

## Listing

- **Name:** Aurum Apothecary
- **Subtitle (30):** Homeopathy, finally organized
- **Promotional text (170):** Every remedy you own, and exactly where it is. Add
  your kits, read labels with the camera, and keep your protocols beside the
  remedies they call for.
- **Keywords (100):** homeopathy,homeopathic,remedies,remedy,inventory,kit,potency,protocols,pellets,organizer,tracker
  (no maker names: Apple rejects other companies' brands as keywords)
- **Category:** Lifestyle; secondary Utilities. Not Medical or Health & Fitness.
- **Support URL:** https://xaleth.com/aurum-support
- **Marketing URL:** https://xaleth.com/aurum
- **Privacy Policy URL:** https://xaleth.com/aurum-privacy
- **Copyright:** 2026 Xaleth LLC

### Description

```
Every homeopathic remedy you own, and exactly where it is.

ADD IT ONCE. FIND IT FAST.
• Single and combination remedies, with over 250 combination products built in
• Read a label with your camera, or scan a barcode once and it's remembered
• Browse by remedy, product or location, or search
• Exact location: cabinet, drawer, bag or kit, down to the slot

OWN A KIT? ADD IT ALL AT ONCE.
Kits from Boiron, Helios and Washington Homeopathic Products are built in.

SYNCED AND SHARED
• Your inventory, protocols and guides on your iPhone and iPad
• Share it all with your family; everyone stays up to date

PROTOCOLS THAT KNOW YOUR INVENTORY
• Every remedy a protocol calls for, and where to find it
• Missing the exact potency? See the ones you have
• Guides: your own questions, leading to your remedies or protocols
• Turn your notes into protocols with any AI chat, then import
• Send protocols and guides to anyone with Aurum
• Only need the inventory? Turn protocols and guides off

A SHOPPING LIST, BUILT IN
Low, out, or missing from a protocol? Add it to To Buy in one tap.

FREE TO START
Free holds 20 products, 2 protocols and 1 guide, with every feature. Aurum Pro
is one payment: no limits, covering everyone you share with. No subscription.

YOURS ALONE
No account, no ads, no tracking. Everything stays on your devices and in your
own iCloud.

Aurum stores the protocols and guides you write or import. It does not
suggest remedies or give medical advice.
```

## App Privacy (App Store Connect › App Privacy)

- **Data collection:** Yes, one type: **Purchases › Purchase History**
  (RevenueCat, which checks Pro).
  - Purposes: **App Functionality** and **Analytics** (RevenueCat requires
    both for every app that uses it).
  - Linked to the user's identity: **No** (anonymous RevenueCat IDs only).
  - Used for tracking: **No**.
- Everything else: **not collected**. iCloud data sits in the user's own
  account, which Apple does not count as collected by the developer. A barcode
  lookup sends only the product code to the FDA's public directory. Label
  photos are read on the device.

## Age rating

Answer **None** to every question, giving **4+**. Aurum ships no medical or
treatment information: protocols and guides are the user's own.

## Pro in-app purchase

- Price schedule: $19.99 base; $14.99 as a Temporary Price Change from release
  for about 6 weeks.
- Attach it to this version, with its review screenshot (the paywall).

## App Review note

```
Aurum Apothecary is an inventory app for the homeopathic remedies a person
owns. Aurum ships no protocols, guides or medical content and never suggests
remedies: protocols and guides are written or imported by the user, and Aurum
only shows which of their listed remedies are in the user's inventory and
where they are kept.

No account is needed. To try everything, add a few products (+ on Inventory),
then add a protocol (+ on Protocols). Aurum Pro (one-time purchase) removes
the free limits of 20 products, 2 protocols and 1 guide; it can be bought and
restored in Settings with a sandbox account.
```

## Screenshots

- iPhone 6.9" (1320 × 2868): from iPhone 16 shots, scaled.
- iPad 13" (2064 × 2752): from iPad 10th generation shots, framed.

## Before submitting

- [ ] Device QA of the release build (docs/Manual_QA_Checklist.md).
- [ ] CloudKit Production has Product, Location, Barcode, Protocol, ToBuyItem,
      Guide and Plan, each with a `payloadJSON` String field.
- [ ] Export compliance: already answered in Info.plist
      (`ITSAppUsesNonExemptEncryption` = false).
- [ ] Site: aurum-release-page pushed on release day (privacy and support URLs
      must be live before review).
