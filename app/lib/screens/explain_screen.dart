import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';

/// The project explained step by step, for someone seeing it for the first time:
/// the spacecraft, how a model spots an anomaly, what the models look like, and how they did.
class ExplainScreen extends StatelessWidget {
  const ExplainScreen({super.key, required this.api});
  final Api api;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 700;
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text('THE PROJECT IN FOUR STEPS', style: consoleLabel(color: kSignal, size: 10.5)),
      const SizedBox(height: 8),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Text(
          'Two NASA spacecraft send back thousands of sensor readings. We teach four models what normal '
          'readings look like, so they can point at the moments when something went wrong.',
          style: TextStyle(fontFamily: kFontDisplay, fontSize: narrow ? 17 : 22, fontWeight: FontWeight.w600, height: 1.3),
        ),
      ),
      const SizedBox(height: 22),
      const _Step(n: 1, title: 'Where the data comes from'),
      const SizedBox(height: 10),
      LayoutBuilder(builder: (context, c) {
        const smap = _SpacecraftCard(
          name: 'SMAP satellite',
          prefix: 'smap',
          subtitle: 'Soil Moisture Active Passive · Earth orbit · launched 2015',
          channels: 55,
          parts: [
            ('6 m mesh antenna', 'spins about 14.6 times a minute; radar and radiometer measure soil moisture'),
            ('Gold body', 'thermal blanket that keeps the electronics at a safe temperature'),
            ('Solar array', 'powers the spacecraft'),
          ],
        );
        const msl = _SpacecraftCard(
          name: 'Curiosity rover',
          prefix: 'msl',
          subtitle: 'Mars Science Laboratory · on Mars since 2012',
          channels: 27,
          parts: [
            ('Mast', 'Mastcam colour cameras and the ChemCam laser'),
            ('Six wheels', 'rocker-bogie suspension climbs over rocks'),
            ('RTG at the back', 'nuclear power source'),
            ('Robotic arm', 'drill, microscope and spectrometer'),
          ],
        );
        // side by side when there is room, stacked on phones
        if (c.maxWidth < 640) {
          return const Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [smap, SizedBox(height: 12), msl]);
        }
        return const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: smap),
          SizedBox(width: 12),
          Expanded(child: msl),
        ]);
      }),
      const SizedBox(height: 8),
      Text('3D models made in Blender. Shapes are simplified. Drag a spacecraft to turn it.',
          style: readout(size: 11, color: kInkFaint)),
      const SizedBox(height: 26),
      const _Step(n: 2, title: 'How a model spots an anomaly'),
      const SizedBox(height: 10),
      _WindowDemo(api: api),
      const SizedBox(height: 26),
      const _Step(n: 3, title: 'What the four models look like inside'),
      const SizedBox(height: 10),
      const _ModelGallery(),
      const SizedBox(height: 26),
      const _Step(n: 4, title: 'How well each model did'),
      const SizedBox(height: 10),
      _FoundVsMissed(api: api),
    ]);
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.n, required this.title});
  final int n;
  final String title;

  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: kSignalSoft, border: Border.all(color: kSignal.withValues(alpha: 0.5))),
          child: Text('$n', style: readout(size: 12, color: kSignal)),
        ),
        const SizedBox(width: 12),
        Text(title.toUpperCase(), style: consoleLabel(color: kInk, size: 12, weight: FontWeight.w600)),
        const SizedBox(width: 12),
        const Expanded(child: SeamRule()),
      ]);
}

// =============================================================================
// 1. Spacecraft turntables (36 Blender renders, 10° apart)

const _kFrames = 36;
const _kRenderBg = Color(0xFF0B0E15); // the renders' background

class _SpacecraftCard extends StatelessWidget {
  const _SpacecraftCard(
      {required this.name, required this.prefix, required this.subtitle, required this.channels, required this.parts});
  final String name;
  final String prefix;
  final String subtitle;
  final int channels;
  final List<(String, String)> parts;

