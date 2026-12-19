import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../domain/product.dart';
import '../domain/protocol.dart';
import '../domain/protocol_text.dart';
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
      GoRoute(
        path: 'edit',
        redirect: (context, state) => _notViewOnly(
          '${_root(state)}/protocol/${state.pathParameters['id']}',
        )(context, state),
        parentNavigatorKey: rootKey,
        pageBuilder: (context, state) => MaterialPage(
          fullscreenDialog: true,
          child: ProtocolEditorScreen(protocolId: state.pathParameters['id']),
        ),
      ),
    ],
  ),
  GoRoute(
    path: 'guide/:id',
    builder: (context, state) =>
        GuideRunScreen(guideId: state.pathParameters['id']!),
    routes: [
      GoRoute(
        path: 'edit',
        redirect: (context, state) => _notViewOnly(
          '${_root(state)}/guide/${state.pathParameters['id']}',
        )(context, state),
        parentNavigatorKey: rootKey,
        pageBuilder: (context, state) => MaterialPage(
          fullscreenDialog: true,
          child: GuideEditorScreen(guideId: state.pathParameters['id']),
        ),
      ),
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
      GoRoute(
        path: 'edit',
        redirect: (context, state) => _notViewOnly(
          '${_root(state)}/product/${state.pathParameters['id']}',
        )(context, state),
        parentNavigatorKey: rootKey,
        pageBuilder: (context, state) => MaterialPage(
          fullscreenDialog: true,
          child: ProductFormScreen(productId: state.pathParameters['id']),
        ),
      ),
    ],
  ),
  GoRoute(
    path: 'settings',
    builder: (context, state) => const SettingsScreen(),
    routes: [
      GoRoute(
        path: 'import',
        redirect: (context, state) =>
            _notViewOnly('${_root(state)}/settings')(context, state),
        builder: (context, state) => const ImportScreen(),
      ),
      GoRoute(
        path: 'backup-export',
        builder: (context, state) => const BackupExportScreen(),
      ),
      GoRoute(
        path: 'help',
        builder: (context, state) => const HelpScreen(),
        routes: [
          GoRoute(
            path: ':topic',
            builder: (context, state) =>
                HelpTopicScreen(title: state.pathParameters['topic']!),
          ),
        ],
      ),
    ],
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
              builder: (context, state) =>
                  InventoryScreen(initialQuery: state.uri.queryParameters['q']),
              routes: _detailRoutes(rootKey),
            ),
          ],
        ),
        StatefulShellBranch(
          navigatorKey: _tabKeys[1],
          routes: [
            GoRoute(
              path: '/places',
              builder: (context, state) => const PlacesScreen(),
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
              builder: (context, state) => const ProtocolsScreen(),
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
        child: ProductFormScreen(
          request: state.extra is AddRequest
              ? state.extra! as AddRequest
              : const AddRequest(),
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
        child: switch (state.extra) {
          final ProtocolTextRead read => ProtocolImportScreen(
            protocols: read.readable,
            unreadable: read.unreadable,
          ),
          final List<Protocol> protocols => ProtocolImportScreen(
            protocols: protocols,
          ),
          _ => const ProtocolImportScreen(protocols: []),
        },
      ),
    ),
    GoRoute(
      path: '/protocol-new',
      redirect: _notViewOnly('/protocols'),
      pageBuilder: (context, state) => MaterialPage(
        fullscreenDialog: true,
        child: ProtocolEditorScreen(
          initialFor: state.uri.queryParameters['for'],
          copyOf: state.uri.queryParameters['copy'],
        ),
      ),
    ),
    GoRoute(
      path: '/guide-new',
      redirect: _notViewOnly('/protocols'),
      pageBuilder: (context, state) => MaterialPage(
        fullscreenDialog: true,
        child: GuideEditorScreen(
          newTitle: state.uri.queryParameters['title'],
          copyOf: state.uri.queryParameters['copy'],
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

class _TabShell extends ConsumerWidget {
  const _TabShell({required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final toBuy =
        (ref.watch(productsProvider).value ?? const <Product>[])
            .where((p) => p.reorder == ReorderState.needed)
            .length +
        (ref.watch(toBuyItemsProvider).value?.length ?? 0);
    final colors = context.pasColors;
    // Branches: 0 Inventory, 1 Locations, 2 Protocols, 3 To Buy. Protocols
    // shows only when turned on in Settings.
    final protocolsOn = ref.watch(protocolsOnProvider).value ?? false;
    final shown = [0, 1, if (protocolsOn) 2, 3];
    final selected = shown.indexOf(shell.currentIndex);
    _currentRoot = _roots[shell.currentIndex];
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
      body: shell,
      // Messages ("Saved", "Deleted · Undo") are drawn by this outer
      // scaffold, which cannot see the + button each tab's own scaffold
      // shows, so they covered it. An empty space of the same size here
      // makes a message float above the button instead of over it.
      floatingActionButton: shell.currentIndex >= 2 ? null : const _FabSpace(),
      // iOS's tab bar: a hairline above, labels always shown, and the
      // selected tab in the gold tint with no pill behind it.
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colors.divider, width: 0.5)),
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
          child: _bar(colors, selected, shown, destinations),
        ),
      ),
    );
  }

  Widget _bar(
    PasColorTokens colors,
    int selected,
    List<int> shown,
    Map<int, NavigationDestination> destinations,
  ) => NavigationBar(
    // A tab that was turned off while open shows Inventory selected.
    selectedIndex: selected < 0 ? 0 : selected,
    backgroundColor: colors.elevatedSurface,
    indicatorColor: Colors.transparent,
    elevation: 0,
    onDestinationSelected: (index) {
      final branch = shown[index];
      // The tab showing, tapped again, as in iOS: back to its first
      // screen, or, there already, back to the top of it.
      if (branch == shell.currentIndex) {
        final navigator = _tabKeys[branch].currentState;
        if (navigator != null && !navigator.canPop()) {
          _scrollToTop(navigator.context);
          return;
        }
      }
      shell.goBranch(branch, initialLocation: branch == shell.currentIndex);
    },
    destinations: [for (final branch in shown) destinations[branch]!],
  );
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

/// Takes up the + button's place without drawing or catching taps.
class _FabSpace extends StatelessWidget {
  const _FabSpace();

  @override
  Widget build(BuildContext context) => const IgnorePointer(
    child: ExcludeSemantics(child: SizedBox.square(dimension: 56)),
  );
}
