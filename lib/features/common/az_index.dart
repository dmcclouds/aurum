import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../../domain/inventory_filter.dart';

/// The A–Z index down the right edge of a long list, as in Contacts: on
/// Remedies, Products (A to Z) and Protocols, from [azIndexFrom] entries.

/// Fewer entries than this scroll easily, so show no index.
const azIndexFrom = 30;

/// Room the list keeps on its right for the index.
const azIndexRoom = 14.0;

/// The first letter of each of [names], once each, in order, with #
/// (numbers and symbols) last, as in Contacts; none when there are fewer
/// than [azIndexFrom] of [count].
List<String> azLetters(Iterable<String> names, {required int count}) {
  if (count < azIndexFrom) return [];
  final letters = {for (final name in names) indexLetter(name)}.toList();
  if (letters.remove('#')) letters.add('#');
  return letters;
}

/// Jumps a list to a letter of its index. A list builds only what is
/// near the screen, so it jumps to an estimate first, then settles on the
/// entry once it is built.
class AzJumper {
  AzJumper(this.scroll);

  final ScrollController scroll;
  String? _current;

  /// A tap jumps even to the letter just dragged to.
  void tapped() => _current = null;

  /// Scrolls to [key]'s entry, [fraction] of the way down the list.
  Future<void> jump(
    String letter, {
    required GlobalKey key,
    required double fraction,
    required bool Function() mounted,
  }) async {
    if (letter == _current) return;
    _current = letter;
    unawaited(HapticFeedback.selectionClick());
    for (var attempt = 0; attempt < 4; attempt++) {
      final target = key.currentContext;
      if (target != null && target.mounted) {
        await Scrollable.ensureVisible(target);
        return;
      }
      if (!scroll.hasClients) return;
      final position = scroll.position;
      final whole = position.maxScrollExtent + position.viewportDimension;
      scroll.jumpTo((whole * fraction).clamp(0.0, position.maxScrollExtent));
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted()) return;
    }
  }
}

/// [list] with the index laid over its right edge.
class AzIndexed extends StatelessWidget {
  const AzIndexed({
    required this.list,
    required this.letters,
    required this.onLetter,
    required this.onDrag,
    this.endMark,
    this.endLabel,
    super.key,
  });

  final Widget list;
  final List<String> letters;
  final ValueChanged<String> onLetter;
  final ValueChanged<String> onDrag;

  /// The index's last mark, after the letters, and what it is read as.
  final String? endMark;
  final String? endLabel;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      list,
      Positioned(
        top: 0,
        bottom: PasSpacing.section,
        right: 0,
        child: AzIndex(
          letters: letters,
          onLetter: onLetter,
          onDrag: onDrag,
          endMark: endMark,
          endLabel: endLabel,
        ),
      ),
    ],
  );
}

/// The letters down the right edge: tap one, or drag along them.
class AzIndex extends StatelessWidget {
  const AzIndex({
    required this.letters,
    required this.onLetter,
    required this.onDrag,
    this.endMark,
    this.endLabel,
    super.key,
  });

  final List<String> letters;
  final ValueChanged<String> onLetter;
  final ValueChanged<String> onDrag;
  final String? endMark;
  final String? endLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.pasColors;
    return LayoutBuilder(
      builder: (context, constraints) {
        String at(double dy) {
          final i = (dy / constraints.maxHeight * letters.length).floor();
          return letters[i.clamp(0, letters.length - 1)];
        }

        return Semantics(
          label: 'Index, A to Z',
          child: GestureDetector(
            key: const ValueKey('az-index'),
            behavior: HitTestBehavior.opaque,
            onVerticalDragStart: (d) => onDrag(at(d.localPosition.dy)),
            onVerticalDragUpdate: (d) => onDrag(at(d.localPosition.dy)),
            child: SizedBox(
              width: 28,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final letter in letters)
                    Flexible(
                      child: Semantics(
                        button: true,
                        label: letter == endMark && endLabel != null
                            ? endLabel
                            : 'Jump to $letter',
                        excludeSemantics: true,
                        child: InkWell(
                          key: ValueKey('az-$letter'),
                          onTap: () => onLetter(letter),
                          child: SizedBox(
                            width: 28,
                            height: 18,
                            child: Center(
                              child: Text(
                                letter,
                                style: PasTypography.caption.copyWith(
                                  color: colors.primaryAction,
                                  fontWeight: FontWeight.w700,
                                  height: 1,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
