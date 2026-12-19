import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../app/providers.dart';
import '../../domain/product.dart';
import '../../domain/protocol.dart';
import '../common/widgets.dart';
import '../protocols/line_editor.dart';

/// Puts any remedy on To Buy, kept or not: the same remedy field and
/// potency chips as a protocol's. Shows whether it was added.
Future<void> addRemedyToBuy(BuildContext context, WidgetRef ref) async {
  final remedy = await Navigator.of(context, rootNavigator: true)
      .push<StepRemedy>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (context) => const _AddToBuyScreen(),
        ),
      );
  if (remedy == null) return;
  final added = await ref
      .read(inventoryServiceProvider)
      .putOnToBuy(remedy.name ?? remedy.writtenName, remedy.potency);
  if (context.mounted) {
    showMessage(context, added ? 'Added to To Buy' : 'Already on To Buy');
  }
}

class _AddToBuyScreen extends ConsumerStatefulWidget {
  const _AddToBuyScreen();

  @override
  ConsumerState<_AddToBuyScreen> createState() => _AddToBuyScreenState();
}

class _AddToBuyScreenState extends ConsumerState<_AddToBuyScreen> {
  final _entry = TextEditingController();

  @override
  void dispose() {
    _entry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    return Scaffold(
      backgroundColor: colors.pageGround,
      appBar: AppBar(
        title: const Text('Add to To Buy'),
        leading: TextButton(
          key: const ValueKey('add-to-buy-cancel'),
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        leadingWidth: 88,
      ),
      body: ListView(
        padding: const EdgeInsets.all(PasSpacing.page),
        children: [
          RemedyAdder(
            key: const ValueKey('add-to-buy-remedy'),
            id: 'to-buy',
            controller: _entry,
            products: products,
            label: 'Remedy',
            autofocus: true,
            onAdd: (remedy) => Navigator.pop(context, remedy),
          ),
        ],
      ),
    );
  }
}
