import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../application/sharing.dart';
import '../features/common/widgets.dart';
import '../features/settings/join_shared.dart';
import 'providers.dart';
import 'router.dart';
import 'theme.dart';

class AurumApp extends ConsumerStatefulWidget {
  const AurumApp({super.key});

  @override
  ConsumerState<AurumApp> createState() => _AurumAppState();
}

class _AurumAppState extends ConsumerState<AurumApp>
    with WidgetsBindingObserver {
  late final GoRouter _router = buildRouter();
  StreamSubscription<SharingEvent>? _sharing;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final sync = ref.read(appServicesProvider).sync;
    _sharing = sync.sharingEvents.listen((event) {
      if (event == SharingEvent.accepted) unawaited(_takeInvitation());
    });
    // An invitation that launched Aurum was accepted before this listened.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(_takeInvitation()),
    );
  }

  /// Asks whether to join the shared inventory of an invitation the user
  /// just opened, if there is one.
  Future<void> _takeInvitation() async {
    final sync = ref.read(appServicesProvider).sync;
    AcceptedShare? share;
    Object? failure;
    try {
      share = await sync.takeAcceptedShare();
    } on Object catch (error) {
      failure = error;
    }
    final context = _router.routerDelegate.navigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    if (failure != null) {
      showMessage(context, "Couldn't open the invitation. Try again.");
      return;
    }
    if (share != null) await askToJoin(context, ref, share);
  }

  @override
  void dispose() {
    unawaited(_sharing?.cancel());
    WidgetsBinding.instance.removeObserver(this);
    _router.dispose();
    super.dispose();
  }

  /// Coming back to the app pulls what other devices changed meanwhile.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(appServicesProvider).sync.syncNow());
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'Aurum',
    debugShowCheckedModeBanner: false,
    theme: AurumTheme.light,
    darkTheme: AurumTheme.dark,
    themeMode: ref.watch(appearanceProvider).value ?? ThemeMode.system,
    routerConfig: _router,
  );
}
