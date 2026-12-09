import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The flag's size, and the room the canvas keeps around it for its waves, in logical pixels.
const double kFlagW = 48,
    kFlagH = 36,
    kPadL = 12,
    kPadT = 15,
    kPadR = 18,
    kPadB = 15;
const double kClothW = kPadL + kFlagW + kPadR, kClothH = kPadT + kFlagH + kPadB;

// ── Mesh ────────────────────────────────────────────────────────────────────────────────────────────────────
const int _cols = 46, _rows = 22;
const int _vw = _cols + 1, _vh = _rows + 1, _count = _vw * _vh;

// ── Look ────────────────────────────────────────────────────────────────────────────────────────────────────
/// Cloth that comes forward is seen a little higher and to the left.
const _lift = .74, _shift = -.1;

/// How far the free end hangs, and how much longer the cloth is cut so a waving flag still fills its place.
const _sag = .05, _slack = 1.08;

/// Three waves from pole to free end: [waves along the cloth, turns a second, steepest slope, lag at the bottom edge, start].
const _waves = [
  [1.18, .58, .58, .9, 0.0],
  [2.15, 1.0, .15, -.8, 1.3],
  [.5, .23, .13, .4, 4.1],
];

/// How much of a wave there is at the pole, where the cloth is held.
const _held = .3;

// ── A new flag blown in ─────────────────────────────────────────────────────────────────────────────────────
const _from = -.46,
    _to = 1.56,
    _blow = 1.05,
    _band = .24,
    _swell = .3,
    _width = .26,
    _drift = .07,
    _lean = .22;

// ── Wind ────────────────────────────────────────────────────────────────────────────────────────────────────
const _flapGain = .5, _keyGain = .5, _rise = .09, _calm = .7;

// ── A key press rolls a swell along the cloth ──────────────────────────────────────────────────────────────
const _rollFrom = -.3,
    _rollTo = 1.9,
    _rollRun = 1.3,
    _rollWidth = .4,
    _rollWaves = 1.15;
const _rollSteep = .5, _rollMost = .72, _rollRise = .16, _rollOut = .5;
const _apart = .16, _soon = .075, _steepest = 1.15;

final List<double> _light = () {
  const v = [-.44, -.6, .67];
  final n = math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);
  return [for (final c in v) c / n];
}();

final Uint16List _indices = () {
  final index = Uint16List(_cols * _rows * 6);
  var n = 0;
  for (var j = 0; j < _rows; j++) {
    for (var i = 0; i < _cols; i++) {
      final a = j * _vw + i, b = a + 1, c = a + _vw, d = c + 1;
      index.setAll(n, [a, c, b, b, c, d]);
      n += 6;
    }
  }
  return index;
}();

double _clamp(double x, double low, double high) =>
    x < low ? low : (x > high ? high : x);

double _tanh(double x) {
  final e = math.exp(2 * _clamp(x, -20, 20));
  return (e - 1) / (e + 1);
}

double _smoothstep(double a, double b, double x) {
  final t = _clamp((x - a) / (b - a), 0, 1);
  return t * t * (3 - 2 * t);
}

/// How far a front has got past a point: 0 ahead of it, 1 well behind it.
double _behind(double at, double front) {
  final k = _clamp(.5 - (at - front) / (_band * 2), 0, 1);
  return k * k * k * (k * (k * 6 - 15) + 10);
}

/// Where a flag's front is, [age] seconds after it set off: slow away from the pole, slow to arrive.
double _frontAt(double age) {
  final t = _clamp(age / _blow, 0, 1);
  final eased = t < .5
      ? 4 * t * t * t
      : 1 - math.pow(-2 * t + 2, 3).toDouble() / 2;
  return _from + (_to - _from) * eased;
}

class _Tex {
  _Tex(this.image)
    : w = image.width.toDouble(),
      h = image.height.toDouble(),
      shader = ui.ImageShader(
        image,
        TileMode.clamp,
        TileMode.clamp,
        Matrix4.identity().storage,
        filterQuality: FilterQuality.medium,
      );
  final ui.Image image;
  final double w, h;
  final ui.ImageShader shader;
}

/// A flag on the cloth. All but the first are still being blown in: [age] is how many seconds ago that began.
class _Layer {
  _Layer(this.tex, this.age);
  final _Tex tex;
  double age;
}

class _Roll {
  _Roll(this.steep);
  final double steep;
  double at = _rollFrom, age = 0, now = 0;
}

class Cloth extends ChangeNotifier {
  Cloth(this.assetOf, {String? first}) : _want = first {
    _init();
  }

  final String Function(String iso) assetOf;

  /// True once the first flag has loaded, so the page can let it appear softly.
  final ValueNotifier<bool> loaded = ValueNotifier(false);

  /// Reduced motion: no waves at all.
  bool still = false;