  @override
  Widget build(BuildContext context) => SectionCard(
          title: name,
          icon: Icons.view_in_ar,
          evidence: const [Evidence.nasa],
          trailing: Tag('$channels channels', color: kObserved),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(subtitle, style: readout(size: 11.5, color: kInkDim)),
            const SizedBox(height: 10),
            AspectRatio(aspectRatio: 1, child: _Turntable(prefix: prefix)),
            const SizedBox(height: 12),
            for (final (part, what) in parts)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Padding(padding: EdgeInsets.only(top: 5), child: LedDot(color: kSignal, size: 5)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text.rich(TextSpan(children: [
                      TextSpan(text: '$part  ', style: const TextStyle(color: kInk, fontWeight: FontWeight.w600)),
                      TextSpan(text: what),
                    ]), style: const TextStyle(fontSize: 12.5, color: kInkDim, height: 1.4)),
                  ),
                ]),
              ),
          ]),
      );
}

/// Spins on its own; drag sideways to turn it by hand.
class _Turntable extends StatefulWidget {
  const _Turntable({required this.prefix});
  final String prefix;

  @override
  State<_Turntable> createState() => _TurntableState();
}

class _TurntableState extends State<_Turntable> with SingleTickerProviderStateMixin {
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat();
  double _manual = 0; // frames turned by hand
  bool _auto = true;
  bool _cached = false;

