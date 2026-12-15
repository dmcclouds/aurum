# Design notes

Decisions worth remembering, and how to undo them.

## The gold floating Add button (removed December 2026)

Inventory's Add moved from a floating button to a + in the navigation bar
(top right, with Settings at the top left), as iOS apps with a tab bar do.
The floating button was more prominent and easier to reach one-handed on a
large iPhone, and echoed the app icon. If those matter more, bring it back.

How it looked: a circle filled with the app icon's metallic gold gradient
(`AurumColors.goldGradient` in `lib/app/theme.dart`: `#FBE7A6` → `#E9C562`
→ `#CF9E39`, top left to bottom right), with a charcoal + (`AurumColors.onGold`,
`#1E1E20`) at size 28. `AurumColors.goldDeepest` (`#CF9E39`) was its
background colour under the gradient. Standard FAB size (56), bottom right.

The widget, as it was in `lib/features/common/widgets.dart`:

```dart
/// The add button: metallic gold, like the app icon, with a charcoal +.
class GoldFab extends StatelessWidget {
  const GoldFab({required this.tooltip, required this.onPressed, super.key});

  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FloatingActionButton(
    // Several screens with this button stay alive under one route (each
    // tab keeps its stack), so the default shared hero tag would clash
    // when the Add screen opens. The button needs no hero flight.
    heroTag: null,
    tooltip: tooltip,
    onPressed: onPressed,
    shape: const CircleBorder(),
    clipBehavior: Clip.antiAlias,
    backgroundColor: AurumColors.goldDeepest,
    foregroundColor: AurumColors.onGold,
    child: Ink(
      decoration: const BoxDecoration(gradient: AurumColors.goldGradient),
      child: const SizedBox.expand(child: Icon(Icons.add, size: 28)),
    ),
  );
}
```

How Inventory used it (`lib/features/inventory/inventory_screen.dart`),
hidden while selecting, for a view-only member, and on an empty inventory
(which shows its own Add a remedy button):

```dart
floatingActionButton:
    viewOnly || _selecting || (all.value?.isEmpty ?? true)
    ? null
    : GoldFab(
        key: const ValueKey('add'),
        tooltip: 'Add',
        onPressed: () => context.push('/add'),
      ),
```

To restore it:

- Put the widget back.
- Use it in Inventory, and remove the + from the app bar's actions. Keep the
  key `add`: the tests use it.
- Restore the list's bottom padding to `PasSpacing.fabClearance` (96) in
  `inventory_screen.dart` and `remedy_list.dart`, so the last row isn't
  under the button.
- Put back the QA item: the "Saved" message sits above the button, not
  over it.
- Update the test "Add and Settings are in the navigation bar, not floating"
  in `test/workflows/inventory_workflows_test.dart`.

The same button was also on each location page (Add here) until the
Locations outline redesign removed it.
