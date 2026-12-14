import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/services.dart';
import '../../domain/barcode_entry.dart';
import '../../domain/label_reader.dart';
import '../../domain/product_draft.dart';
import '../../domain/remedy_catalog.dart';
import '../common/widgets.dart';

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
Future<String?> scanBarcode(BuildContext context) =>
    Navigator.of(context).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const ScanScreen(),
      ),
    );

/// Takes a photo of a label and reads it on the device. Returns null when
/// the user cancels or no text could be read.
Future<ProductDraft?> readLabelPhoto(
  BuildContext context,
  AppServices services, {
  List<String> ownNames = const [],
  List<String> ownMakers = const [],
}) async {
  final XFile? photo;
  try {
    photo = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 2400,
      imageQuality: 90,
    );
  } on Object {
    if (context.mounted) {
      showMessage(context, 'The camera could not be opened.');
    }
    return null;
  }
  if (photo == null) return null;
  final text = await services.textRecognizer.recognize(photo.path);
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
      body: Stack(
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(PasSpacing.page),
                child: Text(
                  'The camera is not available. Allow camera access for Aurum '
                  'in Settings, or type the number instead.',
                  textAlign: TextAlign.center,
                  style: PasTypography.bodyStandard.copyWith(
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
          Center(
            child: Container(
              width: 280,
              height: 150,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white70, width: 2),
                borderRadius: PasRadius.largeRadius,
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: PasSpacing.section,
            child: SafeArea(
              child: Center(
                child: TextButton(
                  onPressed: _typeIt,
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  child: const Text('Type the number instead'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
