import 'dart:math' as math;

import 'package:aurum/app/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG relative-luminance contrast ratio.
double contrast(Color a, Color b) {
  double channel(double c) =>
      c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  double luminance(Color c) =>
      0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
  final la = luminance(a);
  final lb = luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  // 4.5:1 is WCAG AA for body text.
  const aa = 4.5;

  for (final (name, tokens, aurum) in [
    ('light', AurumTheme.lightTokens, AurumColors.light),
    ('dark', AurumTheme.darkTokens, AurumColors.dark),
  ]) {
    group('$name palette', () {
      test('text reads on every surface', () {
        for (final surface in [
          tokens.pageGround,
          tokens.primarySurface,
          tokens.elevatedSurface,
        ]) {
          expect(
            contrast(tokens.evidenceText, surface),
            greaterThanOrEqualTo(aa),
          );
          expect(
            contrast(tokens.conclusionText, surface),
            greaterThanOrEqualTo(aa),
          );
        }
      });

      test('the accent reads as text and carries button labels', () {
        expect(
          contrast(tokens.primaryAction, tokens.elevatedSurface),
          greaterThanOrEqualTo(aa),
        );
        expect(
          contrast(tokens.primaryAction, tokens.pageGround),
          greaterThanOrEqualTo(aa),
        );
        expect(
          contrast(aurum.onAccent, tokens.primaryAction),
          greaterThanOrEqualTo(aa),
        );
      });

      test('the charcoal + reads on every part of the gold button', () {
        for (final stop in AurumColors.goldGradient.colors) {
          expect(contrast(AurumColors.onGold, stop), greaterThanOrEqualTo(aa));
        }
      });

      test('each level colour reads on its own tint and on a card', () {
        for (final level in [aurum.full, aurum.half, aurum.low, aurum.empty]) {
          expect(
            contrast(level, tokens.elevatedSurface),
            greaterThanOrEqualTo(aa),
          );
        }
        expect(contrast(aurum.full, aurum.fullTint), greaterThanOrEqualTo(aa));
        expect(contrast(aurum.half, aurum.halfTint), greaterThanOrEqualTo(aa));
        expect(contrast(aurum.low, aurum.lowTint), greaterThanOrEqualTo(aa));
        expect(
          contrast(aurum.empty, aurum.emptyTint),
          greaterThanOrEqualTo(aa),
        );
      });

      test('a potency held with no level reads on its gold tint, and the '
          'tint is not the page or a plain surface', () {
        expect(contrast(aurum.held, aurum.heldTint), greaterThanOrEqualTo(aa));
        expect(aurum.heldTint, isNot(tokens.pageGround));
        expect(aurum.heldTint, isNot(tokens.secondarySurface));
        expect(aurum.heldTint, isNot(tokens.primarySurface));
      });

      test('the Low and Empty dots stand out on a gold chip', () {
        // Non-text shapes need 3:1 (WCAG 1.4.11).
        expect(contrast(aurum.low, aurum.heldTint), greaterThanOrEqualTo(3));
        expect(contrast(aurum.empty, aurum.heldTint), greaterThanOrEqualTo(3));
      });
    });
  }
}
