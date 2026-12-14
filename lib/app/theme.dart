import 'package:flutter/material.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../domain/potency.dart';
import '../domain/product.dart';

/// Aurum's palette, applied through VeraLume's shared theme builder so every
/// shared widget picks it up.
///
/// The icon's two colours, gold and charcoal. In light mode the accent for
/// text and buttons is a deep gold-brown: bright gold does not read on
/// ivory.
/// Real gold, a metallic gradient matching the icon, fills the add button.
/// Light mode: ivory ground, white cards, near-black ink. Dark mode:
/// charcoal ground, like the icon's, with gold as the accent. Contrast is checked in
/// test/app/theme_contrast_test.dart.
///
/// The token names are VeraLume's (aiAccent, confidence…); Aurum maps its
/// own roles onto them. Renaming the shared roles to neutral names is a
/// recorded follow-up in VeraLume, not done here.
abstract final class AurumTheme {
  static const _goldInk = Color(0xFF6A5210);
  static const _goldDark = Color(0xFFE6C46A);

  static final PasColorTokens lightTokens = PasColorTokens.light().copyWith(
    pageGround: const Color(0xFFF6F3EC),
    primarySurface: const Color(0xFFFFFFFF),
    secondarySurface: const Color(0xFFEFEBE1),
    elevatedSurface: const Color(0xFFFFFFFF),
    divider: const Color(0xFFE4DED0),
    evidenceText: const Color(0xFF1E1B16),
    conclusionText: const Color(0xFF6A6458),
    systemAccent: _goldInk,
    systemTint: const Color(0xFFF4E8C6),
    aiAccent: _goldInk,
    aiTint: const Color(0xFFF4E8C6),
    userAccent: const Color(0xFF6B4A8A),
    userTint: const Color(0xFFEDE5F4),
    primaryAction: _goldInk,
    secondaryAction: const Color(0xFF6A6458),
  );

  static final PasColorTokens darkTokens = PasColorTokens.dark().copyWith(
    pageGround: const Color(0xFF1E1E20),
    primarySurface: const Color(0xFF1E1E20),
    secondarySurface: const Color(0xFF2C2C2F),
    elevatedSurface: const Color(0xFF262628),
    divider: const Color(0xFF3A3A3D),
    evidenceText: const Color(0xFFF1ECE2),
    conclusionText: const Color(0xFFAAA393),
    systemAccent: _goldDark,
    systemTint: const Color(0xFF2C2817),
    aiAccent: _goldDark,
    aiTint: const Color(0xFF2C2817),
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
    required this.held,
    required this.heldTint,
    required this.onAccent,
    required this.bandInks,
    required this.bandTints,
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
    held: Color(0xFF6A5210),
    heldTint: Color(0xFFF3E6BC),
    onAccent: Color(0xFFFFFFFF),
    // Ø, X, low C, 30C, 200C, M+, LM.
    bandInks: [
      Color(0xFF2F6B3A),
      Color(0xFF1F6A6A),
      Color(0xFF2F5E8E),
      Color(0xFF6A5210),
      Color(0xFF6A4A8E),
      Color(0xFF8E3B2E),
      Color(0xFF4E5868),
    ],
    bandTints: [
      Color(0xFFE1EEDC),
      Color(0xFFDCEEEC),
      Color(0xFFE0E9F4),
      Color(0xFFF3E6BC),
      Color(0xFFEDE5F5),
      Color(0xFFF5E2DC),
      Color(0xFFE5E8EE),
    ],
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
    held: Color(0xFFE6C46A),
    heldTint: Color(0xFF2E2914),
    onAccent: Color(0xFF1E1E20),
    bandInks: [
      Color(0xFF8FCB98),
      Color(0xFF7CCFC8),
      Color(0xFF94B8E6),
      Color(0xFFE6C46A),
      Color(0xFFC4A8E8),
      Color(0xFFEFA28F),
      Color(0xFFB3BCCB),
    ],
    bandTints: [
      Color(0xFF1C2B1F),
      Color(0xFF162B2A),
      Color(0xFF1A2433),
      Color(0xFF2E2914),
      Color(0xFF2A2236),
      Color(0xFF35201B),
      Color(0xFF262A31),
    ],
  );

  final Color full;
  final Color half;
  final Color low;
  final Color empty;
  final Color fullTint;
  final Color halfTint;
  final Color lowTint;
  final Color emptyTint;

  /// Held, with no level set: gold, so a potency you have never looks
  /// empty or unselected.
  final Color held;
  final Color heldTint;

  /// Text and icons drawn on the accent colour.
  final Color onAccent;

  /// Potency chip colours, one ink and one tint per [PotencyBand], in its
  /// order. The 30C band is the gold [held] and [heldTint].
  final List<Color> bandInks;
  final List<Color> bandTints;

  Color bandInk(PotencyBand band) => bandInks[band.index];
  Color bandTint(PotencyBand band) => bandTints[band.index];

  /// Metallic gold, the ramp the app icon uses (tool/app_icon.py), for the
  /// add button. The same in both modes: gold is gold.
  static const goldGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFFBE7A6),
      Color(0xFFE9C562),
      Color(0xFFCF9E39),
      Color(0xFFDDB552),
    ],
    stops: [0, .35, .7, 1],
  );

  /// The darkest stop of [goldGradient], for contrast checks.
  static const goldDeepest = Color(0xFFCF9E39);

  /// Icons drawn on gold: charcoal.
  static const onGold = Color(0xFF1E1E20);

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
      held: mix(held, other.held),
      heldTint: mix(heldTint, other.heldTint),
      onAccent: mix(onAccent, other.onAccent),
      bandInks: [
        for (var i = 0; i < bandInks.length; i++)
          mix(bandInks[i], other.bandInks[i]),
      ],
      bandTints: [
        for (var i = 0; i < bandTints.length; i++)
          mix(bandTints[i], other.bandTints[i]),
      ],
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