  Ticker? _ticker;
  Duration _last = Duration.zero;
  bool _disposed = false;
  String? _want;
  int _ticket = 0;

  double _wind = 0, _gust = 0, _flap = 0, _train = 0, _since = 1;
  final _phase = [for (final w in _waves) w[4]];
  final _rolls = <_Roll>[];
  final _layers = <_Layer>[];
  final _textures = <String, Future<_Tex>>{};

  // Reused every frame.
  final _pts = Float32List(_count * 3);
  final _pos = Float32List(_count * 2);
  final _normal = Float32List(_count * 3);
  final _dark = Float32List(_count);
  final _shine = Float32List(_count);
  final _uv = Float32List(_count * 2);
  final _colors = Int32List(_count);
  final _k = List.generate(4, (_) => Float32List(_count));

  final _shadowFar = Paint()
    ..color = const Color.fromRGBO(16, 16, 28, .27)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.5);
  final _shadowNear = Paint()
    ..color = const Color.fromRGBO(16, 16, 28, .22)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1);

  void start(TickerProvider vsync) {
    _ticker ??= vsync.createTicker(_onTick)..start();
  }

  // ── Flags ─────────────────────────────────────────────────────────────────────────────────────────────────
  Future<void> _init() async {
    _textures[''] = _makePlain();
    try {
      _begin(await _texture(_want ?? ''));
    } catch (_) {
      _begin(await _texture(''));
    }
  }

  void _begin(_Tex tex) {
    if (_disposed || _layers.isNotEmpty) return;
    _layers.add(_Layer(tex, _blow));
    loaded.value = true;
  }

  /// Blows another flag in, or with no country, plain cloth.
  Future<void> show(String? iso) async {
    if (iso == _want) return;
    _want = iso;
    final ticket = ++_ticket;
    try {
      final tex = await _texture(iso ?? '');
      if (ticket != _ticket || _disposed) return;
      if (_layers.isEmpty) return _begin(tex);
      // More than four flags at once cannot be drawn; the oldest is taken as arrived.
      if (_layers.length == 4) _layers.removeAt(0);
      _layers.add(_Layer(tex, 0));
      _stir(.6);
    } catch (_) {}
  }

  /// Has a flag ready before it is needed, so its gust starts the moment its number is typed.
  void ready(String iso) => _texture(iso).then((_) {}, onError: (_) {});

  Future<_Tex> _texture(String iso) {
    final made = _textures[iso] ??= _load(iso);
    made.then((_) {}, onError: (_) => _textures.remove(iso));
    return made;
  }

  Future<_Tex> _makePlain() async {
    final recorder = ui.PictureRecorder();
    Canvas(
      recorder,
    ).drawRect(const Rect.fromLTWH(0, 0, 1, 1), Paint()..color = Colors.white);
    return _Tex(await recorder.endRecording().toImage(1, 1));
  }

  Future<_Tex> _load(String iso) async {
    const w = 384, h = 288;
    final info = await vg.loadPicture(SvgAssetLoader(assetOf(iso)), null);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(w / info.size.width, h / info.size.height);
    canvas.drawPicture(info.picture);
    final image = await recorder.endRecording().toImage(w, h);
    info.picture.dispose();
    return _Tex(image);
  }

  // ── Wind ──────────────────────────────────────────────────────────────────────────────────────────────────
  void _stir(double amount) => _wind = math.min(1.0, _wind + amount);

  /// A key was pressed: a swell rolls along the cloth and the air is stirred.
  void tap([double amount = 1]) {
    final soon = _since < _soon;
    amount *= math.min(1.0, _since / _apart);
    _since = 0;
    if (!soon) _rolls.add(_Roll(_rollSteep * amount));
    if (_rolls.length > 12) _rolls.removeAt(0);
    _stir(_keyGain * amount);
  }

  // ── Time ──────────────────────────────────────────────────────────────────────────────────────────────────
  void _onTick(Duration now) {
    final dt = _last == Duration.zero
        ? 1 / 60
        : math.min(.05, (now - _last).inMicroseconds / 1e6);
    _last = now;
    _step(dt);
    notifyListeners();
  }

  void _step(double dt) {
    // The wind is followed twice over, so the cloth starts to swell softly and not with a jerk.
    final near = 1 - math.exp(-dt / _rise);
    _wind *= math.exp(-dt / _calm);
    _gust += (_wind - _gust) * near;
    _flap += (_gust - _flap) * near;
    _since += dt;
    _train += dt * _rollRun * _rollWaves * math.pi * 2;
    for (var k = 0; k < _waves.length; k++) {
      _phase[k] += dt * _waves[k][1] * math.pi * 2;
    }
    for (final roll in _rolls) {
      roll.at += dt * _rollRun;
      roll.age += dt;
      final rise = math.min(1.0, roll.age / _rollRise);
      final out = _clamp((_rollTo - roll.at) / _rollOut, 0, 1);
      roll.now =
          roll.steep * rise * rise * (3 - 2 * rise) * out * out * (3 - 2 * out);
    }
    _rolls.removeWhere((r) => r.at >= _rollTo);
    for (var i = 1; i < _layers.length; i++) {
      _layers[i].age += dt;
    }
    // A flag blown all the way across is the cloth now; what was under it is gone.
    while (_layers.length > 1 && _layers[1].age >= _blow) {
      _layers.removeAt(0);
    }
  }

  // ── Shape ─────────────────────────────────────────────────────────────────────────────────────────────────
  /// How steeply the cloth runs toward the eye at a point: [s] along it from the pole, [v] down it.
  double _slope(double s, double v, double gain) {
    final hold = _clamp(s, 0, 1);
    final free = _held + (1 - _held) * hold * hold * (3 - 2 * hold);
    var slope = 0.0;
    for (var k = 0; k < _waves.length; k++) {
      final w = _waves[k];
      slope += w[2] * math.sin(math.pi * 2 * w[0] * s - _phase[k] + w[3] * v);
    }
    slope *= gain * free * (.92 + .16 * v);

    // The swell under a front: one low hump, strongest while the front is in the middle of the cloth.
    for (var i = 1; i < _layers.length; i++) {
      final u = (s + _lean * (v - .5) - _frontAt(_layers[i].age)) / _width;
      slope -=
          _swell *
          math.sin(math.pi * math.min(1.0, _layers[i].age / _blow)) *
          (.4 + .6 * hold) *
          1.6487 *
          u *
          math.exp(-u * u / 2);
    }

    if (_rolls.isNotEmpty) {
      final at = s + _lean * (v - .5);
      var swell = 0.0;
      for (final roll in _rolls) {
        final u = (at - roll.at) / _rollWidth;
        swell += roll.now * math.exp(-u * u / 2);
      }
      slope +=
          _rollMost *
          _tanh(swell / _rollMost) *
          (.45 + .55 * hold) *
          math.sin(math.pi * 2 * _rollWaves * at - _train);
    }
    return _steepest * _tanh(slope / _steepest);
  }

  void _buildMesh() {
    final gain = still ? 0.0 : 1 + _flapGain * _flap;

    // Each row is walked from the pole outward. The cloth does not stretch, so where it runs toward the eye it
    // covers less ground: a steep wave pulls the free end in.
    for (var j = 0; j < _vh; j++) {
      final v = j / _rows;
      var x = 0.0, z = 0.0, before = 0.0;
      for (var i = 0; i < _vw; i++) {
        final s = i / _cols, n = (j * _vw + i) * 3;
        if (s <= 0) {
          _pts[n] = 0;
          _pts[n + 1] = v * kFlagH;
          _pts[n + 2] = 0;
          continue;
        }
        final slope = still ? 0.0 : _slope((before + s) / 2, v, gain);
        final step = (s - before) * kFlagW * (still ? 1 : _slack);
        x += step * math.cos(slope);
        z += step * math.sin(slope);
        before = s;
        final hang = math.min(1.0, s);
        _pts[n] = x;
        _pts[n + 1] =
            v * kFlagH +
            (still ? 0 : _sag * kFlagH * hang * hang * (1 - .4 * v));
        _pts[n + 2] = z;
      }
    }

    for (var j = 0; j < _vh; j++) {
      for (var i = 0; i < _vw; i++) {
        final int idx = j * _vw + i, n = idx * 3;
        // Neighbours to the left, right, above and below (the edge uses itself).
        final int left = i > 0 ? i - 1 : 0, right = i < _cols ? i + 1 : _cols;
        final int up = j > 0 ? j - 1 : 0, down = j < _rows ? j + 1 : _rows;
        final int l = (j * _vw + left) * 3, r = (j * _vw + right) * 3;
        final int u = (up * _vw + i) * 3, d = (down * _vw + i) * 3;
        final ax = _pts[r] - _pts[l],
            ay = _pts[r + 1] - _pts[l + 1],
            az = _pts[r + 2] - _pts[l + 2];
        final bx = _pts[d] - _pts[u],
            by = _pts[d + 1] - _pts[u + 1],
            bz = _pts[d + 2] - _pts[u + 2];
        final nx = ay * bz - az * by,
            ny = az * bx - ax * bz,
            nz = ax * by - ay * bx;
        final size = math.sqrt(nx * nx + ny * ny + nz * nz);
        final inv = size == 0 ? 1.0 : 1 / size;
        _normal[n] = nx * inv;
        _normal[n + 1] = ny * inv;
        _normal[n + 2] = nz * inv;
        _pos[idx * 2] = kPadL + _pts[n] + _pts[n + 2] * _shift;
        _pos[idx * 2 + 1] = kPadT + _pts[n + 1] - _pts[n + 2] * _lift;
      }
    }
  }

  /// Per vertex: how far each front has got, how dark the cloth is where it turns away, and how much it shines.
  void _buildLight() {
    final layers = _layers.length;
    for (var i = 1; i < layers; i++) {
      final front = _frontAt(_layers[i].age);
      for (var j = 0; j < _vh; j++) {
        for (var c = 0; c < _vw; c++) {
          _k[i][j * _vw + c] = _behind(
            c / _cols + _lean * (j / _rows - .5),
            front,
          );
        }
      }
    }
    for (var idx = 0; idx < _count; idx++) {
      var changing = 0.0;
      for (var i = 1; i < layers; i++) {
        changing = math.max(changing, _k[i][idx] * (1 - _k[i][idx]) * 4);
      }
      final n = idx * 3;
      final turn =
          _normal[n] * _light[0] +
          _normal[n + 1] * _light[1] +
          _normal[n + 2] * _light[2] -
          _light[2];
      _dark[idx] = 1 - .5 * (1 - math.exp(2.4 * math.min(turn, 0.0)));
      _shine[idx] = .2 * _smoothstep(0, .34, turn) + .1 * changing;
    }
  }

  Path _outline() {
    final path = Path()..moveTo(_pos[0], _pos[1]);
    void to(int j, int i) =>
        path.lineTo(_pos[(j * _vw + i) * 2], _pos[(j * _vw + i) * 2 + 1]);
    for (var i = 1; i < _vw; i++) {
      to(0, i);
    }
    for (var j = 1; j < _vh; j++) {
      to(j, _cols);
    }
    for (var i = _cols - 1; i >= 0; i--) {
      to(_rows, i);
    }
    for (var j = _rows - 1; j > 0; j--) {
      to(j, 0);
    }
    return path..close();
  }

  // ── Painting ──────────────────────────────────────────────────────────────────────────────────────────────
  void paint(Canvas canvas) {
    if (_layers.isEmpty) return;
    _buildMesh();
    _buildLight();

    final outline = _outline();
    canvas.drawPath(outline.shift(const Offset(0, 6)), _shadowFar);
    canvas.drawPath(outline.shift(const Offset(0, 1)), _shadowNear);

    final count = _layers.length;
    for (var li = 0; li < count; li++) {
      final tex = _layers[li].tex;
      var visible = li == 0;
      for (var idx = 0; idx < _count; idx++) {
        final u = (idx % _vw) / _cols, v = (idx ~/ _vw) / _rows;
        final alpha = li == 0 ? 1.0 : _k[li][idx];
        // The old colours drift on toward the free end while the new ones drift in from the pole.
        final by = li == 0
            ? -(count > 1 ? _k[1][idx] : 0.0)
            : 1 - _k[li][idx] - (li + 1 < count ? _k[li + 1][idx] : 0.0);
        _uv[idx * 2] = _clamp(u + by * _drift, 0, 1) * tex.w;
        _uv[idx * 2 + 1] = v * tex.h;
        final g = (_dark[idx] * 255).round();
        _colors[idx] = ((alpha * 255).round() << 24) | (g << 16) | (g << 8) | g;
        if (alpha > .001) visible = true;
      }
      if (!visible) continue;
      final vertices = ui.Vertices.raw(
        ui.VertexMode.triangles,
        _pos,
        textureCoordinates: _uv,
        colors: _colors,
        indices: _indices,
      );
      canvas.drawVertices(
        vertices,
        BlendMode.modulate,
        Paint()..shader = tex.shader,
      );
      vertices.dispose();
    }

    // A soft shine where the cloth faces the light and where its colours change: white laid over the top.
    for (var idx = 0; idx < _count; idx++) {
      _colors[idx] =
          ((_clamp(_shine[idx], 0, 1) * 255).round() << 24) | 0xFFFFFF;
    }
    final glow = ui.Vertices.raw(
      ui.VertexMode.triangles,
      _pos,
      colors: _colors,
      indices: _indices,
    );
    canvas.drawVertices(glow, BlendMode.srcOver, Paint());
    glow.dispose();
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.dispose();
    for (final made in _textures.values) {
      made.then((tex) => tex.image.dispose(), onError: (_) {});
    }
    _textures.clear();
    _layers.clear();
    loaded.dispose();
    super.dispose();
  }
}

/// Paints a [Cloth] every time it moves.
class ClothPainter extends CustomPainter {
  ClothPainter(this.cloth) : super(repaint: cloth);
  final Cloth cloth;

  @override
  void paint(Canvas canvas, Size size) => cloth.paint(canvas);

  @override
  bool shouldRepaint(ClothPainter old) => old.cloth != cloth;
}
