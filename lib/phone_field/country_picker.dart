import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'phone.dart';
import '../core/theme/theme.dart';

const double _row = 46;

/// Names people look for that a country's own name does not contain.
const _also = {
  'TR': 'turkey',
  'US': 'usa america',
  'GB': 'uk great britain england scotland wales',
  'AE': 'uae emirates dubai',
  'RU': 'russia',
  'KR': 'korea',
  'KP': 'korea',
  'CZ': 'czech republic',
  'NL': 'holland',
  'CI': 'ivory coast',
  'MM': 'burma',
  'CD': 'dr congo',
  'HK': 'hong kong',
  'MO': 'macau',
  'VA': 'vatican',
  'PS': 'palestine',
  'SZ': 'swaziland',
  'MK': 'macedonia',
  'CV': 'cape verde',
  'TL': 'east timor',
};

/// Text as it is searched: no accents, no capitals, so "turk" finds Türkiye.
String _fold(String text) {
  const from = 'àáâãäåçèéêëìíîïñòóôõöùúûüý', to = 'aaaaaaceeeeiiiinooooouuuuy';
  final out = StringBuffer();
  for (final ch in text.toLowerCase().split('')) {
    final at = from.indexOf(ch);
    out.write(at < 0 ? ch : to[at]);
  }
  return out.toString();
}

class _Entry {
  _Entry(this.country, this.index) : find = _fold(country.name);
  final Country country;
  final int index;
  final String find;
}

final List<_Entry> _all = () {
  final sorted = [...kCountries]..sort((a, b) => a.name.compareTo(b.name));
  return [for (var i = 0; i < sorted.length; i++) _Entry(sorted[i], i)];
}();

/// The countries a search finds: by calling code if it is digits, otherwise by name, names that start with it first.
List<_Entry> _search(String query) {
  final text = _fold(query.trim());
  if (text.isEmpty) return _all;
  final digits = text.replaceAll(RegExp(r'\D'), '');

  if (digits.isNotEmpty && RegExp(r'^[+\d\s()-]+$').hasMatch(text)) {
    return _all
        .where(
          (e) =>
              e.country.dial.startsWith(digits) ||
              digits.startsWith(e.country.dial),
        )
        .toList()
      ..sort((a, b) {
        final byLength = a.country.dial.length - b.country.dial.length;
        return byLength != 0
            ? byLength
            : (a.country.begins != null ? 1 : 0) -
                  (b.country.begins != null ? 1 : 0);
      });
  }

  int rank(_Entry e) {
    if (e.find.startsWith(text)) return 0;
    if (e.find.contains(' $text')) return 1;
    if (e.find.contains(text)) return 2;
    final words = (_also[e.country.iso] ?? '').split(' ');
    if (e.country.iso.toLowerCase() == text ||
        words.any((w) => w.startsWith(text)))
      return 3;
    return 9;
  }

  final ranked =
      [for (final e in _all) (e, rank(e))].where((r) => r.$2 < 9).toList()
        ..sort((a, b) => a.$2 != b.$2 ? a.$2 - b.$2 : a.$1.index - b.$1.index);
  return [for (final r in ranked) r.$1];
}

/// The list a country is picked from: a search box and every country under it, each with its flag and calling
/// code. Arrow keys and the pointer move one highlight that glides from row to row; Enter or a tap picks.
class CountryPanel extends StatefulWidget {
  const CountryPanel({
    super.key,
    required this.chosen,
    required this.theme,
    required this.calm,
    required this.onPick,
    required this.onClose,
  });

  final String? chosen;
  final PhoneFieldTheme theme;

  /// Reduced motion: nothing arrives, it is just there.
  final bool calm;
  final ValueChanged<String> onPick;
  final VoidCallback onClose;

  @override
  State<CountryPanel> createState() => _CountryPanelState();
}

