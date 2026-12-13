import 'dart:convert';
import 'dart:io';

import 'package:path_provider_foundation/path_provider_foundation.dart';

import '../domain/inventory_summary.dart';

/// The App Group Aurum shares with VeraLume. Must match both apps'
/// entitlements.
const appGroupId = 'group.com.xaleth.aurum';

/// Writes the inventory summary where VeraLume can read it.
abstract interface class SummaryWriter {
  Future<void> write(Map<String, Object?> summary);
}

class AppGroupSummaryWriter implements SummaryWriter {
  @override
  Future<void> write(Map<String, Object?> summary) async {
    if (!Platform.isIOS) return;
    final directory = await PathProviderFoundation().getContainerPath(
      appGroupIdentifier: appGroupId,
    );
    // Null until the App Group is provisioned; nothing to do until then.
    if (directory == null) return;
    final file = File('$directory/$inventorySummaryFileName');
    final temp = File('${file.path}.tmp');
    // Written whole then renamed, so VeraLume never reads half a file.
    await temp.writeAsString(jsonEncode(summary), flush: true);
    await temp.rename(file.path);
  }
}
