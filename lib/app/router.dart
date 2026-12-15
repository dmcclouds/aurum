import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../domain/product.dart';
import '../features/help/help_screen.dart';
import '../features/inventory/inventory_screen.dart';
import '../features/inventory/remedy_screen.dart';
import '../features/places/places_screen.dart';
import '../features/product/product_detail_screen.dart';
import '../features/product/product_form_screen.dart';
import '../features/reorder/reorder_screen.dart';
import '../features/settings/import_export.dart';
import '../features/settings/settings_screen.dart';
import 'providers.dart';

/// Every screen's address. `aurum://app/find?q=Arnica` (VeraLume's "find
/// this remedy" link) arrives as /find and opens the inventory searched.
GoRouter buildRouter() => GoRouter(
  initialLocation: '/inventory',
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
          routes: [
            GoRoute(
              path: '/inventory',
              builder: (context, state) =>
                  InventoryScreen(initialQuery: state.uri.queryParameters['q']),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/places',
              builder: (context, state) => const PlacesScreen(),
              routes: [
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
          routes: [
            GoRoute(
              path: '/reorder',
              builder: (context, state) => const ReorderScreen(),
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
      path: '/remedy/:name',
      builder: (context, state) =>
          RemedyScreen(name: state.pathParameters['name']!),
    ),
    GoRoute(
      path: '/product/:id',
      builder: (context, state) =>
          ProductDetailScreen(productId: state.pathParameters['id']!),
      routes: [
        GoRoute(
          path: 'edit',
          redirect: (context, state) => _notViewOnly(
            '/product/${state.pathParameters['id']}',
          )(context, state),
          pageBuilder: (context, state) => MaterialPage(
            fullscreenDialog: true,
            child: ProductFormScreen(productId: state.pathParameters['id']),
          ),
        ),
      ],
    ),
    GoRoute(
      path: '/settings',
      builder: (context, state) => const SettingsScreen(),
      routes: [
        GoRoute(
          path: 'import',
          redirect: _notViewOnly('/settings'),
          builder: (context, state) => const ImportScreen(),
        ),
        GoRoute(path: 'help', builder: (context, state) => const HelpScreen()),
      ],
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
    final toBuy = (ref.watch(productsProvider).value ?? const <Product>[])
        .where((p) => p.reorder == ReorderState.needed)
        .length;
    final colors = context.pasColors;
    return Scaffold(
      body: shell,
      // Messages ("Saved", "Deleted · Undo") are drawn by this outer
      // scaffold, which cannot see the + button each tab's own scaffold
      // shows, so they covered it. An empty space of the same size here
      // makes a message float above the button instead of over it.
      floatingActionButton: shell.currentIndex == 2 ? null : const _FabSpace(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        backgroundColor: colors.elevatedSurface,
        indicatorColor: colors.systemTint,
        onDestinationSelected: (index) =>
            shell.goBranch(index, initialLocation: index == shell.currentIndex),
        destinations: [
          const NavigationDestination(
            key: ValueKey('tab-inventory'),
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: 'Inventory',
          ),
          const NavigationDestination(
            key: ValueKey('tab-places'),
            icon: Icon(Icons.place_outlined),
            selectedIcon: Icon(Icons.place),
            label: 'Locations',
          ),
          NavigationDestination(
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
            label: 'Reorder',
          ),
        ],
      ),
    );
  }
}

/// Takes up the + button's place without drawing or catching taps.
class _FabSpace extends StatelessWidget {
  const _FabSpace();

  @override
  Widget build(BuildContext context) => const IgnorePointer(
    child: ExcludeSemantics(child: SizedBox.square(dimension: 56)),
  );
}
