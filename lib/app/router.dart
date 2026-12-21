import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../domain/product.dart';
import '../domain/protocol.dart';
import '../domain/protocol_text.dart';
import '../features/common/split_layout.dart';
import '../features/guides/guide_editor_screen.dart';
import '../features/guides/guide_map_screen.dart';
import '../features/guides/guide_run_screen.dart';
import '../features/help/help_screen.dart';
import '../features/inventory/inventory_screen.dart';
import '../features/inventory/remedy_screen.dart';
import '../features/places/places_screen.dart';
import '../features/product/product_detail_screen.dart';
import '../features/product/product_form_screen.dart';
import '../features/protocols/protocol_editor.dart';
import '../features/protocols/protocol_import_screen.dart';
import '../features/protocols/protocol_screen.dart';
import '../features/protocols/protocols_screen.dart';
import '../features/reorder/reorder_screen.dart';
import '../features/settings/backup_export.dart';
import '../features/settings/import_export.dart';
import '../features/settings/settings_screen.dart';
import '../features/tags/tag_screen.dart';
import 'providers.dart';

/// The tab roots, in branch order.
const _roots = ['/inventory', '/places', '/protocols', '/reorder'];

/// Pages that open inside whichever tab is showing, so the tab bar stays.
const _details = {'product', 'remedy', 'protocol', 'guide', 'tag', 'settings'};

/// The tab whose stack [state] is in.
String _root(GoRouterState state) {
  final first = state.uri.pathSegments.firstOrNull;
  return _roots.contains('/$first') ? '/$first' : _currentRoot;
}

/// The tab showing now, kept by the tab bar.
String _currentRoot = _roots.first;

/// Each tab's own navigator, in branch order: the tab bar asks whether a
/// tab is on its first screen, and scrolls that screen.
List<GlobalKey<NavigatorState>> _tabKeys = [
  for (final _ in _roots) GlobalKey<NavigatorState>(),
];

/// A page's own screens, under each tab: product, remedy, protocol, guide,
/// tag, settings. A link such as /product/x lands in the current tab.
/// Editors open on [rootKey], above the tabs, full screen.
List<RouteBase> _detailRoutes(GlobalKey<NavigatorState> rootKey) => [
  GoRoute(
    path: 'protocol/:id',
    builder: (context, state) =>
        ProtocolScreen(protocolId: state.pathParameters['id']!),
    routes: [
      ..._editRoutes(
        rootKey,
        'protocol',
        (id) => ProtocolEditorScreen(protocolId: id),
      ),
    ],
  ),
  GoRoute(
    path: 'guide/:id',
    builder: (context, state) =>
        GuideRunScreen(guideId: state.pathParameters['id']!),
    routes: [
      ..._editRoutes(rootKey, 'guide', (id) => GuideEditorScreen(guideId: id)),
      GoRoute(
        path: 'map',
        builder: (context, state) =>
            GuideMapScreen(guideId: state.pathParameters['id']),
      ),
    ],
  ),
  GoRoute(
    path: 'tag/:tag',
    builder: (context, state) => TagScreen(tag: state.pathParameters['tag']!),
  ),
  GoRoute(
    path: 'remedy/:name',
    builder: (context, state) =>
        RemedyScreen(name: state.pathParameters['name']!),
  ),
  GoRoute(
    path: 'product/:id',
    builder: (context, state) =>
        ProductDetailScreen(productId: state.pathParameters['id']!),
    routes: [
      ..._editRoutes(
        rootKey,
        'product',
        (id) => ProductFormScreen(productId: id),
      ),
    ],
  ),
  GoRoute(
    path: 'settings',
    builder: (context, state) => const ReadableWidth(child: SettingsScreen()),
    routes: [
      GoRoute(
        path: 'import',
        redirect: (context, state) =>
            _notViewOnly('${_root(state)}/settings')(context, state),
        builder: (context, state) => const ReadableWidth(child: ImportScreen()),
      ),
      GoRoute(
        path: 'backup-export',
        builder: (context, state) =>
            const ReadableWidth(child: BackupExportScreen()),
      ),
      GoRoute(
        path: 'help',
        builder: (context, state) => const ReadableWidth(child: HelpScreen()),
        routes: [
          GoRoute(
            path: ':topic',
            builder: (context, state) => ReadableWidth(
              child: HelpTopicScreen(title: state.pathParameters['topic']!),
            ),
          ),
        ],
      ),
    ],
  ),
];

