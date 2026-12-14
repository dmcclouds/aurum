import 'dart:math' as math;

import 'package:aurum/app/theme.dart';
import 'package:aurum/domain/potency.dart';
import 'package:aurum/features/common/widgets.dart';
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
      test('swipe buttons label their colour legibly', () {
        for (final background in [
          tokens.destructiveAction,
          tokens.primaryAction,
        ]) {
          expect(
            contrast(labelOn(background), background),
            greaterThanOrEqualTo(aa),
          );
        }
      });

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

      test('each potency band reads on its own tint, the 30C band is the '
          'gold, and no tint is the page or a plain surface', () {
        expect(aurum.bandInks, hasLength(PotencyBand.values.length));
        expect(aurum.bandTints, hasLength(PotencyBand.values.length));
        expect(aurum.bandInk(PotencyBand.c30), aurum.held);
        expect(aurum.bandTint(PotencyBand.c30), aurum.heldTint);
        for (final band in PotencyBand.values) {
          final tint = aurum.bandTint(band);
          expect(
            contrast(aurum.bandInk(band), tint),
            greaterThanOrEqualTo(aa),
            reason: band.name,
          );
          expect(tint, isNot(tokens.pageGround), reason: band.name);
          expect(tint, isNot(tokens.primarySurface), reason: band.name);
          expect(tint, isNot(tokens.secondarySurface), reason: band.name);
        }
        expect(aurum.bandTints.toSet(), hasLength(PotencyBand.values.length));
      });

      test('the Low and Empty dots stand out on every chip', () {
        // Non-text shapes need 3:1 (WCAG 1.4.11).
        for (final band in PotencyBand.values) {
          final tint = aurum.bandTint(band);
          expect(
            contrast(aurum.low, tint),
            greaterThanOrEqualTo(3),
            reason: band.name,
          );
          expect(
            contrast(aurum.empty, tint),
            greaterThanOrEqualTo(3),
            reason: band.name,
          );
        }
      });
    });
  }
}
