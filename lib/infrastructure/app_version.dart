import 'package:package_info_plus/package_info_plus.dart';

/// The installed version and build, as the App Store shows them:
/// "1.0.0 (42)".
Future<String> installedVersion() async {
  final info = await PackageInfo.fromPlatform();
  return info.buildNumber.isEmpty
      ? info.version
      : '${info.version} (${info.buildNumber})';
}