  String _path(int i) => 'assets/spacecraft/${widget.prefix}_${i.toString().padLeft(2, '0')}.jpg';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_cached) {
      _cached = true;
      for (int i = 0; i < _kFrames; i++) {
        precacheImage(AssetImage(_path(i)), context);
      }
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  void _toggle() => setState(() {
        _auto = !_auto;
        _auto ? _spin.repeat() : _spin.stop();
      });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onHorizontalDragStart: (_) {
        if (_auto) _toggle();
      },
      onHorizontalDragUpdate: (d) => setState(() => _manual -= d.delta.dx / 9),
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: Container(
          decoration: BoxDecoration(color: _kRenderBg, border: Border.all(color: kSeam)),
          child: Stack(children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _spin,
                builder: (context, _) {
                  final f = ((_spin.value * _kFrames + _manual).round() % _kFrames + _kFrames) % _kFrames;
                  return Image.asset(_path(f), fit: BoxFit.contain, gaplessPlayback: true,
                      filterQuality: FilterQuality.medium);
                },
              ),
            ),
            Positioned(
              left: 8,
              bottom: 8,
              child: Row(children: [
                const Icon(Icons.swipe, size: 14, color: kInkFaint),
                const SizedBox(width: 6),
                Text('DRAG TO TURN', style: consoleLabel(size: 9)),
              ]),
            ),
            Positioned(
              right: 4,
              bottom: 2,
              child: IconButton(
                tooltip: _auto ? 'Stop spinning' : 'Spin',
                icon: Icon(_auto ? Icons.pause : Icons.play_arrow, size: 18, color: kInkDim),
                onPressed: _toggle,
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// =============================================================================
// 2. Sliding-window demo on real telemetry

const _demoChannels = [('D-7', 'SMAP'), ('M-2', 'Curiosity')];

class _WindowDemo extends StatefulWidget {
  const _WindowDemo({required this.api});
  final Api api;

  @override
  State<_WindowDemo> createState() => _WindowDemoState();
}

class _WindowDemoState extends State<_WindowDemo> with SingleTickerProviderStateMixin {
  late final AnimationController _play =
      AnimationController(vsync: this, duration: const Duration(seconds: 24))..repeat();
  String channel = _demoChannels.first.$1;
  String model = modelColors.keys.last;
  Map<String, dynamic>? data;
  Object? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _play.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      data = null;
      error = null;
    });
    try {
      final d = await widget.api.telemetryChannel(channel);
      if (mounted) setState(() => data = d);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  static List<double> _nums(dynamic xs) =>
      [for (final v in xs as List) v == null ? double.nan : (v as num).toDouble()];

  @override
  Widget build(BuildContext context) {
    final explain = const Text(
      'The model only ever sees the last 250 readings (the amber box) and guesses the next one. '
      'Its error, compared with how big its errors usually are on this sensor, is the anomaly score. '
      'When the score crosses the threshold, the moment is flagged. Red bands are where NASA engineers '
      'say something really went wrong.',
      style: TextStyle(color: kInkDim, fontSize: 12.5, height: 1.45),
    );
    final pickers = Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
      for (final (id, craft) in _demoChannels)
        ChoiceChip(
          label: Text('$id · $craft'),
          selected: id == channel,
          showCheckmark: false,
          onSelected: (_) {
            channel = id;
            _load();
          },
        ),
      Container(width: 1, height: 22, color: kSeamLit),
      for (final m in modelColors.keys)
        ChoiceChip(
          label: Text(modelShort[m]!),
          selected: m == model,
          showCheckmark: false,
          avatar: Container(width: 8, height: 8, color: modelColors[m]),
          selectedColor: modelColors[m]!.withValues(alpha: 0.22),
          onSelected: (_) => setState(() => model = m),
        ),
    ]);

    Widget body;
    if (data == null) {
      body = SizedBox(height: 320, child: LoadingOrError(error: error, onRetry: _load));
    } else {
      final d = data!;
      final t = _nums(d['time']);
      final value = _nums(d['value']);
      final m = (d['models'] as Map)[model] as Map<String, dynamic>;
      final pred = _nums(m['prediction']);
      final score = _nums(m['score']);
      final th = (m['threshold'] as num).toDouble();
      final bands = [
        for (final s in d['labeled_anomalies'] as List) ((s[0] as num).toDouble(), (s[1] as num).toDouble())
      ];
      body = AnimatedBuilder(
        animation: _play,
        builder: (context, _) {
          final k = (_play.value * (t.length - 1)).round().clamp(0, t.length - 1);
          final alarm = score[k] >= th;
          final inLabel = bands.any((b) => t[k] >= b.$1 && t[k] <= b.$2);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 24, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Metric(label: 'Time step', value: '${t[k].toInt()}'),
              Metric(label: 'Real reading', value: value[k].toStringAsFixed(3), color: kObserved),
              Metric(label: 'Model guess', value: pred[k].toStringAsFixed(3), color: modelColors[model]),
              Metric(label: 'Anomaly score', value: score[k].toStringAsFixed(2), color: alarm ? kCaution : kInk,
                  caption: 'threshold ${th.toStringAsFixed(2)}'),
              _StatusPill(alarm: alarm, inLabel: inLabel),
            ]),
            const SizedBox(height: 12),
            Container(
              height: 330,
              decoration: BoxDecoration(color: kInset, border: Border.all(color: kSeam)),
              child: CustomPaint(
                painter: _DemoPainter(t: t, value: value, pred: pred, score: score, th: th, bands: bands, k: k,
                    color: modelColors[model]!),
              ),
            ),
            Row(children: [
              IconButton(
                tooltip: _play.isAnimating ? 'Pause' : 'Play',
                icon: Icon(_play.isAnimating ? Icons.pause : Icons.play_arrow, color: kSignal),
                onPressed: () => setState(() => _play.isAnimating ? _play.stop() : _play.repeat()),
              ),
              Expanded(
                child: Slider(
                  value: _play.value,
                  onChanged: (v) => setState(() {
                    _play.stop();
                    _play.value = v;
                  }),
                ),
              ),
            ]),
          ]);
        },
      );
    }

    return SectionCard(
      title: 'Watch it work · channel $channel',
      icon: Icons.play_circle_outline,
      evidence: const [Evidence.nasa, Evidence.ai],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        explain,
        const SizedBox(height: 12),
        pickers,
        const SizedBox(height: 14),
        body,
      ]),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.alarm, required this.inLabel});
  final bool alarm;
  final bool inLabel;

  @override
  Widget build(BuildContext context) {
    final (color, text) = switch ((alarm, inLabel)) {
      (true, true) => (kGo, 'ALARM · real anomaly caught'),
      (true, false) => (kSignal, 'ALARM · false alarm'),
      (false, true) => (kCaution, 'NORMAL · anomaly missed'),
      (false, false) => (kInkDim, 'NORMAL'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), border: Border.all(color: color.withValues(alpha: 0.6))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        LedDot(color: alarm ? kCaution : kGo, size: 7),
        const SizedBox(width: 8),
        Text(text, style: consoleLabel(color: color, size: 11, weight: FontWeight.w600)),
      ]),
    );
  }
}

class _DemoPainter extends CustomPainter {
  _DemoPainter(
      {required this.t,
      required this.value,
      required this.pred,
      required this.score,
      required this.th,
      required this.bands,
      required this.k,
      required this.color});
  final List<double> t, value, pred, score;
  final double th;
  final List<(double, double)> bands;
  final int k;
  final Color color;

