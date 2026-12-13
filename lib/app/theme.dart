import 'package:flutter/material.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../domain/product.dart';

/// Aurum's palette, applied through VeraLume's shared theme builder so every
/// shared widget picks it up.
///
/// Warm ivory ground, white cards, near-black ink, and one accent: a deep
/// antique gold, dark enough to read as text and to carry white button
/// labels (contrast checked against white and against the ground).
///
/// The token names are VeraLume's (aiAccent, confidence…); Aurum maps its
/// own roles onto them. Renaming the shared roles to neutral names is a
/// recorded follow-up in VeraLume, not done here.
abstract final class AurumTheme {
  static const _gold = Color(0xFF7A5C12);
  static const _goldDark = Color(0xFFD8B25A);

  static final PasColorTokens lightTokens = PasColorTokens.light().copyWith(
    pageGround: const Color(0xFFF6F3EC),
    primarySurface: const Color(0xFFFFFFFF),
    secondarySurface: const Color(0xFFEFEBE1),
    elevatedSurface: const Color(0xFFFFFFFF),
    divider: const Color(0xFFE4DED0),
    evidenceText: const Color(0xFF1E1B16),
    conclusionText: const Color(0xFF6A6458),
    systemAccent: _gold,
    systemTint: const Color(0xFFF3EAD3),
    aiAccent: _gold,
    aiTint: const Color(0xFFF3EAD3),
    userAccent: const Color(0xFF6B4A8A),
    userTint: const Color(0xFFEDE5F4),
    primaryAction: _gold,
    secondaryAction: const Color(0xFF6A6458),
  );

  static final PasColorTokens darkTokens = PasColorTokens.dark().copyWith(
    pageGround: const Color(0xFF12110F),
    primarySurface: const Color(0xFF12110F),
    secondarySurface: const Color(0xFF25221D),
    elevatedSurface: const Color(0xFF1C1A16),
    divider: const Color(0xFF34302A),
    evidenceText: const Color(0xFFF1ECE2),
    conclusionText: const Color(0xFFAAA393),
    systemAccent: _goldDark,
    systemTint: const Color(0xFF2E2615),
    aiAccent: _goldDark,
    aiTint: const Color(0xFF2E2615),
    userAccent: const Color(0xFFC6A8E0),
    userTint: const Color(0xFF2C2236),
    primaryAction: _goldDark,
    secondaryAction: const Color(0xFFAAA393),
  );

  static ThemeData get light => _withAurum(
    PasTheme.build(brightness: Brightness.light, tokens: lightTokens),
    AurumColors.light,
  );

  static ThemeData get dark => _withAurum(
    PasTheme.build(brightness: Brightness.dark, tokens: darkTokens),
    AurumColors.dark,
  );

  static ThemeData _withAurum(ThemeData base, AurumColors aurum) =>
      base.copyWith(extensions: [...base.extensions.values, aurum]);
}

/// Colours with a meaning particular to Aurum: how full a product is.
/// Each pairs a strong colour (text, icons) with a tint (backgrounds), and
/// level is always also shown in words, never by colour alone.
@immutable
class AurumColors extends ThemeExtension<AurumColors> {
  const AurumColors({
    required this.full,
    required this.half,
    required this.low,
    required this.empty,
    required this.fullTint,
    required this.halfTint,
    required this.lowTint,
    required this.emptyTint,
    required this.onAccent,
  });

  static const light = AurumColors(
    full: Color(0xFF2A7348),
    half: Color(0xFF3F6E8C),
    low: Color(0xFF8F4F0E),
    empty: Color(0xFFB0372E),
    fullTint: Color(0xFFE2F1E7),
    halfTint: Color(0xFFE2ECF3),
    lowTint: Color(0xFFFAEBD7),
    emptyTint: Color(0xFFF8E1DE),
    onAccent: Color(0xFFFFFFFF),
  );

  static const dark = AurumColors(
    full: Color(0xFF6CC896),
    half: Color(0xFF8AB8D6),
    low: Color(0xFFEDA65C),
    empty: Color(0xFFEE8A80),
    fullTint: Color(0xFF17291F),
    halfTint: Color(0xFF172430),
    lowTint: Color(0xFF33240F),
    emptyTint: Color(0xFF361917),
    onAccent: Color(0xFF1E1B16),
  );

  final Color full;
  final Color half;
  final Color low;
  final Color empty;
  final Color fullTint;
  final Color halfTint;
  final Color lowTint;
  final Color emptyTint;

  /// Text and icons drawn on the gold accent.
  final Color onAccent;

  Color level(StockLevel level) => switch (level) {
    StockLevel.full => full,
    StockLevel.half => half,
    StockLevel.low => low,
    StockLevel.empty => empty,
  };

  Color levelTint(StockLevel level) => switch (level) {
    StockLevel.full => fullTint,
    StockLevel.half => halfTint,
    StockLevel.low => lowTint,
    StockLevel.empty => emptyTint,
  };

  @override
  AurumColors copyWith() => this;

  @override
  AurumColors lerp(AurumColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AurumColors(
      full: mix(full, other.full),
      half: mix(half, other.half),
      low: mix(low, other.low),
      empty: mix(empty, other.empty),
      fullTint: mix(fullTint, other.fullTint),
      halfTint: mix(halfTint, other.halfTint),
      lowTint: mix(lowTint, other.lowTint),
      emptyTint: mix(emptyTint, other.emptyTint),
      onAccent: mix(onAccent, other.onAccent),
    );
  }
}

extension AurumThemeContext on BuildContext {
  AurumColors get aurum =>
      Theme.of(this).extension<AurumColors>() ?? AurumColors.light;
}

String levelLabel(StockLevel level) => switch (level) {
  StockLevel.full => 'Full',
  StockLevel.half => 'Half',
  StockLevel.low => 'Low',
  StockLevel.empty => 'Empty',
};
