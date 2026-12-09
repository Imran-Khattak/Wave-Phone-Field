import 'dart:math' as math;

import '../core/data/countries.dart';

class Country {
  const Country({
    required this.iso,
    required this.name,
    required this.dial,
    required this.grouping,
    required this.sizes,
    this.begins,
  });

  /// ISO 3166 code, such as "TR".
  final String iso;
  final String name;

  /// Calling code without the plus, such as "90".
  final String dial;

  /// How a number is grouped after the calling code, "#" being a digit.
  final String grouping;

  /// How many digits a whole number can have after the calling code.
  final List<int> sizes;

  /// What its numbers begin with, for a country that shares its calling code with a larger one.
  final RegExp? begins;
}

/// One character of the number as it is shown. Its key stays the same while the character only moves.
class Glyph {
  const Glyph(this.key, this.char, {this.code = false, this.digit = false});
  final String key;
  final String char;

  /// The plus and the calling code, once the country is known.
  final bool code;
  final bool digit;
}

class Reading {
  const Reading({
    required this.digits,
    required this.country,
    required this.dropped,
    required this.glyphs,
    required this.text,
    required this.complete,
  });

  /// Every digit typed, calling code first.
  final String digits;
  final Country? country;

  /// How many digits at the front of what was typed were not part of the number and were left out.
  final int dropped;
  final List<Glyph> glyphs;
  final String text;

  /// The number has as many digits as a number of this country has.
  final bool complete;
}

const _longest = 15;

int _count(String grouping) => '#'.allMatches(grouping).length;

/// Countries by calling code, the one a shared code mainly belongs to first.
final Map<String, List<Country>> _plans = () {
  final plans = <String, List<Country>>{};
  for (final r in kCountryRows) {
    plans
        .putIfAbsent(r.dial, () => [])
        .add(
          Country(
            iso: r.iso,
            name: r.name,
            dial: r.dial,
            grouping: r.grouping,
            sizes: r.sizes ?? [_count(r.grouping)],
            begins: r.begins == null ? null : RegExp('^(?:${r.begins})'),
          ),
        );
  }
  return plans;
}();

final List<Country> kCountries = [for (final list in _plans.values) ...list];
final Map<String, Country> kByIso = {for (final c in kCountries) c.iso: c};

String nameOf(String iso) => kByIso[iso]?.name ?? iso;

/// The country a number belongs to, from its first digits. No calling code begins another, so the first that fits
/// is the one. Where countries share a code the number's own beginning decides, then [pin], then the main country.
Country? _countryOf(String digits, String? pin) {
  for (var size = 1; size <= 3 && size <= digits.length; size++) {
    final list = _plans[digits.substring(0, size)];
    if (list == null) continue;
    final national = digits.substring(size);
    for (final c in list) {
      if (c.begins?.hasMatch(national) ?? false) return c;
    }
    return list.firstWhere((c) => c.iso == pin, orElse: () => list.first);
  }
  return null;
}

/// Reads what has been typed: whose number it is and how it is written out.
/// A leading home-dialling 0 (or 1 in North America) is dropped, and "00" after a calling code restarts the number.
Reading read(String typed, {bool plus = false, String? pin}) {
  var digits = typed.replaceAll(RegExp(r'\D'), '');
  digits = digits.substring(0, math.min(digits.length, _longest + 3));
  var country = _countryOf(digits, pin);
  var dropped = 0;

  if (country != null) {
    final national = digits.substring(country.dial.length);
    if (national.startsWith('00')) {
      dropped = country.dial.length + 2;
      digits = national.substring(2);
      country = _countryOf(digits, pin);
    } else if (national.length > 1 &&
        (country.dial == '1'
            ? RegExp(r'^[01]').hasMatch(national)
            : national[0] == '0' && kHomeZero.contains(country.iso))) {
      dropped = 1;
      digits = country.dial + national.substring(1);
      country = _countryOf(digits, pin);
    }
  }

  digits = digits.substring(0, math.min(digits.length, _longest));
  if (country != null) {
    digits = digits.substring(
      0,
      math.min(
        digits.length,
        country.dial.length + country.sizes.reduce(math.max),
      ),
    );
  }

  final split = math.min(country?.dial.length ?? digits.length, digits.length);
  final national = digits.substring(split);
  final glyphs = <Glyph>[];
  if (digits.isNotEmpty || plus)
    glyphs.add(Glyph('+', '+', code: country != null));
  for (var i = 0; i < split; i++) {
    glyphs.add(Glyph('d$i', digits[i], code: country != null, digit: true));
  }

  if (country != null && national.isNotEmpty) {
    glyphs.add(Glyph('m$split:0', ' '));
    // Digits go into the grouping one by one; a space or a bracket is only written once a digit follows it.
    var used = 0, marks = 1;
    for (final char in country.grouping.split('')) {
      if (used >= national.length) break;
      if (char == '#') {
        glyphs.add(Glyph('d${split + used}', national[used], digit: true));
        used++;
        marks = 0;
      } else {
        glyphs.add(Glyph('m${split + used}:${marks++}', char));
      }
    }
    // A number longer than the grouping runs on in the last group.
    for (; used < national.length; used++) {
      glyphs.add(Glyph('d${split + used}', national[used], digit: true));
    }
  }

  return Reading(
    digits: digits,
    country: country,
    dropped: dropped,
    glyphs: glyphs,
    text: glyphs.map((g) => g.char).join(),
    complete: country != null && country.sizes.contains(national.length),
  );
}

/// Countries a number starting like this may still turn out to be from, so their flags can be loaded ahead.
List<String> maybe(String digits) => [
  for (final entry in _plans.entries)
    if (entry.key.startsWith(digits)) entry.value.first.iso,
].take(12).toList();

/// Where the caret stands in the text when [before] digits are in front of it: right after the last of them,
/// or, when [ahead], right in front of the next one (after a forward delete).
int caretAfter(
  List<Glyph> glyphs,
  int before,
  bool pastPlus, [
  bool ahead = false,
]) {
  if (before <= 0 && !ahead) return pastPlus && glyphs.isNotEmpty ? 1 : 0;
  var seen = 0;
  for (var i = 0; i < glyphs.length; i++) {
    if (!glyphs[i].digit) continue;
    if (ahead && seen == before) return i;
    if (++seen == before && !ahead) return i + 1;
  }
  return glyphs.length;
}
