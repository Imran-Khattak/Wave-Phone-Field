import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/data/cloth.dart';
import 'country_picker.dart';
import 'phone.dart';
import '../core/theme/theme.dart';

export '../core/theme/theme.dart' show PhoneFieldTheme;

const double _fieldW = 484, _rowH = 84, _openH = 406;

/// Flags most likely to be asked for, loaded ahead so their gust starts on the key press.
const _common = [
  'US',
  'GB',
  'TR',
  'DE',
  'FR',
  'JP',
  'BR',
  'CA',
  'IN',
  'ES',
  'IT',
  'MX',
  'AU',
  'KR',
  'NL',
  'CN',
];

///
/// The field is laid out at a fixed design width and scaled down to fit narrower screens, so it never overflows.
class PhoneField extends StatefulWidget {
  const PhoneField({
    super.key,
    this.label = 'Phone number',
    this.country = 'US',
    this.pole = false,
    this.onNumber,
    this.theme = PhoneFieldTheme.light,
  });

  final String label;

  /// ISO code of the flag it starts on.
  final String country;

  /// Draws a flag pole beside the cloth.
  final bool pole;

  /// Called with the E.164 number once it is complete, and with "" while it is not.
  final ValueChanged<String>? onNumber;
  final PhoneFieldTheme theme;

  @override
  State<PhoneField> createState() => PhoneFieldState();
}

class _Seen {
  const _Seen(this.x, this.char, this.code);
  final double x;
  final String char;
  final bool code;
}

class _Ghost {
  const _Ghost(this.id, this.x, this.char, this.code);
  final int id;
  final double x;
  final String char;
  final bool code;
}

