import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../application/sharing.dart';
import '../../application/sync_engine.dart';
import '../common/widgets.dart';

enum _Join { join, joinAndAdd }

/// Asks whether to show the shared inventory [share] on this iPhone, after
/// the user opened an invitation to it. Their own inventory stays in their
/// iCloud and comes back if they leave.
Future<void> askToJoin(
  BuildContext context,
  WidgetRef ref,
  AcceptedShare share,
) async {
  final services = ref.read(appServicesProvider);
  final current = await services.sync.membership();
  if (!context.mounted) return;
  if (current != null) {
    final whose = current.ownerDisplayName == null
        ? 'the shared inventory'
        : "${current.ownerDisplayName}'s inventory";
    showMessage(context, 'To join another, leave $whose first, in Settings.');
    return;
  }

  final owner = share.ownerDisplayName;
  final whose = owner == null ? 'this shared inventory' : "$owner's inventory";
  final viewOnly = share.permission == SharePermission.readOnly;
  final count = await services.repository.productCount();
  if (!context.mounted) return;

  final choice = await showDialog<_Join>(
    context: context,
    builder: (context) => AlertDialog.adaptive(
      key: const ValueKey('join-shared'),
      title: Text('Join $whose?'),
      content: Text(
        [
          'This iPhone will show ${owner == null ? 'it' : "$owner's"} '
              'instead of yours. Yours stays in iCloud and comes back if you '
              'leave.',
          if (viewOnly) 'You can view it but not change it.',
        ].join(' '),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        if (count > 0 && !viewOnly)
          TextButton(
            key: const ValueKey('join-and-add'),
            onPressed: () => Navigator.pop(context, _Join.joinAndAdd),
            child: Text(
              count == 1
                  ? 'Join and add my product'
                  : 'Join and add my $count products',
            ),
          ),
        TextButton(
          key: const ValueKey('join'),
          onPressed: () => Navigator.pop(context, _Join.join),
          child: const Text('Join'),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return;

  showMessage(context, 'Joining…');
  try {
    await services.sync.join(share, bringMine: choice == _Join.joinAndAdd);
    if (context.mounted) showMessage(context, 'Joined $whose');
  } on JoinRefused catch (refused) {
    if (context.mounted) showMessage(context, refused.message);
  } on Object {
    if (context.mounted) showMessage(context, "Couldn't join. Try again.");
  }
}
