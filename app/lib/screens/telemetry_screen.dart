import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';

typedef _Band = ({double x1, double x2});

/// SMAP & MSL channels: the telemetry, each model's prediction and anomaly score, and the
/// expert-labeled anomalies next to what each model flagged.
class TelemetryScreen extends StatefulWidget {
  const TelemetryScreen({super.key, required this.api});
  final Api api;

  @override
  State<TelemetryScreen> createState() => _TelemetryScreenState();
}

class _TelemetryScreenState extends State<TelemetryScreen> {
  List<Map<String, dynamic>>? channels;
  Object? error;
  String? selected;
  Map<String, dynamic>? detail;
  Object? detailError;
  String model = modelColors.keys.last;   // the NumPy network had the best F1 in the notebook

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final r = (await widget.api.telemetryChannels()).cast<Map<String, dynamic>>();
      setState(() => channels = r);
      if (r.isNotEmpty) _open(r.first['chan_id'] as String);
    } catch (e) {
      setState(() => error = e);
    }
  }

  Future<void> _open(String id) async {
    setState(() {
      selected = id;
      detail = null;
      detailError = null;
    });
    try {
      final d = await widget.api.telemetryChannel(id);
      if (selected == id) setState(() => detail = d);
    } catch (e) {
      if (selected == id) setState(() => detailError = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (channels == null) {
      if (error != null && '$error'.contains('train_models.py')) return _NotTrained(onRetry: _load);
      return LoadingOrError(error: error, onRetry: _load);
    }
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth > 900;
      final list = _channelList(wide);
      final det = _detail();
      if (wide) {
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 300, child: list),
          Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(0, 16, 16, 16), children: [det])),
        ]);
      }
      return ListView(padding: const EdgeInsets.all(16), children: [
        SizedBox(height: 260, child: list),
        const SizedBox(height: 12),
        det,
      ]);
    });
  }

  Widget _channelList(bool wide) {
    final tiles = ListView.builder(
      itemCount: channels!.length,
      itemBuilder: (context, i) {
        final ch = channels![i];
        final id = ch['chan_id'] as String;
        final total = ch['num_labeled_anomalies'] as int;
        final found = (ch['ranges_found'] as Map)[model] as int;
        final isTest = ch['split'] == 'test';
        final sel = id == selected;
        return InkWell(
          onTap: () => _open(id),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
            decoration: BoxDecoration(
              color: sel ? kSignalSoft.withValues(alpha: 0.45) : Colors.transparent,
              border: Border(
                left: BorderSide(color: sel ? kSignal : Colors.transparent, width: 2),
                bottom: const BorderSide(color: kSeam),
              ),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: LedDot(color: found == total ? kGo : (found > 0 ? kSignal : kCaution), size: 6),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(id, style: readout(size: 13, weight: FontWeight.w500, color: sel ? kSignal : kInk)),
                    const SizedBox(width: 8),
                    Text('${ch['spacecraft']}', style: readout(size: 10.5, color: kInkFaint)),
                    const Spacer(),
                    Tag(isTest ? 'test' : 'validation', color: isTest ? kObserved : kInkFaint),
                  ]),
                  const SizedBox(height: 3),
                  Text('$found of $total labeled anomal${total == 1 ? 'y' : 'ies'} found',
                      style: readout(size: 10.5, color: kInkFaint)),
                ]),
              ),
            ]),
          ),
        );
      },
    );
    final nTest = channels!.where((c) => c['split'] == 'test').length;
    return Padding(
      padding: wide ? const EdgeInsets.all(16) : EdgeInsets.zero,
      child: DecoratedBox(
        decoration: ShapeDecoration(color: kPanel, shape: chamfer(), shadows: kPanelShadow),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
            child: Row(children: [
              const Icon(Icons.satellite_alt, size: 14, color: kSignal),
              const SizedBox(width: 8),
              Expanded(
                  child: Text('SMAP & MSL CHANNELS',
                      style: consoleLabel(color: kInk, size: 11.5, weight: FontWeight.w600))),
              const EvidenceBadge(Evidence.nasa),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Text('${channels!.length} channels · $nTest test, ${channels!.length - nTest} validation',
                style: readout(size: 10.5, color: kInkFaint)),
          ),
          const SeamRule(),
          Expanded(child: tiles),
        ]),
      ),
    );
  }

  Widget _modelPicker() => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final m in modelColors.keys)
          ChoiceChip(
            label: Text(m),
            selected: m == model,
            showCheckmark: false,
            avatar: Container(width: 8, height: 8, color: modelColors[m]),
            selectedColor: modelColors[m]!.withValues(alpha: 0.22),
            side: BorderSide(color: m == model ? modelColors[m]! : kSeamLit),
            onSelected: (_) => setState(() => model = m),
          ),
      ]);

  Widget _detail() {
    if (detail == null) {
      return SectionCard(
          title: selected,
          child: SizedBox(
              height: 300, child: LoadingOrError(error: detailError, onRetry: () => _open(selected!))));
    }
    final d = detail!;
    final t = _nums(d['time']);
    final value = _nums(d['value']);
    final models = (d['models'] as Map).cast<String, dynamic>();
    final m = models[model] as Map<String, dynamic>;
    final labeled = [
      for (final s in d['labeled_anomalies'] as List) (x1: (s[0] as num).toDouble(), x2: (s[1] as num).toDouble())
    ];
    final color = modelColors[model]!;
    final total = labeled.length;
    final isTest = d['split'] == 'test';

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionCard(
        title: 'Channel ${d['chan_id']} · ${d['spacecraft']}',
        icon: Icons.sensors,
        evidence: const [Evidence.nasa, Evidence.ai],
        trailing: Tag(isTest ? 'test channel' : 'validation channel', color: isTest ? kObserved : kInkFaint),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _modelPicker(),
          const SizedBox(height: 14),
          Wrap(spacing: 28, runSpacing: 12, children: [
            Metric(
                label: 'Anomalies found',
                value: '${m['ranges_found']} / $total',
                color: m['ranges_found'] == total ? kGo : kSignal),
            Metric(label: 'Windows flagged', value: '${m['flagged_windows']}', color: color),
            Metric(label: 'Correct flags', value: '${m['tp']}', color: kGo),
            Metric(label: 'False flags', value: '${m['fp']}', color: kSignal),
            Metric(label: 'Missed windows', value: '${m['fn']}', color: kCaution),
          ]),
          const SizedBox(height: 12),
          Text(
            isTest
                ? 'Red = where NASA engineers labeled an anomaly. Coloured bands = windows this model flagged. '
                    'The threshold was picked on other channels.'
                : 'This channel helped pick the threshold, so its result is optimistic. Test channels give the '
                    'honest score.',
            style: const TextStyle(color: kInkDim, fontSize: 12.5, height: 1.45),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      SectionCard(
        padding: 14,
        title: 'Telemetry vs prediction',
        evidence: const [Evidence.nasa, Evidence.ai],
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Legend([
            ('telemetry (scaled)', kObserved),
            ('$model prediction', color),
            ('labeled anomaly', kCaution),
            ('flagged', color),
          ]),
          const SizedBox(height: 10),
          _plot(240, _chart(t, [(value, kObserved, 1.1), (_nums(m['prediction']), color, 1.2)], labeled,
              _flagged(t, _nums(m['score']), (m['threshold'] as num).toDouble()), color)),
        ]),
      ),
      const SizedBox(height: 12),
      SectionCard(
        padding: 14,
        title: 'Anomaly score, all models',
        evidence: const [Evidence.ai],
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('smoothed error ÷ the channel’s typical error · dashed line = threshold · above it = flagged',
              style: readout(size: 10.5, color: kInkFaint)),
          const SizedBox(height: 10),
          for (final name in modelColors.keys)
            if (models.containsKey(name)) ...[
              Row(children: [
                Container(width: 8, height: 8, color: modelColors[name]),
                const SizedBox(width: 8),
                Text(name.toUpperCase(),
                    style: consoleLabel(color: name == model ? kInk : kInkDim, size: 10, weight: FontWeight.w600)),
                const Spacer(),
                Text('${models[name]['ranges_found']} / $total found', style: readout(size: 10.5, color: kInkFaint)),
              ]),
              const SizedBox(height: 4),
              _plot(
                  name == model ? 150 : 110,
                  _chart(t, [(_nums(models[name]['score']), modelColors[name]!, 1.1)], labeled, const [],
                      modelColors[name]!,
                      threshold: (models[name]['threshold'] as num).toDouble())),
              const SizedBox(height: 10),
            ],
        ]),
      ),
    ]);
  }

  static List<double> _nums(dynamic xs) =>
      [for (final v in xs as List) v == null ? double.nan : (v as num).toDouble()];

  /// Runs of windows whose score is at or above the threshold, as x-ranges.
  static List<_Band> _flagged(List<double> t, List<double> score, double th) {
    final out = <_Band>[];
    final dt = t.length > 1 ? t[1] - t[0] : 1.0;
    int? start;
    for (int k = 0; k <= score.length; k++) {
      final on = k < score.length && score[k] >= th;
      if (on && start == null) start = k;
      if (!on && start != null) {
        out.add((x1: t[start], x2: t[k - 1] + dt));
        start = null;
      }
    }
    return out;
  }

  Widget _plot(double h, Widget chart) => Container(
        height: h,
        padding: const EdgeInsets.fromLTRB(0, 8, 8, 0),
        decoration: BoxDecoration(color: kInset, border: Border.all(color: kSeam)),
        child: chart,
      );

  Widget _chart(List<double> x, List<(List<double>, Color, double)> series, List<_Band> labeled, List<_Band> flagged,
      Color flagColor,
      {double? threshold}) {
    double lo = double.infinity, hi = -double.infinity;
    final bars = <LineChartBarData>[];
    for (final (ys, color, w) in series) {
      final spots = <FlSpot>[];
      for (int k = 0; k < ys.length && k < x.length; k++) {
        if (ys[k].isNaN) continue;
        lo = math.min(lo, ys[k]);
        hi = math.max(hi, ys[k]);
        spots.add(FlSpot(x[k], ys[k]));
      }
      bars.add(LineChartBarData(spots: spots, color: color, barWidth: w, dotData: const FlDotData(show: false)));
    }
    if (threshold != null) {
      lo = math.min(lo, threshold);
      hi = math.max(hi, threshold);
    }
    if (lo == double.infinity) {
      lo = 0;
      hi = 1;
    }
    final pad = (hi - lo) * 0.08 + 1e-9;
    final span = x.isEmpty ? 1.0 : x.last - x.first;
    final tick = _niceInterval(span);
    return LineChart(
      duration: Duration.zero,
      LineChartData(
        minX: x.isEmpty ? 0 : x.first,
        maxX: x.isEmpty ? 1 : x.last,
        minY: lo - pad,
        maxY: hi + pad,
        clipData: const FlClipData.all(),
        lineTouchData: const LineTouchData(enabled: false),
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => const FlLine(color: kChartGrid, strokeWidth: 1),
        ),
        extraLinesData: ExtraLinesData(horizontalLines: [
          if (threshold != null)
            HorizontalLine(y: threshold, color: kSignal, strokeWidth: 1, dashArray: const [5, 4]),
        ]),
        rangeAnnotations: RangeAnnotations(verticalRangeAnnotations: [
          for (final b in labeled) VerticalRangeAnnotation(x1: b.x1, x2: b.x2, color: kCaution.withValues(alpha: 0.2)),
          for (final b in flagged) VerticalRangeAnnotation(x1: b.x1, x2: b.x2, color: flagColor.withValues(alpha: 0.22)),
        ]),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
              interval: tick,
              getTitlesWidget: (v, meta) => SideTitleWidget(
                meta: meta,
                // skip the auto-added min/max labels that collide with the regular ticks
                child: Text(v % tick == 0 ? '${v.toInt()}' : '', style: chartAxis()),
              ),
            ),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              getTitlesWidget: (v, meta) => SideTitleWidget(
                meta: meta,
                child: Text(meta.formattedValue, style: chartAxis()),
              ),
            ),
          ),
        ),
        lineBarsData: bars,
      ),
    );
  }

  double _niceInterval(double span) {
    if (span <= 0) return 1;
    final raw = span / 6;
    final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    for (final m in [1, 2, 5, 10]) {
      if (raw <= m * mag) return m * mag;
    }
    return 10 * mag;
  }
}

/// Shown until scripts/train_models.py has written the per-channel results.
class _NotTrained extends StatelessWidget {
  const _NotTrained({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SectionCard(
              title: 'No channel results yet',
              icon: Icons.hourglass_empty,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text(
                  'The per-channel charts come from running the notebook’s models once. '
                  'With the SMAP/MSL data downloaded, run:',
                  style: TextStyle(color: kInkDim, fontSize: 13, height: 1.45),
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: kInset, border: Border.all(color: kSeam)),
                  child: Text('python scripts/train_models.py', style: readout(size: 12.5, color: kSignal)),
                ),
                const SizedBox(height: 14),
                FilledButton(onPressed: onRetry, child: const Text('Retry')),
              ]),
            ),
          ),
        ),
      );
}