class _CountryPanelState extends State<CountryPanel> {
  final _query = TextEditingController();
  late final int _top;
  late final ScrollController _scroll;
  late int _active;
  List<_Entry> _found = _all;
  late bool _arriving = !widget.calm;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // It opens on the country that is chosen, a little way down the window so the ones before it can be seen too.
    final first = math.max(
      0,
      _all.indexWhere((e) => e.country.iso == widget.chosen),
    );
    _active = first;
    _top = math.max(0, first - 2);
    _scroll = ScrollController(initialScrollOffset: _top * _row);
    _timer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _arriving = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Moves the highlight and keeps it inside the window.
  void _go(int to) {
    if (_found.isEmpty) return;
    final next = to.clamp(0, _found.length - 1).toInt();
    setState(() => _active = next);
    final view = _scroll.position.viewportDimension, offset = _scroll.offset;
    if (next * _row < offset) {
      _scroll.jumpTo(next * _row);
    } else if ((next + 1) * _row > offset + view) {
      _scroll.jumpTo((next + 1) * _row - view);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent)
      return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      _go(_active + 1);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _go(_active - 1);
    } else if (key == LogicalKeyboardKey.pageDown) {
      _go(_active + 5);
    } else if (key == LogicalKeyboardKey.pageUp) {
      _go(_active - 5);
    } else if (key == LogicalKeyboardKey.escape ||
        key == LogicalKeyboardKey.tab) {
      widget.onClose();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _pickActive() {
    if (_found.isNotEmpty)
      widget.onPick(_found[math.min(_active, _found.length - 1)].country.iso);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    return DefaultTextStyle(
      style: TextStyle(
        fontSize: 15,
        height: 1,
        letterSpacing: -.1,
        color: t.ink,
        fontWeight: FontWeight.w400,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Arrive(
              play: _arriving,
              delay: const Duration(milliseconds: 50),
              child: _searchBox(t),
            ),
            const SizedBox(height: 8),
            SizedBox(height: 256, child: _list(t)),
          ],
        ),
      ),
    );
  }

  Widget _searchBox(PhoneFieldTheme t) {
    return Container(
      height: _row,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: t.lift,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 18, color: t.ink3),
          const SizedBox(width: 10),
          Expanded(
            child: Focus(
              onKeyEvent: _onKey,
              child: TextField(
                controller: _query,
                autofocus: true,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.search,
                style: TextStyle(
                  fontSize: 15,
                  color: t.ink,
                  letterSpacing: -.1,
                ),
                cursorColor: t.accent,
                decoration: InputDecoration.collapsed(
                  hintText: 'Search countries',
                  hintStyle: TextStyle(
                    fontSize: 15,
                    color: t.ink3,
                    letterSpacing: -.1,
                  ),
                ),
                onChanged: (value) {
                  setState(() {
                    _found = _search(value);
                    _active = 0;
                  });
                  if (_scroll.hasClients) _scroll.jumpTo(0);
                },
                onSubmitted: (_) => _pickActive(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(PhoneFieldTheme t) {
    if (_found.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 22),
        child: Align(
          alignment: Alignment.topLeft,
          child: Text(
            'No country by that name',
            style: TextStyle(color: t.ink3),
          ),
        ),
      );
    }
    final active = math.min(_active, _found.length - 1);
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      // The last row in sight fades out, which says there is more below.
      shaderCallback: (rect) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.black, Colors.black, Colors.transparent],
        stops: [0, .88, 1],
      ).createShader(rect),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          children: [
            // One highlight for the whole list: it glides to the row the pointer or the arrow keys are on.
            Align(
              alignment: Alignment.topLeft,
              child: _Arrive(
                play: _arriving,
                delay: const Duration(milliseconds: 160),
                child: AnimatedBuilder(
                  animation: _scroll,
                  builder: (context, _) => TweenAnimationBuilder<double>(
                    tween: Tween(end: active * _row),
                    duration: widget.calm
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    curve: kSlide,
                    builder: (context, y, _) {
                      final offset = _scroll.hasClients
                          ? _scroll.offset
                          : _top * _row;
                      return Transform.translate(
                        offset: Offset(0, y - offset),
                        child: Container(
                          height: _row,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: t.lift,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x0D10101C),
                                blurRadius: 2,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
            ListView.builder(
              controller: _scroll,
              itemExtent: _row,
              padding: const EdgeInsets.only(bottom: 26),
              itemCount: _found.length,
              itemBuilder: (context, i) => _option(t, i),
            ),
          ],
        ),
      ),
    );
  }

  Widget _option(PhoneFieldTheme t, int i) {
    final country = _found[i].country;
    final chosen = country.iso == widget.chosen;
    Widget row = MouseRegion(
      onEnter: (_) {
        if (_active != i) setState(() => _active = i);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _active = i),
        onTap: () => widget.onPick(country.iso),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              _FlagThumb(iso: country.iso),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  country.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(height: 1.3),
                ),
              ),
              const SizedBox(width: 8),
              Text('+${country.dial}', style: TextStyle(color: t.ink2)),
              if (chosen) ...[
                const SizedBox(width: 10),
                Icon(Icons.check_rounded, size: 16, color: t.ink),
              ],
            ],
          ),
        ),
      ),
    );
    // Only the rows in sight at the start arrive one after another: every country at once would stutter.
    if (i >= _top && i < _top + 7) {
      row = _Arrive(
        play: _arriving,
        delay: Duration(milliseconds: 100 + (i - _top) * 28),
        child: row,
      );
    }
    return KeyedSubtree(key: ValueKey(country.iso), child: row);
  }
}

class _FlagThumb extends StatelessWidget {
  const _FlagThumb({required this.iso});
  final String iso;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        boxShadow: const [
          BoxShadow(color: Color(0x2410101C), spreadRadius: .5),
          BoxShadow(
            color: Color(0x1A10101C),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SvgPicture.asset(
          flagAsset(iso),
          width: 28,
          height: 21,
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}

/// Fades up out of a blur after [delay]. With [play] false it is simply there.
class _Arrive extends StatefulWidget {
  const _Arrive({required this.play, required this.delay, required this.child});
  final bool play;
  final Duration delay;
  final Widget child;

  @override
  State<_Arrive> createState() => _ArriveState();
}

class _ArriveState extends State<_Arrive> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
    value: widget.play ? 0 : 1,
  );
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.play)
      _timer = Timer(widget.delay, () => mounted ? _c.forward() : null);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(_c.value);
        if (t >= 1) return child!;
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 10 * (1 - t)),
            child: Transform.scale(
              scale: .98 + .02 * t,
              child: blurred(6 * (1 - t), child!),
            ),
          ),
        );
      },
    );
  }
}
