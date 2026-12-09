import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Colours of the field. Pass your own for another ground or for dark mode.
class PhoneFieldTheme {
  const PhoneFieldTheme({
    this.ink = const Color(0xFF111113),
    this.ink2 = const Color(0xFF8D8D96),
    this.ink3 = const Color(0xFFA6A6AE),
    this.tray = const Color(0xFFF1F1F3),
    this.lift = Colors.white,
    this.press = const Color(0x0B111113),
    this.accent = const Color(0xFF2B59EA),
    this.ok = const Color(0xFF1FA85D),
  });

  final Color ink, ink2, ink3, tray, lift, press, accent, ok;

  static const light = PhoneFieldTheme();
  static const dark = PhoneFieldTheme(
    ink: Color(0xFFF2F2F4),
    ink2: Color(0xFF8D8D96),
    ink3: Color(0xFF6E6E78),
    tray: Color(0xFF232327),
    lift: Color(0xFF303036),
    press: Color(0x14FFFFFF),
  );
}

/// A quick settle for the tray's height and shadow. It is held inside 0..1: an overshooting curve would push the
/// animated shadow's blur radius below zero for a frame, which Flutter rejects with a red error screen.
const Curve kSnap = _Snap();

class _Snap extends Curve {
  const _Snap();
  static const _curve = Cubic(.2, 1, .3, 1);

  @override
  double transformInternal(double t) => _curve.transform(t).clamp(0.0, 1.0).toDouble();
}

/// A smooth glide, for characters moving to new places.
const kGlide = Cubic(.22, 1, .36, 1);

/// A quick slide with no overshoot, for the caret and the list highlight.
const kSlide = Cubic(.2, .9, .25, 1);

/// Path of a country's flag asset. Add `assets/flags/` to pubspec.yaml with files named `us.svg`, `tr.svg`, …
String flagAsset(String iso) => 'assets/flags/${iso.toLowerCase()}.svg';

/// Blurs [child] by [sigma]; costs nothing once the blur is gone.
Widget blurred(double sigma, Widget child) => sigma < .05
    ? child
    : ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.decal), child: child);