  static const _window = 250.0;

  void _label(Canvas c, String s, Offset at, Color col, {double size = 10}) {
    final tp = TextPainter(
        text: TextSpan(text: s, style: TextStyle(color: col, fontSize: size, fontFamily: kFontData)),
        textDirection: TextDirection.ltr)
      ..layout();
    tp.paint(c, at);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (t.isEmpty) return;
    const padL = 10.0, padR = 10.0, gap = 26.0;
    final topH = (size.height - gap) * 0.58;
    final top = Rect.fromLTWH(padL, 18, size.width - padL - padR, topH - 18);
    final bot = Rect.fromLTWH(padL, topH + gap, size.width - padL - padR, size.height - topH - gap - 8);
    final t0 = t.first - _window, t1 = t.last;
    double x(double tt) => top.left + (tt - t0) / (t1 - t0) * top.width;

    double vLo = double.infinity, vHi = -double.infinity;
    for (final v in [...value, ...pred]) {
      if (v.isNaN) continue;
      vLo = math.min(vLo, v);
      vHi = math.max(vHi, v);
    }
    final vPad = (vHi - vLo) * 0.1 + 1e-6;
    double yv(double v) => top.bottom - (v - vLo + vPad) / (vHi - vLo + 2 * vPad) * top.height;
    // the score spans 0 to ~30: a log scale keeps the threshold readable
    double sMax = th;
    for (final s in score) {
      if (!s.isNaN) sMax = math.max(sMax, s);
    }
    double ys(double s) => bot.bottom - math.log(1 + math.max(0, s)) / math.log(1 + sMax * 1.1) * bot.height;

    // labeled anomalies
    final red = Paint()..color = kCaution.withValues(alpha: 0.16);
    for (final (a, b) in bands) {
      canvas.drawRect(Rect.fromLTRB(x(a), top.top, x(b), top.bottom), red);
      canvas.drawRect(Rect.fromLTRB(x(a), bot.top, x(b), bot.bottom), red);
    }
    // flagged windows so far
    final flagged = Paint()..color = color.withValues(alpha: 0.22);
    final dt = t.length > 1 ? t[1] - t[0] : 1.0;
    for (int i = 0; i <= k; i++) {
      if (score[i] >= th) canvas.drawRect(Rect.fromLTRB(x(t[i]), bot.top, x(t[i] + dt), bot.bottom), flagged);
    }

    Path line(List<double> ys0, double Function(double) map, int upTo) {
      final p = Path();
      bool started = false;
      for (int i = 0; i <= upTo && i < ys0.length; i++) {
        if (ys0[i].isNaN) continue;
        final o = Offset(x(t[i]), map(ys0[i]));
        started ? p.lineTo(o.dx, o.dy) : p.moveTo(o.dx, o.dy);
        started = true;
      }
      return p;
    }

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    // telemetry: whole channel faint, the part already read bright
    canvas.drawPath(line(value, yv, value.length - 1), stroke..color = kObserved.withValues(alpha: 0.18));
    canvas.drawPath(line(value, yv, k), stroke..color = kObserved);
    canvas.drawPath(line(pred, yv, k), stroke..color = color.withValues(alpha: 0.85));

    // the 250-value window the model reads
    final wl = x(t[k] - _window), wr = x(t[k]);
    final win = Rect.fromLTRB(wl, top.top, wr, top.bottom);
    canvas.drawRect(win, Paint()..color = kSignal.withValues(alpha: 0.10));
    canvas.drawRect(win, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = kSignal);
    _label(canvas, 'last 250 readings', Offset(wl + 4, top.top + 3), kSignal);

    // guess vs reality at the current step
    final real = Offset(x(t[k]), yv(value[k])), guess = Offset(x(t[k]), yv(pred[k]));
    canvas.drawLine(real, guess, Paint()
      ..color = kCaution
      ..strokeWidth = 2);
    canvas.drawCircle(real, 4.5, Paint()..color = kObserved);
    canvas.drawCircle(guess, 4.5, Paint()..color = color);
    _label(canvas, 'error', Offset(real.dx + 6, (real.dy + guess.dy) / 2 - 6), kCaution);

    // score + threshold
    canvas.drawPath(line(score, ys, k), stroke..color = color);
    final thY = ys(th);
    for (double xx = bot.left; xx < bot.right; xx += 9) {
      canvas.drawLine(Offset(xx, thY), Offset(math.min(xx + 5, bot.right), thY), Paint()
        ..color = kSignal
        ..strokeWidth = 1);
    }
    _label(canvas, 'threshold', Offset(bot.right - 60, thY - 14), kSignal);
    canvas.drawCircle(Offset(x(t[k]), ys(score[k])), 4, Paint()..color = score[k] >= th ? kCaution : color);

    _label(canvas, 'TELEMETRY + MODEL GUESS', Offset(top.left, 2), kInkFaint, size: 9.5);
    _label(canvas, 'ANOMALY SCORE (LOG SCALE)', Offset(bot.left, bot.top - 15), kInkFaint, size: 9.5);
    canvas.drawLine(Offset(bot.left, bot.bottom), Offset(bot.right, bot.bottom), Paint()..color = kSeamLit);
  }