/// A page's editor, by two ways in: "edit", full screen above the tabs,
/// as on iPhone; and "edit-here", in the page's own place, for a page
/// beside its list on iPad (see [openEditor]).
List<RouteBase> _editRoutes(
  GlobalKey<NavigatorState> rootKey,
  String kind,
  Widget Function(String id) editor,
) => [
  for (final here in [false, true])
    GoRoute(
      path: here ? editHere : 'edit',
      redirect: (context, state) => _notViewOnly(
        '${_root(state)}/$kind/${state.pathParameters['id']}',
      )(context, state),
      parentNavigatorKey: here ? null : rootKey,
      pageBuilder: (context, state) => MaterialPage(
        fullscreenDialog: true,
        child: ReadableWidth(child: editor(state.pathParameters['id']!)),
      ),
    ),
];

/// Every screen's address. `aurum://app/find?q=Arnica` (VeraLume's "find
/// this remedy" link) arrives as /find and opens the inventory searched.
GoRouter buildRouter() {
  final rootKey = GlobalKey<NavigatorState>();
  _currentRoot = _roots.first;
  _tabKeys = [for (final _ in _roots) GlobalKey<NavigatorState>()];
  return _buildRouter(rootKey);
}

GoRouter _buildRouter(GlobalKey<NavigatorState> rootKey) => GoRouter(
  navigatorKey: rootKey,
  initialLocation: '/inventory',
  redirect: (context, state) {
    final segments = state.uri.pathSegments;
    if (segments.isEmpty || !_details.contains(segments.first)) return null;
    return '$_currentRoot${state.uri}';
  },
  routes: [
    GoRoute(
      path: '/find',
      redirect: (context, state) {
        final query = state.uri.queryParameters['q']?.trim() ?? '';
        return Uri(
          path: '/inventory',
          queryParameters: query.isEmpty ? null : {'q': query},
        ).toString();
      },
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => _TabShell(shell: shell),
      branches: [
        StatefulShellBranch(
          navigatorKey: _tabKeys[0],
          routes: [
            GoRoute(
              path: '/inventory',
              builder: (context, state) => SplitRoot(
                nothing: 'Choose a remedy',
                child: InventoryScreen(
                  initialQuery: state.uri.queryParameters['q'],
                ),
              ),
              routes: _detailRoutes(rootKey),
            ),
          ],
        ),
        StatefulShellBranch(
          navigatorKey: _tabKeys[1],
          routes: [
            GoRoute(
              path: '/places',
              builder: (context, state) => const SplitRoot(
                nothing: 'Choose a location',
                child: PlacesScreen(),
              ),
              routes: [
                ..._detailRoutes(rootKey),
                GoRoute(
                  path: ':id',
                  builder: (context, state) =>
                      LocationScreen(locationId: state.pathParameters['id']!),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          navigatorKey: _tabKeys[2],
          routes: [
            GoRoute(
              path: '/protocols',
              builder: (context, state) => const SplitRoot(
                nothing: 'Choose a protocol',
                child: ProtocolsScreen(),
              ),
              routes: _detailRoutes(rootKey),
            ),
          ],
        ),
        StatefulShellBranch(
          navigatorKey: _tabKeys[3],
          routes: [
            GoRoute(
              path: '/reorder',
              builder: (context, state) => const ReorderScreen(),
              routes: _detailRoutes(rootKey),
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/add',
      redirect: _notViewOnly('/inventory'),
      pageBuilder: (context, state) => MaterialPage(
        fullscreenDialog: true,
        child: ReadableWidth(
          child: ProductFormScreen(
            request: state.extra is AddRequest
                ? state.extra! as AddRequest
                : const AddRequest(),
          ),
        ),
      ),
    ),
    GoRoute(
      path: '/protocols-import',
      redirect: _notViewOnly('/protocols'),
      pageBuilder: (context, state) => MaterialPage(
        fullscreenDialog: true,
        // Protocols someone sent, or read from a file: when only some of
        // a file read cleanly, those, and the others listed to fix.
        child: ReadableWidth(
          child: switch (state.extra) {
            final ProtocolTextRead read => ProtocolImportScreen(
              protocols: read.readable,
              unreadable: read.unreadable,
              flagged: read.flagged.length,
            ),
            final List<Protocol> protocols => ProtocolImportScreen(
              protocols: protocols,
            ),
            _ => const ProtocolImportScreen(protocols: []),
          },
        ),
      ),
    ),
    GoRoute(
      path: '/protocol-new',
      redirect: _notViewOnly('/protocols'),
      pageBuilder: (context, state) => MaterialPage(
        fullscreenDialog: true,
        child: ReadableWidth(
          child: ProtocolEditorScreen(
            initialFor: state.uri.queryParameters['for'],
            copyOf: state.uri.queryParameters['copy'],
          ),
        ),
      ),
    ),
    GoRoute(
      path: '/guide-new',
      redirect: _notViewOnly('/protocols'),
      pageBuilder: (context, state) => MaterialPage(
        fullscreenDialog: true,
        child: ReadableWidth(
          child: GuideEditorScreen(
            newTitle: state.uri.queryParameters['title'],
            copyOf: state.uri.queryParameters['copy'],
          ),
        ),
      ),
    ),
  ],
);

/// Keeps a View-only member (see [viewOnlyProvider]) off a screen that
/// changes the inventory, as a link could still lead there.
GoRouterRedirect _notViewOnly(String instead) =>
    (context, state) =>
        ProviderScope.containerOf(context, listen: false).read(viewOnlyProvider)
        ? instead
        : null;

/// The tabs whose list stays beside its pages on iPad: Inventory,
/// Locations and Protocols. Every page in them opens beside it, but
/// Settings, which is full width.
const _splitBranches = [0, 1, 2];

class _TabShell extends ConsumerStatefulWidget {
  const _TabShell({required this.shell});

  final StatefulNavigationShell shell;

  @override
  ConsumerState<_TabShell> createState() => _TabShellState();
}

class _TabShellState extends ConsumerState<_TabShell> {
  /// Whether the sidebar shows: open beside the rest when wide (the user
  /// may fold it), over it when not, until a tab is chosen.
  bool? _sidebar;

  /// Inventory's, Locations' and Protocols' lists, wide: kept while
  /// hidden (To Buy, Settings), as each tab keeps its own on iPhone.
  final _listKeys = [for (final _ in _splitBranches) GlobalKey()];
  int _shownList = 0;

  StatefulNavigationShell get shell => widget.shell;

  /// The tab showing, tapped again, as in iOS: back to its first screen,
  /// or, there already, back to the top of it.
  void _go(int branch) {
    if (branch == shell.currentIndex) {
      final navigator = _tabKeys[branch].currentState;
      if (navigator != null && !navigator.canPop()) {
        // Wide, the tab's list is beside its pages, not in them.
        final i = _splitBranches.indexOf(branch);
        final list = i < 0 ? null : _listKeys[i].currentContext;
        _scrollToTop(list ?? navigator.context);
        return;
      }
    }
    shell.goBranch(branch, initialLocation: branch == shell.currentIndex);
  }

  @override
  Widget build(BuildContext context) {
    final toBuy =
        (ref.watch(productsProvider).value ?? const <Product>[])
            .where((p) => p.reorder == ReorderState.needed)
            .length +
        (ref.watch(toBuyItemsProvider).value?.length ?? 0);
    // Branches: 0 Inventory, 1 Locations, 2 Protocols, 3 To Buy. Protocols
    // shows only when turned on in Settings.
    final protocolsOn = ref.watch(protocolsOnProvider).value ?? false;
    final shown = [0, 1, if (protocolsOn) 2, 3];
    _currentRoot = _roots[shell.currentIndex];
    final width = MediaQuery.sizeOf(context).width;
    // An editor open in a page's place: the tabs wait until it is saved
    // or cancelled, as under a full-screen editor, so no tap drops it.
    final editing = GoRouter.of(context).state.uri.path.endsWith('/$editHere');
    if (width >= splitWidth) {
      return _wide(
        context,
        shown: shown,
        toBuy: toBuy,
        docked: width >= sidebarWidth,
        editing: editing,
      );
    }
    SplitList.active = null;
    final colors = context.pasColors;
    final selected = shown.indexOf(shell.currentIndex);
    final destinations = {
      0: const NavigationDestination(
        key: ValueKey('tab-inventory'),
        icon: Icon(Icons.inventory_2_outlined),
        selectedIcon: Icon(Icons.inventory_2),
        label: 'Inventory',
      ),
      1: const NavigationDestination(
        key: ValueKey('tab-places'),
        icon: Icon(Icons.place_outlined),
        selectedIcon: Icon(Icons.place),
        label: 'Locations',
      ),
      2: const NavigationDestination(
        key: ValueKey('tab-protocols'),
        icon: Icon(Icons.menu_book_outlined),
        selectedIcon: Icon(Icons.menu_book),
        label: 'Protocols',
      ),
      3: NavigationDestination(
        key: const ValueKey('tab-reorder'),
        icon: Badge(
          isLabelVisible: toBuy > 0,
          label: Text('$toBuy'),
          child: const Icon(Icons.shopping_basket_outlined),
        ),
        selectedIcon: Badge(
          isLabelVisible: toBuy > 0,
          label: Text('$toBuy'),
          child: const Icon(Icons.shopping_basket),
        ),
        label: 'To Buy',
      ),
    };
    return Scaffold(
      // Messages ("Saved", "Deleted · Undo") are drawn by this outer
      // scaffold, just above the tab bar: no tab has a floating button
      // for them to make room for (+ is in each top bar).
      body: shell,
      // iOS's tab bar: a hairline above, labels always shown, and the
      // selected tab in the gold tint with no pill behind it.
      bottomNavigationBar: editing
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: colors.divider, width: 0.5),
                ),
              ),
              child: NavigationBarTheme(
                data: NavigationBarThemeData(
                  height: 60,
                  labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                  iconTheme: WidgetStateProperty.resolveWith(
                    (states) => IconThemeData(
                      size: 26,
                      color: states.contains(WidgetState.selected)
                          ? colors.primaryAction
                          : colors.conclusionText,
                    ),
                  ),
                  labelTextStyle: WidgetStateProperty.resolveWith(
                    (states) => PasTypography.caption.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: states.contains(WidgetState.selected)
                          ? colors.primaryAction
                          : colors.conclusionText,
                    ),
                  ),
                ),
                child: NavigationBar(
                  // A tab that was turned off while open shows Inventory
                  // selected.
                  selectedIndex: selected < 0 ? 0 : selected,
                  backgroundColor: colors.elevatedSurface,
                  indicatorColor: Colors.transparent,
                  elevation: 0,
                  onDestinationSelected: (index) => _go(shown[index]),
                  destinations: [
                    for (final branch in shown) destinations[branch]!,
                  ],
                ),
              ),
            ),
    );
  }

  /// [child], dimmed and not tappable while an editor is open.
  Widget _waiting(bool editing, Widget child) => IgnorePointer(
    ignoring: editing,
    child: AnimatedOpacity(
      opacity: editing ? 0.4 : 1,
      duration: const Duration(milliseconds: 200),
      child: child,
    ),
  );

  /// iPad: the sidebar in place of the tab bar; Inventory's and Protocols'
  /// list beside the page chosen in it.
  Widget _wide(
    BuildContext context, {
    required List<int> shown,
    required int toBuy,
    required bool docked,
    required bool editing,
  }) {
    final colors = context.pasColors;
    final branch = shell.currentIndex;
    final root = _roots[branch];
    // The page on top, pushed or gone to: "/inventory/remedy/Arnica".
    final top = GoRouter.of(context).state.uri;
    final showing = top.path;
    final segments = Uri.parse(showing).pathSegments;
    final split =
        _splitBranches.contains(branch) &&
        (segments.length < 2 || segments[1] != 'settings');
    final open = _sidebar ?? docked;
    SplitList.active = split ? root : null;
    if (_splitBranches.contains(branch)) {
      _shownList = _splitBranches.indexOf(branch);
    }
    final beside = docked && open;
    final query = top.queryParameters['q'];

    final sidebar = _waiting(
      editing,
      _Sidebar(
        shown: shown,
        selected: showing.contains('/settings') ? -1 : branch,
        toBuy: toBuy,
        onTab: (b) {
          if (!docked) setState(() => _sidebar = false);
          _go(b);
        },
        onSettings: () {
          if (!docked) setState(() => _sidebar = false);
          unawaited(GoRouter.of(context).push('/settings'));
        },
        onFold: () => setState(() => _sidebar = false),
      ),
    );
    final pages = SplitPages(
      beside: (navigator) =>
          split && identical(navigator, _tabKeys[branch].currentState),
      child: shell,
    );
    final body = Row(
      children: [
        if (beside) sidebar,
        Visibility(
          visible: split,
          maintainState: true,
          child: Container(
            key: const ValueKey('split-list'),
            width: 360,
            decoration: BoxDecoration(
              border: Border(right: BorderSide(color: colors.divider)),
            ),
            child: _waiting(
              editing,
              SplitList(
                root: root,
                showing: showing,
                child: IndexedStack(
                  // Hidden (To Buy), the last one shown stays.
                  index: _splitBranches.contains(branch)
                      ? _splitBranches.indexOf(branch)
                      : _shownList,
                  children: [
                    for (final (i, list) in [
                      InventoryScreen(initialQuery: query),
                      const PlacesScreen(),
                      const ProtocolsScreen(),
                    ].indexed)
                      KeyedSubtree(key: _listKeys[i], child: list),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(child: pages),
      ],
    );
    return SidebarControl(
      folded: !open,
      show: () => setState(() => _sidebar = true),
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(child: body),
            // Narrower, the sidebar comes over the rest, which dims.
            if (!docked && open) ...[
              Positioned.fill(
                child: GestureDetector(
                  key: const ValueKey('sidebar-scrim'),
                  onTap: () => setState(() => _sidebar = false),
                  child: ColoredBox(color: Colors.black.withValues(alpha: 0.2)),
                ),
              ),
              Positioned(top: 0, bottom: 0, left: 0, child: sidebar),
            ],
          ],
        ),
      ),
    );
  }
}

/// iPad's sidebar: the tabs, with the tab bar's icons in gold, and
/// Settings under them, as Notes and Files have.
class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.shown,
    required this.selected,
    required this.toBuy,
    required this.onTab,
    required this.onSettings,
    required this.onFold,
  });

  final List<int> shown;
  final int selected;
  final int toBuy;
  final ValueChanged<int> onTab;
  final VoidCallback onSettings;
  final VoidCallback onFold;

  static const _tabs = {
    0: ('tab-inventory', Icons.inventory_2_outlined, 'Inventory'),
    1: ('tab-places', Icons.place_outlined, 'Locations'),
    2: ('tab-protocols', Icons.menu_book_outlined, 'Protocols'),
    3: ('tab-reorder', Icons.shopping_basket_outlined, 'To Buy'),
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    Widget item({
      required String key,
      required IconData icon,
      required String label,
      required bool on,
      required VoidCallback onTap,
      int count = 0,
    }) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
      child: Material(
        color: on
            ? colors.primaryAction.withValues(alpha: 0.16)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: ValueKey(key),
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Semantics(
            selected: on,
            button: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(
                children: [
                  Icon(icon, size: 22, color: colors.primaryAction),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      label,
                      style: PasTypography.bodyLarge.copyWith(
                        color: colors.evidenceText,
                        fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (count > 0)
                    Text(
                      '$count',
                      style: PasTypography.bodySmall.copyWith(
                        color: colors.conclusionText,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return Container(
      key: const ValueKey('sidebar'),
      width: 260,
      decoration: BoxDecoration(
        color: colors.secondarySurface,
        border: Border(right: BorderSide(color: colors.divider)),
      ),
      child: SafeArea(
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              child: IconButton(
                key: const ValueKey('sidebar-hide'),
                tooltip: 'Hide sidebar',
                icon: Icon(
                  Icons.view_sidebar_outlined,
                  color: colors.primaryAction,
                ),
                onPressed: onFold,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 16),
              child: Text(
                'Aurum',
                style: PasTypography.title.copyWith(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: colors.evidenceText,
                ),
              ),
            ),
            for (final b in shown)
              item(
                key: _tabs[b]!.$1,
                icon: _tabs[b]!.$2,
                label: _tabs[b]!.$3,
                on: b == selected,
                count: b == 3 ? toBuy : 0,
                onTap: () => onTab(b),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Divider(height: 1, color: colors.divider),
            ),
            item(
              key: 'sidebar-settings',
              icon: Icons.settings_outlined,
              label: 'Settings',
              on: selected == -1,
              onTap: onSettings,
            ),
          ],
        ),
      ),
    );
  }
}

/// Scrolls every list on the screen under [context] up and down back to
/// its top; at once when the user has asked for less motion.
void _scrollToTop(BuildContext context) {
  final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  void visit(Element element) {
    if (element is StatefulElement && element.state is ScrollableState) {
      final position = (element.state as ScrollableState).position;
      if (position.axis == Axis.vertical &&
          position.pixels > position.minScrollExtent) {
        if (still) {
          position.jumpTo(position.minScrollExtent);
        } else {
          unawaited(
            position.animateTo(
              position.minScrollExtent,
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
            ),
          );
        }
      }
    }
    element.visitChildren(visit);
  }

  context.visitChildElements(visit);
}
