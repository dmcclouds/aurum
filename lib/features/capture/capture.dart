import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/services.dart';
import '../../domain/barcode_entry.dart';
import '../../domain/label_reader.dart';
import '../../domain/product_draft.dart';
import '../../domain/remedy_catalog.dart';
import '../common/widgets.dart';
import 'camera_frame.dart';

/// What a scanned barcode turned out to be.
sealed class BarcodeMatch {
  const BarcodeMatch(this.code);
  final String code;
}

/// Saved before in this household: exact.
class LearnedMatch extends BarcodeMatch {
  const LearnedMatch(super.code, this.entry);
  final BarcodeEntry entry;
}

/// Found in the FDA directory: a good start, to be checked.
class DirectoryMatch extends BarcodeMatch {
  const DirectoryMatch(super.code, this.draft);
  final ProductDraft draft;
}

class NoMatch extends BarcodeMatch {
  const NoMatch(super.code);
}

/// Household list first (instant, offline, and the user's own word), then
/// the FDA directory.
Future<BarcodeMatch> lookUpBarcode(AppServices services, String rawCode) async {
  final code = normalizeBarcode(rawCode);
  final learned = await services.repository.barcode(code);
  if (learned != null) return LearnedMatch(code, learned);
  final found = await services.openFda.lookUp(code);
  if (found != null) return DirectoryMatch(code, found);
  return NoMatch(code);
}

/// Opens the camera to scan a barcode. Returns the code, or null.
Future<String?> scanBarcode(BuildContext context, WidgetRef ref) =>
    ref.read(barcodeScannerProvider)(context);

/// The camera scanner; tests replace it, since there is no camera there.
final barcodeScannerProvider = Provider<Future<String?> Function(BuildContext)>(
  (ref) => _openScanner,
);

Future<String?> _openScanner(BuildContext context) =>
    Navigator.of(context).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const ScanScreen(),
      ),
    );

/// Takes a photo of a label, in a frame the user lines the label up in,
/// and reads the text inside the frame on the device. Returns null when the
/// user cancels or no text could be read.
Future<ProductDraft?> readLabelPhoto(
  BuildContext context,
  AppServices services, {
  List<String> ownNames = const [],
  List<String> ownMakers = const [],
}) async {
  final shot = await Navigator.of(context).push<LabelShot>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => const LabelCameraScreen(),
    ),
  );
  if (shot == null) return null;
  final text = await services.textRecognizer.recognize(
    shot.path,
    region: shot.region,
  );
  if (text == null) {
    if (context.mounted) {
      showMessage(context, 'No text found. Move closer, in good light.');
    }
    return null;
  }
  final draft = readLabel(
    text,
    makers: {...ownMakers, ...knownMakers},
    ownedNames: ownNames,
  );
  if (draft.nameChoices.isEmpty || !context.mounted) return draft;
  return chooseRemedyName(context, draft);
}

/// A label photo and the part of it to read: the frame, as fractions of the
/// photo from its top left. Null [region] reads the whole photo (one chosen
/// from Photos, which was not framed).
class LabelShot {
  const LabelShot(this.path, this.region);
  final String path;
  final Rect? region;
}

/// The label camera: the preview with a frame to line the label up in.
class LabelCameraScreen extends StatefulWidget {
  const LabelCameraScreen({super.key});

  @override
  State<LabelCameraScreen> createState() => _LabelCameraScreenState();
}

