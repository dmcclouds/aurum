import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../application/sharing.dart';
import '../domain/protocol_share.dart';
import '../features/common/widgets.dart';
import '../features/guides/guide_widgets.dart';
import '../features/settings/backup_export.dart';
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
  StreamSubscription<void>? _files;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final sync = ref.read(appServicesProvider).sync;
    _sharing = sync.sharingEvents.listen((event) {
      if (event == SharingEvent.accepted) unawaited(_takeInvitation());
    });
    final files = ref.read(appServicesProvider).openedFiles;
    _files = files.opened.listen((_) => unawaited(_takeFiles()));
    // An invitation that launched Aurum was accepted before this listened,
    // and a file that launched it is waiting.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_takeInvitation());
      unawaited(_takeFiles());
    });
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

  /// Opens each Aurum file the user opened: protocols someone sent them,
  /// to look through and choose from, or a backup, to restore.
  Future<void> _takeFiles() async {
    final files = ref.read(appServicesProvider).openedFiles;
    while (true) {
      final file = await files.take();
      if (file == null || !mounted) return;
      if (file.isBackup) {
        final context = _router.routerDelegate.navigatorKey.currentContext;
        if (context == null || !context.mounted) return;
        await restoreBackup(context, ref, file.bytes);
        continue;
      }
      final text = file.text;
      var n = 0;
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final items = decodeShared(
        text,
        newId: () => 'shared-$stamp-${n++}',
        now: ref.read(clockProvider)().toUtc(),
      );
      final context = _router.routerDelegate.navigatorKey.currentContext;
      if (context == null || !context.mounted) return;
      if (items == null || (items.protocols.isEmpty && items.guides.isEmpty)) {
        showMessage(context, 'That file has nothing Aurum can read.');
        continue;
      }
      if (ref.read(viewOnlyProvider)) {
        showMessage(
          context,
          'This inventory is view only, so nothing can be added.',
        );
        continue;
      }
      // A guide comes whole, with the protocols it opens; protocols sent
      // alone go through the import, to tick which to keep.
      if (items.guides.isNotEmpty) {
        await receiveGuides(
          context,
          ref,
          items.guides,
          protocols: items.protocols,
        );
        continue;
      }
      if (items.protocols.isNotEmpty) {
        await _router.push('/protocols-import', extra: items.protocols);
      }
    }
  }

  @override
  void dispose() {
    unawaited(_files?.cancel());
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
    // Tapping anywhere that is not a control puts the keyboard away, as
    // in iOS's own apps. Fields and buttons win the tap, so they still work.
    builder: (context, child) => GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: child,
    ),
  );
}
