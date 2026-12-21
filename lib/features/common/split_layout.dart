import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

/// iPad: wide enough for a list and its page side by side. Narrower (an
/// iPhone, or an iPad in Split View or Slide Over) is the iPhone layout.
const splitWidth = 700.0;

/// Wide enough for the sidebar to stay open beside them (an iPad held
/// sideways). Narrower, it folds away behind its button.
const sidebarWidth = 1000.0;

/// Whether [context] is wide enough for a list and its page side by side.
bool isSplit(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= splitWidth;

/// Around the list shown beside a page: the tab it is in ("/inventory")
/// and the page showing ("/inventory/remedy/Arnica%20montana"), so the
/// list marks it and opens others in its place.
class SplitList extends InheritedWidget {
  const SplitList({
    required this.root,
    required this.showing,
    required super.child,
    super.key,
  });

  final String root;
  final String showing;

  /// The tab whose list is beside the pages now, wide; null when the
  /// lists are not shown (iPhone, or a page over them).
  static String? active;

  static SplitList? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SplitList>();

  /// Whether [path] ("/remedy/Arnica%20montana") is the page showing.
  bool shows(String path) => showing == '$root$path';

  @override
  bool updateShouldNotify(SplitList old) =>
      old.root != root || old.showing != showing;
}

/// Around the pages shown beside a list: which navigators those are, so
/// the first page in one shows no back button (the list is beside it).
class SplitPages extends InheritedWidget {
  const SplitPages({required this.beside, required super.child, super.key});

  /// Whether a navigator's pages are shown beside its list now.
  final bool Function(NavigatorState navigator) beside;

  static SplitPages? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SplitPages>();

  @override
  bool updateShouldNotify(SplitPages old) => old.beside != beside;
}

/// Opens [path] ("/remedy/x"): from the list beside a page, as that page,
/// in place of the one there; anywhere else, on top, as on iPhone.
Future<void> openPage(BuildContext context, String path) async {
  // From a list, or from a sheet or form over it (no list above them):
  // the list beside the pages now, if there is one.
  // From a page beside the list, the next page goes on top, with Back.
  final root =
      context.getInheritedWidgetOfExactType<SplitList>()?.root ??
      (context.getInheritedWidgetOfExactType<SplitPages>() == null
          ? SplitList.active
          : null);
  if (root == null) {
    await context.push(path);
    return;
  }
  // A path in a tab of its own ("/places/x") is gone to as it is, beside
  // that tab's list.
  final inTab = splitRoots.any((r) => path.startsWith('$r/'));
  context.go(inTab ? path : '$root$path');
}

/// The tabs whose list stays beside their pages on iPad.
const splitRoots = ['/inventory', '/places', '/protocols'];

/// The last part of an editor's address when it opens in its page's place.
const editHere = 'edit-here';

/// Whether the page under [context] is shown beside its list.
bool isBeside(BuildContext context) {
  final pages = SplitPages.maybeOf(context);
  final navigator = Navigator.maybeOf(context);
  return pages != null && navigator != null && pages.beside(navigator);
}

/// Opens the editor of the page at [page] ("/protocol/x"): in that page's
/// place beside its list on iPad, so the list stays; else full screen.
Future<void> openEditor(BuildContext context, String page) async {
  await context.push('$page/${isBeside(context) ? editHere : 'edit'}');
}

/// Whether a page's top bar shows a back button: not on the first page
/// beside a list, which has nothing of its own to go back to.
bool showsBack(BuildContext context) {
  if (!isBeside(context)) return true;
  final navigator = Navigator.of(context);
  final settings = ModalRoute.of(context)?.settings;
  final index = navigator.widget.pages.indexWhere(
    (p) => identical(p, settings),
  );
  return index != 1;
}

/// A list's first screen, or, beside it on iPad, what shows before
/// anything is chosen: [nothing] ("Choose a remedy"), quietly.
class SplitRoot extends StatelessWidget {
  const SplitRoot({required this.nothing, required this.child, super.key});

  final String nothing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!isSplit(context)) return child;
    final colors = context.pasColors;
    return Scaffold(
      key: const ValueKey('split-nothing'),
      appBar: AppBar(automaticallyImplyLeading: false),
      body: Center(
        child: Text(
          nothing,
          style: PasTypography.bodyLarge.copyWith(color: colors.conclusionText),
        ),
      ),
    );
  }
}

/// [child], outlined in gold while it is the page showing beside its list
/// ([path], e.g. "/remedy/Arnica%20montana").
class SplitSelected extends StatelessWidget {
  const SplitSelected({
    required this.path,
    required this.child,
    this.radius = 16,
    this.row = false,
    super.key,
  });

  final String path;
  final Widget child;
  final double radius;

  /// A row in a card: tinted, as a cell is, in place of an outline.
  final bool row;

  @override
  Widget build(BuildContext context) {
    final on = SplitList.maybeOf(context)?.shows(path) ?? false;
    if (!on) return child;
    if (row) {
      return DecoratedBox(
        key: const ValueKey('split-selected'),
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          color: context.pasColors.primaryAction.withValues(alpha: 0.12),
        ),
        child: child,
      );
    }
    return DecoratedBox(
      key: const ValueKey('split-selected'),
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: context.pasColors.primaryAction, width: 2),
      ),
      child: child,
    );
  }
}

/// On iPad, the sidebar: whether it is folded away, and how to show it.
class SidebarControl extends InheritedWidget {
  const SidebarControl({
    required this.folded,
    required this.show,
    required super.child,
    super.key,
  });

  final bool folded;
  final VoidCallback show;

  static SidebarControl? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SidebarControl>();

  @override
  bool updateShouldNotify(SidebarControl old) => old.folded != folded;
}

/// The button that shows the folded sidebar, for the leading edge of a
/// tab's first screen; null when there is no sidebar or it is showing.
Widget? sidebarButton(BuildContext context) {
  final control = SidebarControl.maybeOf(context);
  if (control == null || !control.folded) return null;
  return IconButton(
    key: const ValueKey('sidebar-show'),
    tooltip: 'Show sidebar',
    icon: const Icon(Icons.view_sidebar_outlined),
    onPressed: control.show,
  );
}

/// On iPad, [child] (Settings, a form) at a width it reads well at,
/// centred, rather than stretched across the screen; as it is on iPhone.
class ReadableWidth extends StatelessWidget {
  const ReadableWidth({required this.child, super.key});

  final Widget child;

  static const width = 720.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth <= width + 80) return child;
      final colors = context.pasColors;
      return ColoredBox(
        color: colors.pageGround,
        child: Center(
          child: Container(
            key: const ValueKey('readable-width'),
            width: width,
            decoration: BoxDecoration(
              border: Border.symmetric(
                vertical: BorderSide(color: colors.divider, width: 0.5),
              ),
            ),
            child: child,
          ),
        ),
      );
    },
  );
}
