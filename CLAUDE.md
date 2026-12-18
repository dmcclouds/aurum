# Aurum Apothecary: working rules

Aurum is an iOS-first Flutter app for keeping an inventory of homeopathic remedies. It is an
**inventory tool only**. It never suggests remedies or protocols, matches symptoms, or writes
dosing of its own. Protocols and guides (the user's own questions, leading to their remedies or
protocols) are the user's own: Aurum stores what they enter or import and checks
it against their inventory, ships none, and stores no person, symptoms, dates taken, doses logged,
results or reminders.

These rules are adapted from VeraLume (`pas`) and apply to every change.

## Architecture

Layering is strict. Each layer imports only the layers listed before it.

1. `lib/domain/`: pure Dart. Models and rules, with no Flutter and no I/O. Allowed packages are `meta`, `collection`, `csv` and `veralume_domain`.
2. `lib/data/`: the Drift database and `InventoryRepository`.
3. `lib/application/`: `InventoryService`, `SyncEngine` and import preparation.
4. `lib/infrastructure/`: the platform edges, which are CloudKit, Vision OCR, openFDA, RevenueCat and the App Group.
5. `lib/features/`: screens and widgets.
6. `lib/app/`: theme, providers, router and wiring (`services.dart`, `main.dart`).

Shared UI and the domain come from VeraLume's packages as git dependencies pinned to a `pas`
commit. Changes to `pas` go on a branch and are never merged without review.

## Rules

- **Schema migrations never lose data.** Each bump of `schemaVersion` adds a fixture to
  `test/data/migration_test.dart` that builds the old schema and proves every row survives.
- **Older records always work.** Every product, place and setting that an
  earlier version stored or synced must still read, show and save unchanged.
  Changing a field's format, a built-in list (forms, units) or how a value
  is displayed never rewrites saved data or rejects an old value. Add each
  such case to `test/data/stored_records_test.dart`. Devices on the old and
  new versions sync with each other, so a new stored format must also be one
  the previous version reads.
- **Completeness sweep.** Adding or changing a product field touches all of these:
  - `Product` JSON
  - CSV columns and aliases (`csv_codec.dart`)
  - search (`inventory_filter.dart`)
  - the form and detail screens
  - the VeraLume summary, if relevant
  - help
  - tests

  Sync carries the whole JSON payload, so it needs no change.
- **Sync safety.** Deletes always write a tombstone. Dirty flags clear only when the uploaded
  content is unchanged. Conflicts are resolved last-writer-wins by `updatedAt`, except
  products: when both sides changed one since the version both had (`basePayload`), they merge
  field by field and counts combine (`product_merge.dart`); a field both changed goes to the
  later edit. A merge never runs on an edit coming back unchanged, so nothing counts twice.
- **A new synced record type needs a CloudKit schema deploy.** Device and TestFlight builds use
  CloudKit's Production environment, which never creates record types itself. Each type in
  `RecordType` (`inventory_repository.dart`) must exist in the CloudKit Console with one String
  field, `payloadJSON`, and be deployed to Production. New fields need nothing, because
  everything lives inside that one JSON field.
- **Existing data is never locked.** The free limits (20 products; 2 protocols; 1 guide without Pro) only gate *adding*.
- **Help stays current.** `lib/features/help/help_content.dart` is tested against the code
  (`test/features/help_content_test.dart`). Update both when behaviour changes.
- **The protocol editor and the text format change together.** Anything the editor can make
  (`lib/features/protocols/line_editor.dart`, `lib/domain/protocol.dart`) must be written and
  read back the same by `lib/domain/protocol_text.dart`, with a round-trip test in
  `test/domain/protocol_text_test.dart`. Anything the text format can say must be makeable and
  shown in the editor. Update Help's "Protocols as text" examples and the template with it. Never
  let the two drift.
- **Frictionless and uncluttered UI.** Copy is plain and short. Text meets WCAG AA contrast
  (`test/app/theme_contrast_test.dart`).
- **Tests for every workflow and screen.** Workflow tests live in `test/workflows/`. Fix causes,
  not symptoms. Never weaken a test to make it pass.
- **Say what is verified and what is only believed.** The Swift files cannot be compiled on
  Windows, so say so when they change.
- **Manual QA.** Keep `docs/Manual_QA_Checklist.md` current for anything only a device can show
  (camera, Vision, CloudKit, purchases).
- **Flag regulatory concerns.** Watch for anything that reads as medical advice, App Store
  health-claim rules, or privacy disclosures (`ios/Runner/PrivacyInfo.xcprivacy`).

## Commands

```
flutter pub get
dart run build_runner build      # after changing lib/data/database.dart
flutter analyze
flutter test
flutter build ipa --dart-define-from-file=env.json   # macOS / Codemagic only
```
