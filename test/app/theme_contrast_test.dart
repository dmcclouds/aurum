import 'dart:math' as math;

import 'package:aurum/app/theme.dart';
import 'package:aurum/features/common/widgets.dart';
import 'package:aurum/features/guides/guide_map_screen.dart';
import 'package:aurum/features/guides/guide_widgets.dart';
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

  test('white reads on every box of a guide map, in either mode', () {
    for (final kind in MapKind.values) {
      if (kind == MapKind.empty) continue;
      expect(contrast(Colors.white, kind.fill), greaterThanOrEqualTo(aa));
    }
  });

  test('white reads on every part of a guide tile, in either mode', () {
    for (final stop in guideFill.colors) {
      expect(contrast(Colors.white, stop), greaterThanOrEqualTo(aa));
    }
  });

  for (final (name, tokens, aurum) in [
    ('light', AurumTheme.lightTokens, AurumColors.light),
    ('dark', AurumTheme.darkTokens, AurumColors.dark),
  ]) {
    group('$name palette', () {
      test('swipe buttons label their colour legibly', () {
        for (final background in [
          tokens.destructiveAction,
          tokens.primaryAction,
          // Note, beside Remove on To Buy.
          tokens.secondaryAction,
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

      test('a remedy on hand reads on its green tint, and another potency '
          'on its amber one; neither tint is the page or a plain surface', () {
        expect(contrast(aurum.held, aurum.heldTint), greaterThanOrEqualTo(aa));
        expect(
          contrast(aurum.other, aurum.otherTint),
          greaterThanOrEqualTo(aa),
        );
        expect(
          contrast(aurum.other, tokens.elevatedSurface),
          greaterThanOrEqualTo(aa),
        );
        for (final tint in [aurum.heldTint, aurum.otherTint]) {
          expect(tint, isNot(tokens.pageGround));
          expect(tint, isNot(tokens.secondarySurface));
          expect(tint, isNot(tokens.primarySurface));
        }
      });

      test('protocol page cards: each header reads on its band, each status '
          'on a card', () {
        for (final (ink, band) in [
          (aurum.protocols, aurum.protocolsTint),
          (aurum.other, aurum.otherTint),
          (aurum.half, aurum.halfTint),
        ]) {
          expect(contrast(ink, band), greaterThanOrEqualTo(aa));
        }
        for (final ink in [
          aurum.held,
          aurum.other,
          tokens.conclusionText,
          aurum.half,
        ]) {
          expect(
            contrast(ink, tokens.primarySurface),
            greaterThanOrEqualTo(aa),
          );
        }
        // Each band stands apart from the card under it.
        for (final band in [
          aurum.protocolsTint,
          aurum.otherTint,
          aurum.halfTint,
        ]) {
          expect(band, isNot(tokens.primarySurface));
        }
      });

      test('remedy and product page cards: gold, and text, read on the gold '
          'band; the gold tile carries its potency', () {
        for (final ink in [
          tokens.primaryAction,
          tokens.evidenceText,
          tokens.conclusionText,
        ]) {
          expect(contrast(ink, aurum.inventoryTint), greaterThanOrEqualTo(aa));
        }
        expect(
          contrast(aurum.onAccent, tokens.primaryAction),
          greaterThanOrEqualTo(aa),
        );
        // A product row's pills: how many, Out, To Buy.
        for (final (ink, tint) in [
          (aurum.held, aurum.heldTint),
          (aurum.empty, aurum.emptyTint),
          (aurum.toBuy, aurum.toBuyTint),
        ]) {
          expect(contrast(ink, tint), greaterThanOrEqualTo(aa));
        }
        expect(aurum.inventoryTint, isNot(tokens.primarySurface));
        expect(aurum.inventoryTint, isNot(tokens.pageGround));
        // A remedy's tile: a gold bottle on white, set off from the band.
        expect(
          contrast(tokens.primaryAction, tokens.primarySurface),
          greaterThanOrEqualTo(aa),
        );
      });

      test('a location page: text reads on its teal band; each type’s icon '
          'stands out on its tint; Received reads on its capsule', () {
        for (final ink in [tokens.evidenceText, tokens.conclusionText]) {
          expect(contrast(ink, aurum.placesTint), greaterThanOrEqualTo(aa));
        }
        // Icons are graphics: WCAG asks 3:1. These meet text's 4.5:1 too.
        for (final (ink, tint) in [
          (aurum.places, aurum.placesTint),
          (aurum.container, aurum.containerTint),
          (aurum.slotCase, aurum.slotCaseTint),
        ]) {
          expect(contrast(ink, tint), greaterThanOrEqualTo(aa));
        }
        expect(
          contrast(tokens.primaryAction, aurum.inventoryTint),
          greaterThanOrEqualTo(aa),
        );
        expect(aurum.placesTint, isNot(tokens.primarySurface));
      });

      test('potency chips read on their tint, which is not the page or a '
          'cell, so a chip never looks empty', () {
        expect(
          contrast(aurum.potencyInk, aurum.potencyTint),
          greaterThanOrEqualTo(aa),
        );
        expect(aurum.potencyTint, isNot(tokens.pageGround));
        expect(aurum.potencyTint, isNot(tokens.primarySurface));
      });

      test('Share several: a tick reads on the accent, and one that comes '
          'with a guide on its tint', () {
        expect(
          contrast(aurum.onAccent, tokens.primaryAction),
          greaterThanOrEqualTo(3),
        );
        expect(
          contrast(tokens.primaryAction, tokens.systemTint),
          greaterThanOrEqualTo(3),
        );
      });

      test('each tab accent reads as text on a cell and on the page', () {
        for (final accent in [
          aurum.places,
          aurum.protocols,
          aurum.guides,
          aurum.toBuy,
        ]) {
          expect(
            contrast(accent, tokens.elevatedSurface),
            greaterThanOrEqualTo(aa),
          );
          expect(contrast(accent, tokens.pageGround), greaterThanOrEqualTo(aa));
        }
      });

      test('the Low and Empty dots stand out on every chip', () {
        // Non-text shapes need 3:1 (WCAG 1.4.11).
        expect(contrast(aurum.low, aurum.potencyTint), greaterThanOrEqualTo(3));
        expect(
          contrast(aurum.empty, aurum.potencyTint),
          greaterThanOrEqualTo(3),
        );
      });
    });
  }
}
