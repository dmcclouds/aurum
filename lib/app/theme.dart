import 'package:flutter/material.dart';
import 'package:veralume_ui/design_system/design_system.dart';

/// Aurum's palette, applied through VeraLume's shared theme builder so every
/// shared widget picks it up.
///
/// The icon's two colours, gold and charcoal. Gold is the one tint for
/// everything you can tap (buttons, links, the selected tab); in light mode
/// it is a deep gold-brown, as bright gold does not read on a light ground.
/// Grouped like iOS: white cells on a warm grey ground (light), dark grey
/// cells on black (dark), so every field and row reads as tappable.
/// Real gold, a metallic gradient matching the icon, fills the add button.
/// Each tab also has a quiet accent of its own ([AurumColors.protocols],
/// [AurumColors.guides]…) for small marks, never for controls. Contrast is checked in
/// test/app/theme_contrast_test.dart.
///
/// The token names are VeraLume's (aiAccent, confidence…); Aurum maps its
/// own roles onto them. Renaming the shared roles to neutral names is a
/// recorded follow-up in VeraLume, not done here.
abstract final class AurumTheme {
  static const _goldInk = Color(0xFF8A6512);
  static const _goldDark = Color(0xFFE3B65B);

  static final PasColorTokens lightTokens = PasColorTokens.light().copyWith(
    pageGround: const Color(0xFFF2F1EE),
    primarySurface: const Color(0xFFFFFFFF),
    secondarySurface: const Color(0xFFE9E7E2),
    elevatedSurface: const Color(0xFFFFFFFF),
    divider: const Color(0xFFDDD9D2),
    evidenceText: const Color(0xFF1C1B19),
    conclusionText: const Color(0xFF6B675F),
    systemAccent: _goldInk,
    systemTint: const Color(0xFFF6ECD6),
    aiAccent: _goldInk,
    aiTint: const Color(0xFFF6ECD6),
    userAccent: const Color(0xFF6B4A8A),
    userTint: const Color(0xFFEDE5F4),
    primaryAction: _goldInk,
    secondaryAction: const Color(0xFF6B675F),
  );

  static final PasColorTokens darkTokens = PasColorTokens.dark().copyWith(
    pageGround: const Color(0xFF000000),
    primarySurface: const Color(0xFF1C1C1E),
    secondarySurface: const Color(0xFF2C2C2E),
    elevatedSurface: const Color(0xFF1C1C1E),
    divider: const Color(0xFF38383A),
    evidenceText: const Color(0xFFF2F1EE),
    conclusionText: const Color(0xFFA19D95),
    systemAccent: _goldDark,
    systemTint: const Color(0xFF2C2817),
    aiAccent: _goldDark,
    aiTint: const Color(0xFF2C2817),
    userAccent: const Color(0xFFC6A8E0),
    userTint: const Color(0xFF2C2236),
    primaryAction: _goldDark,
    secondaryAction: const Color(0xFFA19D95),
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

/// Colours with a meaning particular to Aurum: Out, held, and the potency
/// bands. Each pairs a strong colour (text, icons) with a tint
/// (backgrounds), and what a colour means is always also in words.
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
    required this.potencyInk,
    required this.potencyTint,
    required this.places,
    required this.placesTint,
    required this.container,
    required this.containerTint,
    required this.slotCase,
    required this.slotCaseTint,
    required this.protocols,
    required this.protocolsTint,
    required this.inventoryTint,
    required this.toBuyTint,
    required this.guides,
    required this.toBuy,
    required this.other,
    required this.otherTint,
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
    held: Color(0xFF1E5A35),
    heldTint: Color(0xFFE3F1E7),
    onAccent: Color(0xFFFFFFFF),
    potencyInk: Color(0xFF1C1B19),
    potencyTint: Color(0xFFECEAE5),
    places: Color(0xFF2E6E74),
    placesTint: Color(0xFFE3F0F1),
    container: Color(0xFF8A5A12),
    containerTint: Color(0xFFF6EEDB),
    slotCase: Color(0xFF4B4FA6),
    slotCaseTint: Color(0xFFECEBF8),
    protocols: Color(0xFF7B3A66),
    protocolsTint: Color(0xFFF4E9F0),
    inventoryTint: Color(0xFFFBF3E2),
    toBuyTint: Color(0xFFFCEFE8),
    guides: Color(0xFF4B4FA6),
    toBuy: Color(0xFFB0502A),
    other: Color(0xFF6E4C00),
    otherTint: Color(0xFFFFF3D6),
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
    held: Color(0xFF7AD69A),
    heldTint: Color(0xFF16301E),
    onAccent: Color(0xFF1E1E20),
    potencyInk: Color(0xFFF2F1EE),
    potencyTint: Color(0xFF2C2C2E),
    places: Color(0xFF5EC4CB),
    placesTint: Color(0xFF16292B),
    container: Color(0xFFE8B866),
    containerTint: Color(0xFF33281A),
    slotCase: Color(0xFFA5A9FF),
    slotCaseTint: Color(0xFF22233D),
    protocols: Color(0xFFE596CB),
    protocolsTint: Color(0xFF331F2C),
    inventoryTint: Color(0xFF2E2615),
    toBuyTint: Color(0xFF3A2017),
    guides: Color(0xFFA5A9FF),
    toBuy: Color(0xFFF28B5E),
    other: Color(0xFFF2C14E),
    otherTint: Color(0xFF3A2E12),
  );