  @override
  bool shouldRepaint(covariant _DemoPainter old) =>
      old.k != k || old.color != color || !identical(old.t, t) || old.th != th;
}

// =============================================================================
// 3. Model diagrams

class _ModelGallery extends StatelessWidget {
  const _ModelGallery();

  @override
  Widget build(BuildContext context) {
    Widget card(String name, String how, List<String> settings, CustomPainter painter) => ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 280, maxWidth: 400),
          child: SectionCard(
            title: name,
            icon: Icons.account_tree_outlined,
            evidence: const [Evidence.ai],
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                height: 190,
                width: double.infinity,
                decoration: BoxDecoration(color: kInset, border: Border.all(color: kSeam)),
                child: CustomPaint(painter: painter),
              ),
              const SizedBox(height: 10),
              Text(how, style: const TextStyle(color: kInkDim, fontSize: 12.5, height: 1.45)),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [for (final s in settings) Tag(s, color: modelColors[name]!)]),
            ]),
          ),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text(
        'All four get the same input (the last 250 readings) and give the same output (a guess for the next '
        'reading). They differ in how they turn one into the other.',
        style: TextStyle(color: kInkDim, fontSize: 12.5, height: 1.45),
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 12, runSpacing: 12, children: [
        card('Decision tree',
            'Asks a chain of yes/no questions about the readings ("was the last value above 0.53?") until it '
                'reaches a leaf, which holds its guess.',
            ['max depth 8', '≥ 20 samples per leaf'],
            _TreePainter(modelColors['Decision tree']!)),
        card('Random forest',
            'Grows 100 different trees, each on a random part of the data and a random 30 % of the readings, '
                'and averages their guesses. Averaging cancels out the mistakes of single trees.',
            ['100 trees', 'max depth 12', '30 % of inputs per split'],
            _ForestPainter(modelColors['Random forest']!)),
        card('Neural network (sklearn)',
            'Layers of artificial neurons. Each neuron adds up its inputs with learned weights and passes the '
                'result on through ReLU. scikit-learn trains it with the Adam optimiser.',
            ['250 → 64 → 32 → 1', 'ReLU', 'Adam, 50 epochs max'],
            _NetPainter(modelColors['Neural network (sklearn)']!, const [250, 64, 32, 1])),
        card('Neural network (NumPy)',
            'The same idea written from scratch in NumPy: forward pass, error, backpropagation and gradient '
                'descent, all by hand. Best F1 of the four.',
            ['250 → 32 → 1', 'ReLU', '30 epochs, learning rate 0.05'],
            _NetPainter(modelColors['Neural network (NumPy)']!, const [250, 32, 1])),
      ]),
    ]);
  }
}

void _text(Canvas c, String s, Offset center, Color col, {double size = 9.5, bool bold = false}) {
  final tp = TextPainter(
      text: TextSpan(
          text: s,
          style: TextStyle(
              color: col, fontSize: size, fontFamily: kFontData, fontWeight: bold ? FontWeight.w600 : FontWeight.w400)),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr)
    ..layout();
  tp.paint(c, center - Offset(tp.width / 2, tp.height / 2));
}

