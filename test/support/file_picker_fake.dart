import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Hands the import screen a file, as the iOS picker would.
final class FakeFile extends PlatformFile {
  FakeFile(this.name, String text)
    : _bytes = Uint8List.fromList(utf8.encode(text));

  FakeFile.bytes(this.name, List<int> bytes)
    : _bytes = Uint8List.fromList(bytes);

  @override
  final String name;
  final Uint8List _bytes;

  @override
  Uri get uri => Uri.file('/tmp/$name');
  @override
  Never get xFile => throw UnimplementedError();
  @override
  int lengthSync() => _bytes.length;
  @override
  Future<int> length() async => _bytes.length;
  @override
  Future<Uint8List> readAsBytes() async => _bytes;
  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(_bytes);
}

class FakePicker extends FilePickerPlatform {
  FakePicker(this.file);

  final PlatformFile file;

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => [file];
}