class _LabelCameraScreenState extends State<LabelCameraScreen> {
  CameraController? _controller;
  bool _failed = false;
  bool _torch = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final cameras = await availableCameras();
      final back = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        back,
        ResolutionPreset.veryHigh,
        enableAudio: false,
      );
      await controller.initialize();
      await controller.lockCaptureOrientation(DeviceOrientation.portraitUp);
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _toggleTorch() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      await controller.setFlashMode(_torch ? FlashMode.off : FlashMode.torch);
      setState(() => _torch = !_torch);
    } on Object {
      // No torch on this device; nothing to do.
    }
  }

  Future<void> _take(Size view) async {
    final controller = _controller;
    if (controller == null || _busy) return;
    setState(() => _busy = true);
    try {
      final photo = await controller.takePicture();
      if (!mounted) return;
      Navigator.pop(
        context,
        LabelShot(
          photo.path,
          regionInPhoto(
            view,
            frameRect(view, forLabel: true),
            _portraitAspect(controller),
          ),
        ),
      );
    } on Object {
      if (mounted) {
        setState(() => _busy = false);
        showMessage(context, 'Photo failed. Try again.');
      }
    }
  }

  Future<void> _fromPhotos() async {
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2400,
      );
      if (photo != null && mounted) {
        Navigator.pop(context, LabelShot(photo.path, null));
      }
    } on Object {
      if (mounted) showMessage(context, "Can't open Photos.");
    }
  }

  /// The preview's width over height as held upright. The camera reports
  /// its size sideways (landscape), so the portrait aspect is its inverse.
  static double _portraitAspect(CameraController controller) {
    final size = controller.value.previewSize;
    if (size == null || size.width == 0 || size.height == 0) return 9 / 16;
    final aspect = size.width / size.height;
    return aspect > 1 ? 1 / aspect : aspect;
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Read label'),
        actions: [
          if (controller != null)
            IconButton(
              tooltip: 'Light',
              icon: Icon(
                _torch
                    ? Icons.flashlight_off_outlined
                    : Icons.flashlight_on_outlined,
              ),
              onPressed: _toggleTorch,
            ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final view = constraints.biggest;
          final frame = frameRect(view, forLabel: true);
          return Stack(
            children: [
              if (controller != null)
                Positioned.fill(
                  child: ClipRect(
                    child: FittedBox(
                      fit: BoxFit.cover,
                      child: SizedBox(
                        width: 1000 * _portraitAspect(controller),
                        height: 1000,
                        child: CameraPreview(controller),
                      ),
                    ),
                  ),
                ),
              if (_failed)
                const _CameraUnavailable(
                  'No camera access. Allow it in Settings, or choose a '
                  'photo.',
                )
              else
                CameraFrame(
                  frame: frame,
                  hint: 'Fit the remedy name in the frame.',
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: PasSpacing.section,
                child: SafeArea(
                  child: Row(
                    children: [
                      Expanded(
                        child: Center(
                          child: TextButton(
                            key: const ValueKey('label-from-photos'),
                            onPressed: _fromPhotos,
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.white,
                            ),
                            child: const Text('Photos'),
                          ),
                        ),
                      ),
                      _ShutterButton(
                        onPressed: controller == null || _busy
                            ? null
                            : () => _take(view),
                      ),
                      const Expanded(child: SizedBox()),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ShutterButton extends StatelessWidget {
  const _ShutterButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      label: 'Take photo',
      child: GestureDetector(
        key: const ValueKey('shutter'),
        onTap: onPressed,
        child: Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 4),
          ),
          padding: const EdgeInsets.all(5),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: enabled ? Colors.white : Colors.white38,
            ),
          ),
        ),
      ),
    );
  }
}

class _CameraUnavailable extends StatelessWidget {
  const _CameraUnavailable(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(PasSpacing.page),
      child: Text(
        message,
        key: const ValueKey('camera-unavailable'),
        textAlign: TextAlign.center,
        style: PasTypography.bodyStandard.copyWith(color: Colors.white),
      ),
    ),
  );
}

/// When a label could mean several remedies, asks which one. Offers what
/// was read, best first, and "Other" for a name the reader missed.
/// Dismissing leaves the name blank to type.
Future<ProductDraft> chooseRemedyName(
  BuildContext context,
  ProductDraft draft,
) async {
  final read = draft.nameRead;
  final chosen = await showPasModalSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (context) =>
        _RemedyChoiceSheet(read: read, choices: draft.nameChoices),
  );
  return draft.copyWith(name: chosen ?? '', nameChoices: const []);
}

class _RemedyChoiceSheet extends StatelessWidget {
  const _RemedyChoiceSheet({required this.read, required this.choices});

  final String? read;
  final List<String> choices;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PasSheetHeader(
              title: 'Which remedy?',
              leadingLabel: 'Skip',
              onLeading: () => Navigator.pop(context),
            ),
            if (read != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  PasSpacing.page,
                  0,
                  PasSpacing.page,
                  PasSpacing.compact,
                ),
                child: Text(
                  'Label reads "$read".',
                  key: const ValueKey('label-read'),
                  style: PasTypography.bodyStandard.copyWith(
                    color: colors.conclusionText,
                  ),
                ),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final name in choices)
                    ListTile(
                      key: ValueKey('choice-$name'),
                      title: Text(name),
                      onTap: () => Navigator.pop(context, name),
                    ),
                  ListTile(
                    key: const ValueKey('choice-other'),
                    leading: const Icon(Icons.edit_outlined),
                    title: const Text('Other'),
                    onTap: () async {
                      final typed = await askText(
                        context,
                        title: 'Remedy',
                        initial: read ?? '',
                        action: 'Use',
                      );
                      if (typed != null && context.mounted) {
                        Navigator.pop(context, typed);
                      }
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _controller = MobileScannerController(
    formats: const [
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.code128,
    ],
  );
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    final value = capture.barcodes
        .map((b) => b.rawValue)
        .nonNulls
        .map(normalizeBarcode)
        .where((code) => code.length >= 6)
        .firstOrNull;
    if (value == null) return;
    _done = true;
    Navigator.pop(context, value);
  }

  Future<void> _typeIt() async {
    final code = await askText(
      context,
      title: 'Barcode number',
      action: 'Look up',
      hint: 'The digits under the barcode',
    );
    if (code != null && mounted) Navigator.pop(context, normalizeBarcode(code));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Scan barcode'),
        actions: [
          IconButton(
            tooltip: 'Light',
            icon: const Icon(Icons.flashlight_on_outlined),
            onPressed: _controller.toggleTorch,
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final frame = frameRect(constraints.biggest, forLabel: false);
          return Stack(
            children: [
              MobileScanner(
                controller: _controller,
                onDetect: _onDetect,
                // Only a barcode inside the frame counts, so a second code on
                // the box or a neighbouring tube is never picked up.
                scanWindow: frame,
                errorBuilder: (context, error) => const _CameraUnavailable(
                  'No camera access. Allow it in Settings, or type the '
                  'number.',
                ),
              ),
              CameraFrame(frame: frame, hint: 'Fit the barcode in the frame.'),
              Positioned(
                left: 0,
                right: 0,
                bottom: PasSpacing.section,
                child: SafeArea(
                  child: Center(
                    child: TextButton(
                      onPressed: _typeIt,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Type the number instead'),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