class PhoneFieldState extends State<PhoneField> with TickerProviderStateMixin {
  late final Cloth _cloth = Cloth(flagAsset, first: widget.country);
  late final ClothPainter _painter = ClothPainter(_cloth);
  final _input = TextEditingController();
  final _focus = FocusNode();
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1150),
  )..repeat();
  late final Animation<double> _beat = TweenSequence<double>([
    TweenSequenceItem(tween: ConstantTween(1), weight: 42),
    TweenSequenceItem(tween: Tween(begin: 1, end: 0), weight: 18),
    TweenSequenceItem(tween: ConstantTween(0), weight: 26),
    TweenSequenceItem(tween: Tween(begin: 0, end: 1), weight: 14),
  ]).animate(_blink);

  /// The flag that is up: the country of the number, or while no number says, the one from before.
  /// It also decides between countries that share a calling code.
  late String _flag = widget.country;
  ({String digits, bool plus}) _live = (digits: '', plus: false);
  Reading _reading = read('');

  bool _open = false, _listed = false, _focused = false, _jump = false;
  Timer? _unmount;
  String _number = '';

  // Where each character stood, so those that are gone can fade where they stood.
  Map<String, _Seen> _seen = {};
  final _ghosts = <_Ghost>[];
  int _ghostId = 0;
  String _measuredText = '';
  List<double> _xs = [0];

  Country? get _home => kByIso[_flag];
  bool get _calm => MediaQuery.disableAnimationsOf(context);

  TextStyle get _style => TextStyle(
    fontSize: 26,
    fontWeight: FontWeight.w500,
    height: 1.25,
    letterSpacing: -.3,
    color: widget.theme.ink,
    fontFeatures: const [FontFeature.tabularFigures()],
    leadingDistribution: TextLeadingDistribution.even,
  );

  // ── Lifecycle ─────────────────────────────────────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _cloth.start(this);
    for (final iso in _common) {
      _cloth.ready(iso);
    }
    _input.addListener(_onInput);
    _focus.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(PhoneField old) {
    super.didUpdateWidget(old);
    if (old.country != widget.country && _live.digits.isEmpty)
      _setFlag(widget.country);
  }

  @override
  void dispose() {
    _unmount?.cancel();
    _input.dispose();
    _focus.dispose();
    _blink.dispose();
    _cloth.dispose();
    super.dispose();
  }

  void _onInput() {
    // The caret is steady while it is being used and starts to breathe once it is left alone.
    _blink
      ..value = 0
      ..repeat();
    if (mounted) setState(() {});
  }

  void _onFocus() {
    if (_focus.hasFocus == _focused) return;
    setState(() {
      _focused = _focus.hasFocus;
      if (_focused) {
        _jump = true;
        _closeList();
      }
    });
    if (_focused) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _jump = false);
      });
    }
  }

  // ── Public handle (like the web version's ref) ────────────────────────────────────────────────────────────
  /// Types one key at the end of the number, as a hand would: a digit, "+" or "Backspace".
  void press(String key) {
    _focus.requestFocus();
    final digits = _live.digits, plus = _live.plus;
    if (key == 'Backspace') {
      if (digits.isNotEmpty) {
        _input.value = _take(
          digits.substring(0, digits.length - 1),
          true,
          digits.length - 1,
          true,
        );
      } else if (plus) {
        _input.value = _take('', false, 0, false);
      }
    } else if (key == '+') {
      if (digits.isEmpty) _input.value = _take('', true, 0, true);
    } else if (RegExp(r'^\d$').hasMatch(key)) {
      final head = digits.isEmpty && !plus && _home != null
          ? _home!.dial
          : digits;
      _input.value = _take(head + key, true, head.length + 1, true);
    }
  }

  /// Picks a country, as a tap on it in the list would: its calling code takes the place of the one that was
  /// there, the rest of the number stays.
  void pick(String iso) {
    final to = kByIso[iso];
    if (to == null) return;
    final from = read(_live.digits, plus: _live.plus, pin: _flag).country;
    final digits =
        to.dial +
        (from != null ? _live.digits.substring(from.dial.length) : '');
    _setFlag(iso);
    _closeList();
    _input.value = _take(digits, true, digits.length, true, up: iso);
    _focus.requestFocus();
  }

  void focus() => _focus.requestFocus();

  // ── Typing ────────────────────────────────────────────────────────────────────────────────────────────────
  /// Takes a new number in: [before] digits stand in front of the caret. Returns what the field should hold.
  TextEditingValue _take(
    String digits,
    bool plus,
    int before,
    bool pastPlus, {
    bool ahead = false,
    String? up,
  }) {
    final now = read(digits, plus: plus, pin: up ?? _flag);
    final caret = caretAfter(
      now.glyphs,
      (before - now.dropped).clamp(0, now.digits.length).toInt(),
      pastPlus,
      ahead,
    );
    if (now.digits != _live.digits) _cloth.tap();
    _live = (digits: now.digits, plus: plus || now.digits.isNotEmpty);
    if (now.country != null) _setFlag(now.country!.iso);
    if (now.country == null && now.digits.isNotEmpty) {
      for (final iso in maybe(now.digits)) {
        _cloth.ready(iso);
      }
    }
    _commit(now);
    return TextEditingValue(
      text: now.text,
      selection: TextSelection.collapsed(offset: caret),
    );
  }

  /// The formatter that does what the web version's onChange does.
  TextEditingValue _format(TextEditingValue old, TextEditingValue value) {
    final was = _reading.text;
    var raw = value.text;
    var at = value.selection.isValid
        ? math.min(math.max(value.selection.baseOffset, 0), raw.length)
        : raw.length;

    // A plus typed after a number starts a new one: "+1" and then "+" is a fresh "+".
    final again = raw.lastIndexOf('+');
    if (again > 0) {
      raw = raw.substring(again);
      at = math.max(0, at - again);
    }

    final nonDigit = RegExp(r'\D');
    var digits = raw.replaceAll(nonDigit, '');
    var before = raw.substring(0, at).replaceAll(nonDigit, '').length;
    var plus = raw.contains('+');
    final home = _home;

    if (digits.startsWith('00')) {
      // "00" is how most of the world dials abroad, and no calling code starts with a zero: it stands for the plus.
      digits = digits.substring(2);
      before = math.max(0, before - 2);
      plus = true;
    } else if (!plus &&
        digits.isNotEmpty &&
        home != null &&
        (was.isEmpty ||
            (old.selection.start == 0 && old.selection.end >= was.length))) {
      // Digits typed into the empty field, or over all of what was there, are a number of the country whose flag is up.
      digits = home.dial + digits;
      before += home.dial.length;
      plus = true;
    }

    // A delete that only took a space or a bracket takes the digit beside it, or the caret would never get past.
    final shorter = raw.length < was.length;
    final forward =
        shorter &&
        old.selection.isCollapsed &&
        value.selection.baseOffset == old.selection.baseOffset;
    if (shorter && digits == _live.digits) {
      if (!forward && before > 0) {
        digits = digits.substring(0, before - 1) + digits.substring(before);
        before--;
      } else if (forward && before < digits.length) {
        digits = digits.substring(0, before) + digits.substring(before + 1);
      }
    }
    return _take(digits, plus, before, at > 0, ahead: forward);
  }

  void _setFlag(String iso) {
    if (iso == _flag) return;
    _flag = iso;
    _cloth.show(iso);
  }

  void _commit(Reading now) {
    final xs = _measure(now.text);
    // Characters that are still there glide to their new places (the positioned widgets do that); the ones that
    // are gone fade where they stood.
    if (!_calm) {
      final keys = {for (final g in now.glyphs) g.key};
      for (final entry in _seen.entries) {
        if (!keys.contains(entry.key) && entry.value.char.trim().isNotEmpty) {
          _ghosts.add(
            _Ghost(
              _ghostId++,
              entry.value.x,
              entry.value.char,
              entry.value.code,
            ),
          );
        }
      }
    }
    _seen = {
      for (var i = 0; i < now.glyphs.length; i++)
        now.glyphs[i].key: _Seen(xs[i], now.glyphs[i].char, now.glyphs[i].code),
    };
    _reading = now;

    final number = now.complete ? '+${now.digits}' : '';
    if (number != _number) {
      _number = number;
      widget.onNumber?.call(number);
    }
  }

  /// Where each character of [text] stands, and the end of it, in the field's own pixels.
  List<double> _measure(String text) {
    if (text == _measuredText) return _xs;
    final painter = TextPainter(
      text: TextSpan(text: text, style: _style),
      textDirection: TextDirection.ltr,
    )..layout();
    _xs = [
      for (var i = 0; i <= text.length; i++)
        painter.getOffsetForCaret(TextPosition(offset: i), Rect.zero).dx,
    ];
    _measuredText = text;
    painter.dispose();
    return _xs;
  }

  // ── List of countries ─────────────────────────────────────────────────────────────────────────────────────
  void _toggleList() => _open ? _closeList() : _openList();

  void _openList() {
    _unmount?.cancel();
    setState(() => _open = _listed = true);
  }

  void _closeList() {
    if (!_open) return;
    _unmount?.cancel();
    setState(() => _open = false);
    _unmount = Timer(
      _calm ? Duration.zero : const Duration(milliseconds: 260),
      () {
        if (mounted) setState(() => _listed = false);
      },
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final t = widget.theme, calm = _calm;
    _cloth.still = calm;
    return TapRegion(
      onTapOutside: (_) => _closeList(),
      // Laid out at the design width and scaled down on narrower screens, so nothing can overflow.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: _fieldW,
          child: Stack(
            children: [
              AnimatedContainer(
                duration: calm
                    ? Duration.zero
                    : Duration(milliseconds: _open ? 520 : 440),
                curve: kSnap,
                height: _open ? _openH : _rowH,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: t.tray,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: _open
                      ? const [
                          BoxShadow(
                            color: Color(0x0D10101C),
                            blurRadius: 2,
                            offset: Offset(0, 1),
                          ),
                          BoxShadow(
                            color: Color(0x2910101C),
                            blurRadius: 28,
                            spreadRadius: -14,
                            offset: Offset(0, 14),
                          ),
                          BoxShadow(
                            color: Color(0x4210101C),
                            blurRadius: 70,
                            spreadRadius: -30,
                            offset: Offset(0, 36),
                          ),
                        ]
                      : const [],
                ),
                // Scrolling is switched off: the view only keeps the content from overflowing while the tray is mid-way.
                child: SingleChildScrollView(
                  physics: const NeverScrollableScrollPhysics(),
                  child: Column(
                    children: [
                      SizedBox(height: _rowH, child: _numberRow(t, calm)),
                      if (_listed)
                        AnimatedOpacity(
                          opacity: _open ? 1 : 0,
                          duration: const Duration(milliseconds: 140),
                          child: IgnorePointer(
                            ignoring: !_open,
                            child: CountryPanel(
                              chosen: _flag,
                              theme: t,
                              calm: calm,
                              onPick: pick,
                              onClose: () {
                                _closeList();
                                _focus.requestFocus();
                              },
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              // Read out to people who cannot see the flag.
              Semantics(
                liveRegion: true,
                label: nameOf(_flag),
                child: const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _numberRow(PhoneFieldTheme t, bool calm) {
    return Padding(
      padding: const EdgeInsets.only(left: 18, right: 24),
      child: Row(
        children: [
          _countryButton(t),
          const SizedBox(width: 10),
          Expanded(child: _numberInput(t, calm)),
          const SizedBox(width: 10),
          _Tick(on: _reading.complete, color: t.ok),
        ],
      ),
    );
  }

  /// The flag and the small arrow beside it are one button: it opens the list.
  Widget _countryButton(PhoneFieldTheme t) {
    final pole = widget.pole;
    return Semantics(
      button: true,
      expanded: _open,
      label: '${nameOf(_flag)}. Choose another country',
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: _toggleList,
          borderRadius: BorderRadius.circular(16),
          hoverColor: t.press,
          highlightColor: t.press,
          splashFactory: NoSplash.splashFactory,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 54,
            padding: EdgeInsets.only(left: pole ? 12 : 9, right: 10),
            decoration: BoxDecoration(
              color: _open ? t.press : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _flagView(),
                const SizedBox(width: 9),
                TweenAnimationBuilder<Color?>(
                  tween: ColorTween(end: _open ? t.ink : t.ink3),
                  duration: const Duration(milliseconds: 200),
                  builder: (context, color, _) => AnimatedRotation(
                    turns: _open ? .5 : 0,
                    duration: const Duration(milliseconds: 500),
                    curve: Curves.easeOutBack,
                    child: CustomPaint(
                      size: const Size(14, 14),
                      painter: _ChevronPainter(color ?? t.ink3),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The flag's place. The canvas is larger than the flag, so its waves and its shadow have room.
  Widget _flagView() {
    return SizedBox(
      width: kFlagW,
      height: kFlagH,
      child: Transform.translate(
        offset: widget.pole ? const Offset(2, -2) : Offset.zero,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (widget.pole)
              const Positioned(left: -4, top: -6, child: _Pole()),
            Positioned(
              left: -kPadL,
              top: -kPadT,
              width: kClothW,
              height: kClothH,
              child: IgnorePointer(
                // Nothing is seen of it until its first flag has loaded; then it appears softly.
                child: ValueListenableBuilder<bool>(
                  valueListenable: _cloth.loaded,
                  builder: (context, loaded, child) => AnimatedOpacity(
                    opacity: loaded ? 1 : 0,
                    duration: const Duration(milliseconds: 350),
                    child: child,
                  ),
                  child: RepaintBoundary(child: CustomPaint(painter: _painter)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The number. The real field is there for typing, selecting and screen readers, but its text and caret are
  /// clear: what is seen is drawn over it, character by character, so each can arrive, move and leave on its own.
  Widget _numberInput(PhoneFieldTheme t, bool calm) {
    final xs = _measure(_reading.text);
    final glyphs = _reading.glyphs;
    final selection = _input.selection;
    final at = selection.isValid ? math.min(selection.start, glyphs.length) : 0;
    final caretOn = _focused && selection.isValid && selection.isCollapsed;

    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        TextSelectionTheme(
          data: TextSelectionThemeData(
            cursorColor: Colors.transparent,
            selectionColor: t.accent.withValues(alpha: .2),
            selectionHandleColor: t.accent,
          ),
          child: Semantics(
            label: widget.label,
            textField: true,
            child: TextField(
              controller: _input,
              focusNode: _focus,
              keyboardType: TextInputType.phone,
              autofillHints: const [AutofillHints.telephoneNumber],
              autocorrect: false,
              enableSuggestions: false,
              expands: true,
              maxLines: null,
              textAlignVertical: TextAlignVertical.center,
              style: _style.copyWith(color: Colors.transparent),
              cursorColor: Colors.transparent,
              cursorWidth: 0,
              decoration: const InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
              inputFormatters: [TextInputFormatter.withFunction(_format)],
            ),
          ),
        ),
        IgnorePointer(
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned.fill(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AnimatedOpacity(
                    opacity: _reading.text.isEmpty ? 1 : 0,
                    duration: Duration(
                      milliseconds: _reading.text.isEmpty ? 300 : 160,
                    ),
                    child: AnimatedSlide(
                      offset: Offset(_reading.text.isEmpty ? 0 : .06, 0),
                      duration: Duration(
                        milliseconds: _reading.text.isEmpty ? 450 : 200,
                      ),
                      curve: kGlide,
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        style: _style.copyWith(color: t.ink3),
                      ),
                    ),
                  ),
                ),
              ),
              for (var i = 0; i < glyphs.length; i++)
                _glyph(glyphs[i], xs[i], t, calm),
              for (final ghost in _ghosts)
                _GhostView(
                  key: ValueKey('ghost${ghost.id}'),
                  ghost: ghost,
                  style: _style.copyWith(color: ghost.code ? t.ink2 : t.ink),
                  onDone: () {
                    if (mounted)
                      setState(
                        () => _ghosts.removeWhere((g) => g.id == ghost.id),
                      );
                  },
                ),
              AnimatedPositioned(
                duration: _jump || calm
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                curve: kSlide,
                left: xs[math.min(at, xs.length - 1)] + 1.5,
                top: (_rowH - 32) / 2,
                width: 2.5,
                height: 32,
                child: AnimatedOpacity(
                  opacity: caretOn ? 1 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: FadeTransition(
                    opacity: _beat,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: t.accent,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _glyph(Glyph glyph, double x, PhoneFieldTheme t, bool calm) {
    return AnimatedPositioned(
      key: ValueKey(glyph.key),
      duration: calm ? Duration.zero : const Duration(milliseconds: 460),
      curve: kGlide,
      left: x,
      top: 0,
      bottom: 0,
      child: _Pop(
        calm: calm,
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 400),
            style: _style.copyWith(color: glyph.code ? t.ink2 : t.ink),
            child: Text(glyph.char, softWrap: false),
          ),
        ),
      ),
    );
  }
}

/// A character arriving: it grows out of a blur, rising into place with a little spring.
class _Pop extends StatelessWidget {
  const _Pop({required this.calm, required this.child});
  final bool calm;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (calm) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 500),
      builder: (context, t, child) {
        final fade = Curves.easeOut.transform(math.min(1.0, t * 2.5));
        final spring = Curves.easeOutBack.transform(t);
        return Opacity(
          opacity: fade,
          child: Transform.translate(
            offset: Offset(0, 10 * (1 - spring)),
            child: Transform.scale(
              scale: .6 + .4 * spring,
              child: blurred(6 * (1 - fade), child!),
            ),
          ),
        );
      },
      child: child,
    );
  }
}

/// A character that is gone, fading away where it stood.
class _GhostView extends StatelessWidget {
  const _GhostView({
    super.key,
    required this.ghost,
    required this.style,
    required this.onDone,
  });
  final _Ghost ghost;
  final TextStyle style;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: ghost.x,
      top: 0,
      bottom: 0,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 180),
        curve: const Cubic(.4, 0, 1, 1),
        onEnd: onDone,
        builder: (context, t, _) => Opacity(
          opacity: 1 - t,
          child: Transform.translate(
            offset: Offset(0, 8 * t),
            child: Transform.scale(
              scale: 1 - .3 * t,
              child: blurred(
                6 * t,
                Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: 1,
                  child: Text(ghost.char, style: style, softWrap: false),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The number is whole: a tick draws itself at the end.
class _Tick extends StatelessWidget {
  const _Tick({required this.on, required this.color});
  final bool on;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: on ? 1 : 0),
      duration: Duration(milliseconds: on ? 520 : 160),
      curve: const Cubic(.3, .7, .2, 1),
      builder: (context, t, _) => CustomPaint(
        size: const Size(26, 26),
        painter: _TickPainter(t, color),
      ),
    );
  }
}

class _TickPainter extends CustomPainter {
  const _TickPainter(this.t, this.color);
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0) return;
    final progress = t > 1 ? 1.0 : t;
    final path = Path()
      ..moveTo(6.5, 13.6)
      ..lineTo(11, 18)
      ..lineTo(19.6, 8.2);
    final drawn = Path();
    for (final metric in path.computeMetrics()) {
      drawn.addPath(
        metric.extractPath(0, metric.length * progress),
        Offset.zero,
      );
    }
    canvas.drawPath(
      drawn,
      Paint()
        ..color = color.withValues(alpha: progress)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TickPainter old) => old.t != t || old.color != color;
}

class _ChevronPainter extends CustomPainter {
  const _ChevronPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..moveTo(3.5, 5.25)
        ..lineTo(7, 8.75)
        ..lineTo(10.5, 5.25),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_ChevronPainter old) => old.color != color;
}

class _Pole extends StatelessWidget {
  const _Pole();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 6,
      height: 56,
      child: Stack(
        clipBehavior: Clip.none,
        children: const [
          Positioned(
            left: 1.75,
            top: 5,
            width: 2.5,
            height: 50,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.all(Radius.circular(2)),
                gradient: LinearGradient(
                  colors: [
                    Color(0xFF4A4A52),
                    Color(0xFF7B7B85),
                    Color(0xFF2E2E33),
                  ],
                  stops: [0, .42, 1],
                ),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x3310101C),
                    blurRadius: 4,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            width: 6,
            height: 6,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  center: Alignment(-.28, -.4),
                  colors: [Color(0xFF9A9AA4), Color(0xFF2E2E33)],
                  stops: [0, .72],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