  final Color full;
  final Color half;
  final Color low;
  final Color empty;
  final Color fullTint;
  final Color halfTint;
  final Color lowTint;
  final Color emptyTint;

  /// A remedy on hand, in the potency asked for: green, always with ✓.
  final Color held;
  final Color heldTint;

  /// Text and icons drawn on the accent colour.
  final Color onAccent;

  /// Potency chips: one neutral colour for every potency. Colour means a
  /// tab or a status, never a scale; the label says 200C.
  final Color potencyInk;
  final Color potencyTint;

  /// Each tab's own accent, for small marks (an icon, a dot, a guide
  /// card), never for buttons: those all use the gold tint.
  final Color places;

  /// Behind a location's page header and a place's icon: a wash of
  /// [places].
  final Color placesTint;

  /// A location's type, by its icon: a container (amber) and a case with
  /// slots (indigo), each on its own tint. A place is [places] teal.
  final Color container;
  final Color containerTint;
  final Color slotCase;
  final Color slotCaseTint;
  final Color protocols;

  /// Behind a protocol's Remedies header: a wash of [protocols].
  final Color protocolsTint;

  /// The band of a card on the remedy and product pages, under the gold
  /// of the inventory.
  final Color inventoryTint;

  /// Under a To Buy pill on a product's row.
  final Color toBuyTint;
  final Color guides;
  final Color toBuy;

  /// Another potency of a remedy is held, not the one asked for: amber,
  /// always with ≈ and the potency held in words.
  final Color other;
  final Color otherTint;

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
      potencyInk: mix(potencyInk, other.potencyInk),
      potencyTint: mix(potencyTint, other.potencyTint),
      places: mix(places, other.places),
      placesTint: mix(placesTint, other.placesTint),
      container: mix(container, other.container),
      containerTint: mix(containerTint, other.containerTint),
      slotCase: mix(slotCase, other.slotCase),
      slotCaseTint: mix(slotCaseTint, other.slotCaseTint),
      protocols: mix(protocols, other.protocols),
      protocolsTint: mix(protocolsTint, other.protocolsTint),
      inventoryTint: mix(inventoryTint, other.inventoryTint),
      toBuyTint: mix(toBuyTint, other.toBuyTint),
      guides: mix(guides, other.guides),
      toBuy: mix(toBuy, other.toBuy),
      other: mix(this.other, other.other),
      otherTint: mix(otherTint, other.otherTint),
    );
  }
}

extension AurumThemeContext on BuildContext {
  AurumColors get aurum =>
      Theme.of(this).extension<AurumColors>() ?? AurumColors.light;
}