/// A small binary tree: questions on the inside, guesses at the leaves.
void _drawTree(Canvas canvas, Rect r, Color color, int depth, {bool labels = true}) {
  final edge = Paint()
    ..color = kSeamLit
    ..strokeWidth = 1.2;
  final node = Paint()..color = color.withValues(alpha: 0.25);
  final border = Paint()
    ..style = PaintingStyle.stroke
    ..color = color
    ..strokeWidth = 1.2;
  const qs = ['x₂₄₉ ≤ 0.53?', 'x₂₄₈ ≤ 0.31?', 'x₂₄₇ ≤ 0.70?'];
  for (int level = 0; level <= depth; level++) {
    final n = 1 << level;
    final y = r.top + r.height * (level + 0.5) / (depth + 1);
    for (int i = 0; i < n; i++) {
      final xx = r.left + r.width * (i + 0.5) / n;
      if (level < depth) {
        final yc = r.top + r.height * (level + 1.5) / (depth + 1);
        canvas.drawLine(Offset(xx, y), Offset(r.left + r.width * (2 * i + 0.5) / (2 * n), yc), edge);
        canvas.drawLine(Offset(xx, y), Offset(r.left + r.width * (2 * i + 1.5) / (2 * n), yc), edge);
      }
    }
  }
  for (int level = 0; level <= depth; level++) {
    final n = 1 << level;
    final y = r.top + r.height * (level + 0.5) / (depth + 1);
    for (int i = 0; i < n; i++) {
      final xx = r.left + r.width * (i + 0.5) / n;
      final leaf = level == depth;
      if (labels && !leaf && level == 0) {
        final box = Rect.fromCenter(center: Offset(xx, y), width: 92, height: 22);
        canvas.drawRect(box, Paint()..color = kPanel);
        canvas.drawRect(box, node);
        canvas.drawRect(box, border);
        _text(canvas, qs[0], box.center, kInk);
      } else if (labels && leaf && depth <= 3) {
        final box = Rect.fromCenter(center: Offset(xx, y), width: r.width / n - 6, height: 18);
        canvas.drawRect(box, Paint()..color = kPanel);
        canvas.drawRect(box, border);
        _text(canvas, (0.21 + 0.11 * i).toStringAsFixed(2), box.center, color, size: 9);
      } else {
        canvas.drawCircle(Offset(xx, y), leaf ? 3 : 4.5, Paint()..color = leaf ? color : kPanel);
        canvas.drawCircle(Offset(xx, y), leaf ? 3 : 4.5, border);
      }
    }
  }
}

class _TreePainter extends CustomPainter {
  _TreePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    _drawTree(canvas, Rect.fromLTWH(10, 10, size.width - 20, size.height - 34), color, 3);
    _text(canvas, 'yes ←   → no   ·   leaves hold the guess', Offset(size.width / 2, size.height - 12), kInkFaint);
  }

  @override
  bool shouldRepaint(covariant _TreePainter old) => old.color != color;
}

class _ForestPainter extends CustomPainter {
  _ForestPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const n = 5;
    final w = (size.width - 20) / n;
    final avg = Rect.fromCenter(center: Offset(size.width / 2, size.height - 22), width: 150, height: 24);
    for (int i = 0; i < n; i++) {
      final r = Rect.fromLTWH(10 + i * w + 4, 8, w - 8, size.height * 0.52);
      _drawTree(canvas, r, color, 2, labels: false);
      canvas.drawLine(Offset(r.center.dx, r.bottom), avg.topCenter, Paint()
        ..color = color.withValues(alpha: 0.5)
        ..strokeWidth = 1);
    }
    _text(canvas, '… 100 trees', Offset(size.width - 44, size.height * 0.62), kInkFaint, size: 9);
    canvas.drawRect(avg, Paint()..color = color.withValues(alpha: 0.2));
    canvas.drawRect(avg, Paint()
      ..style = PaintingStyle.stroke
      ..color = color);
    _text(canvas, 'average of all guesses', avg.center, kInk, bold: true);
  }

  @override
  bool shouldRepaint(covariant _ForestPainter old) => old.color != color;
}

/// Layers of neurons; big layers are drawn as a few neurons and a "…".
class _NetPainter extends CustomPainter {
  _NetPainter(this.color, this.layers);
  final Color color;
  final List<int> layers;

