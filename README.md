# Aurum Apothecary

An inventory app for homeopathic remedies. It keeps track of what you have, where it is
(down to the numbered slot in a case), how full it is, and what to buy again.

- **Fast entry.** It starts by scanning: learned barcodes first, then the FDA's public NDC
  directory. Next it reads the label on the device with Apple Vision. Last comes type-ahead,
  where shorthand such as `arn 200 boi` works. Every route ends on a confirm screen.
- **Places and cases.** Places nest to any depth. Cases have numbered slots, and you can save a
  case as a template and fill another case from it.
- **Quantity and level.** Identical bottles in one place are one product with a quantity; adding
  a duplicate offers to add to it. Each product's open bottle is Full, Half, Low or Empty; Empty
  with spares opens the next. The last one going Low or Empty goes on the shopping list, which
  is grouped by vendor and moves from To buy to Ordered to Received.
- **Finding things.** Remedies (one card per remedy with a coloured chip per potency held, opening
  a remedy page) or Products (every product, sortable). Search, filters, saved views, and
  "where is it" scanning.
- **iCloud sync** across your own devices through CloudKit's private database.
- **Free and Pro.** Free holds 20 products with every feature. Pro is a one-time unlock through
  RevenueCat (entitlement `aurum_apothecary_pro`).
- **VeraLume link.** A summary JSON is written to the App Group `group.com.xaleth.aurum`.
  `aurum://app/find?q=` opens the inventory already searched.

Aurum is an inventory tool only. It gives no medical advice.

## Development

See `CLAUDE.md` for the architecture and working rules.

```
cp env.json.example env.json     # add your RevenueCat public iOS key
flutter pub get
flutter test
```

iOS builds run on Codemagic (`codemagic.yaml`), with secrets in the `aurum_secrets` group.

### VeraLume summary contract (version 1)

The file is `aurum_inventory_summary.json` in the App Group container, and
`lib/domain/inventory_summary.dart` is its source of truth. It lists single and combination
products (not "other"), each with its remedy names, potencies, level and place. Bump `version`
for any change that would break a reader.