  @override
  void paint(Canvas canvas, Size size) {
    const shown = 7;
    final cols = <List<Offset>>[];
    final top = 14.0, bottom = size.height - 30;
    for (int l = 0; l < layers.length; l++) {
      final xx = 30 + (size.width - 60) * l / (layers.length - 1);
      final k = math.min(layers[l], shown);
      cols.add([
        for (int i = 0; i < k; i++) Offset(xx, k == 1 ? (top + bottom) / 2 : top + (bottom - top) * i / (k - 1)),
      ]);
    }
    final w = Paint()..strokeWidth = 0.6;
    final rnd = math.Random(layers.length);
    for (int l = 0; l + 1 < cols.length; l++) {
      for (final a in cols[l]) {
        for (final b in cols[l + 1]) {
          canvas.drawLine(a, b, w..color = color.withValues(alpha: 0.12 + 0.35 * rnd.nextDouble()));
        }
      }
    }
    for (int l = 0; l < cols.length; l++) {
      final big = layers[l] > shown;
      for (int i = 0; i < cols[l].length; i++) {
        final o = cols[l][i];
        if (big && i == cols[l].length ~/ 2) {
          _text(canvas, '⋮', o, kInkDim, size: 14);
          continue;
        }
        canvas.drawCircle(o, 6, Paint()..color = l == 0 ? kObserved.withValues(alpha: 0.8) : kPanel);
        canvas.drawCircle(o, 6, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..color = l == 0 ? kObserved : color);
      }
      final label = l == 0 ? '${layers[l]} readings' : (l == cols.length - 1 ? 'next value' : '${layers[l]} neurons');
      _text(canvas, label, Offset(cols[l].first.dx, size.height - 12), l == 0 ? kObserved : kInkDim, size: 9);
    }
  }

  @override
  bool shouldRepaint(covariant _NetPainter old) => old.color != color || old.layers != layers;
}

// =============================================================================
// 4. Found vs missed

class _FoundVsMissed extends StatefulWidget {
  const _FoundVsMissed({required this.api});
  final Api api;

  @override
  State<_FoundVsMissed> createState() => _FoundVsMissedState();
}

class _FoundVsMissedState extends State<_FoundVsMissed> {
  Map<String, dynamic>? rows;
  Object? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await widget.api.summary();
      if (mounted) setState(() => rows = (s['models'] as Map).cast<String, dynamic>());
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (rows == null) return SizedBox(height: 200, child: LoadingOrError(error: error, onRetry: _load));
    final models = [for (final m in modelColors.keys) if (rows!.containsKey(m)) m];
    final maxFp = models.map((m) => (rows![m]['fp'] as num).toDouble()).fold<double>(1, math.max);

    Widget bar(double frac, Color color, String text) => LayoutBuilder(
          builder: (context, c) => Stack(children: [
            Container(height: 20, width: c.maxWidth, color: kInset),
            Container(height: 20, width: c.maxWidth * frac.clamp(0, 1), color: color.withValues(alpha: 0.75)),
            Positioned(left: 6, top: 3, child: Text(text, style: readout(size: 11, color: kInk))),
          ]),
        );

    return SectionCard(
      title: 'Found vs missed, on the 41 test channels',
      icon: Icons.fact_check_outlined,
      evidence: const [Evidence.nasa, Evidence.ai],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text(
          'Left: how many of the anomalies NASA engineers labeled each model caught (one flagged moment inside '
          'it is enough). Right: how many normal moments it wrongly flagged. More green and less amber is better.',
          style: TextStyle(color: kInkDim, fontSize: 12.5, height: 1.45),
        ),
        const SizedBox(height: 14),
        for (final m in models) ...[
          Row(children: [
            SizedBox(
              width: 190,
              child: Row(children: [
                Container(width: 8, height: 8, color: modelColors[m]),
                const SizedBox(width: 8),
                Flexible(child: Text(m, style: const TextStyle(fontSize: 12.5, color: kInk))),
              ]),
            ),
            Expanded(
              flex: 3,
              child: bar((rows![m]['ranges_found'] as num) / (rows![m]['ranges_total'] as num), kGo,
                  '${rows![m]['ranges_found']} of ${rows![m]['ranges_total']} found'),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: bar((rows![m]['fp'] as num) / maxFp, kSignal, '${rows![m]['fp']} false alarms'),
            ),
          ]),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 4),
        Text('False alarms are counted in 10-step windows. F1 combines both sides into one score.',
            style: readout(size: 11, color: kInkFaint)),
      ]),
    );
  }
}
