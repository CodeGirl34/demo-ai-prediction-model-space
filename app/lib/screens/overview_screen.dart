import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';

/// The notebook's results: how the four models compare on the test channels.
class OverviewScreen extends StatefulWidget {
  const OverviewScreen({super.key, required this.api, required this.onOpenTelemetry, required this.onOpenExplain});
  final Api api;
  final VoidCallback onOpenTelemetry;
  final VoidCallback onOpenExplain;

  @override
  State<OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends State<OverviewScreen> {
  Map<String, dynamic>? summary;
  Object? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final r = await widget.api.summary();
      setState(() => summary = r);
    } catch (e) {
      setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (summary == null) return LoadingOrError(error: error, onRetry: _load);
    final s = summary!;
    final rows = (s['models'] as Map).cast<String, dynamic>();
    final models = [for (final m in modelColors.keys) if (rows.containsKey(m)) m];
    final data = (s['data'] as Map).cast<String, dynamic>();
    final baseline = rows[kBaseline] as Map<String, dynamic>?;
    String? best;
    for (final m in models) {
      if (best == null || (rows[m]['f1'] as num) > (rows[best]['f1'] as num)) best = m;
    }

    final narrow = MediaQuery.sizeOf(context).width < 700;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.all(20), children: [
        Text('SPACECRAFT TELEMETRY ANOMALY DETECTION', style: consoleLabel(color: kSignal, size: 10.5)),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Text(
            'Four models learn what NASA SMAP and MSL telemetry normally looks like. '
            'When a model’s guess for the next value is far off, that moment is flagged as an anomaly.',
            style: TextStyle(
                fontFamily: kFontDisplay, fontSize: narrow ? 17 : 22, fontWeight: FontWeight.w600, height: 1.3),
          ),
        ),
        const SizedBox(height: 18),
        _HowItWorks(data: data, onOpenTelemetry: widget.onOpenTelemetry, onOpenExplain: widget.onOpenExplain),
        const SizedBox(height: 22),
        const _SectionLabel('Results on the test channels'),
        const SizedBox(height: 10),
        Wrap(spacing: 12, runSpacing: 12, children: [
          if (best != null)
            _Tile(
              title: 'Best F1 score',
              icon: Icons.emoji_events_outlined,
              footer: 'F1 balances precision and recall. The threshold was picked on other channels, '
                  'so this is an honest score.',
              children: [
                Metric(label: best, value: (rows[best]['f1'] as num).toStringAsFixed(2), color: modelColors[best]),
              ],
            ),
          if (best != null)
            _Tile(
              title: 'Anomaly ranges found',
              icon: Icons.track_changes,
              footer: 'A labeled anomaly counts as found if at least one window inside it is flagged.',
              children: [
                for (final m in models)
                  Metric(
                      label: modelShort[m]!,
                      value: '${rows[m]['ranges_found']} / ${rows[m]['ranges_total']}',
                      color: modelColors[m]),
              ],
            ),
          if (baseline != null)
            _Tile(
              title: 'Why accuracy misleads',
              icon: Icons.info_outline,
              footer: 'Only ${pct(data['anomaly_share'] as num?)} of test windows are anomalies, so always saying '
                  '“normal” already scores high accuracy while finding nothing.',
              children: [
                Metric(label: 'Baseline accuracy', value: pct(baseline['accuracy'] as num?), color: kSignal),
                Metric(label: 'Baseline F1', value: (baseline['f1'] as num).toStringAsFixed(2), color: kCaution),
              ],
            ),
        ]),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Comparison table',
          icon: Icons.table_chart_outlined,
          evidence: const [Evidence.nasa, Evidence.ai],
          child: _ComparisonTable(rows: rows, models: [...models, if (baseline != null) kBaseline], best: best),
        ),
        const SizedBox(height: 12),
        SectionCard(
          padding: 14,
          title: 'Precision, recall and F1 (anomaly class)',
          icon: Icons.bar_chart,
          evidence: const [Evidence.ai],
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Legend([('precision', Color(0xFF9ACD32)), ('recall', kGo), ('F1', Color(0xFF1F7A45))]),
            const SizedBox(height: 10),
            SizedBox(height: 240, child: _MetricBars(rows: rows, models: models)),
          ]),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Confusion matrices',
          icon: Icons.grid_on,
          evidence: const [Evidence.ai],
          child: Wrap(spacing: 16, runSpacing: 16, children: [
            for (final m in models) _Confusion(name: m, row: rows[m] as Map<String, dynamic>),
          ]),
        ),
        const SizedBox(height: 14),
        Text(
            'Data: NASA SMAP & MSL telemetry with expert-labeled anomalies (Hundman et al., 2018). '
            'Results: ${s['source']}',
            style: readout(size: 11, color: kInkFaint)),
      ]),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Row(children: [
        Text(text.toUpperCase(), style: consoleLabel(color: kInkDim, size: 11, weight: FontWeight.w600)),
        const SizedBox(width: 12),
        const Expanded(child: SeamRule()),
      ]);
}

/// The notebook's method in three plain steps.
class _HowItWorks extends StatelessWidget {
  const _HowItWorks({required this.data, required this.onOpenTelemetry, required this.onOpenExplain});
  final Map<String, dynamic> data;
  final VoidCallback onOpenTelemetry;
  final VoidCallback onOpenExplain;

  @override
  Widget build(BuildContext context) {
    Widget step(String n, String title, String body) => ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 220, maxWidth: 280),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: kSignalSoft, border: Border.all(color: kSignal.withValues(alpha: 0.5))),
              child: Text(n, style: readout(size: 11, color: kSignal)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title.toUpperCase(), style: consoleLabel(color: kInk, size: 11, weight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(body, style: const TextStyle(fontSize: 12.5, color: kInkDim, height: 1.4)),
              ]),
            ),
          ]),
        );

    return SectionCard(
      title: 'How it works',
      icon: Icons.help_outline,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 24, runSpacing: 16, children: [
          step('1', 'Predict',
              'Each model reads the last 250 telemetry values and guesses the next one: decision tree, random forest, '
                  'a scikit-learn neural network and a neural network written in NumPy.'),
          step('2', 'Score',
              'The prediction error is the anomaly score. It is smoothed and divided by the channel’s typical error, '
                  'so one threshold fits every channel.'),
          step('3', 'Threshold',
              'The threshold with the best F1 is picked on ${data['validation_channels']} validation channels, then '
                  'used unchanged on the other ${data['test_channels']} test channels.'),
        ]),
        const SizedBox(height: 16),
        const SeamRule(),
        const SizedBox(height: 12),
        Wrap(spacing: 28, runSpacing: 10, children: [
          Metric(label: 'Channels', value: '${data['channels']}'),
          Metric(label: 'Test windows', value: '${data['test_windows']}'),
          Metric(label: 'Anomaly share', value: pct(data['anomaly_share'] as num?), color: kCaution),
        ]),
        const SizedBox(height: 14),
        Wrap(spacing: 10, runSpacing: 10, children: [
          FilledButton.icon(
            onPressed: onOpenExplain,
            icon: const Icon(Icons.school, size: 18),
            label: const Text('Explain it step by step'),
          ),
          OutlinedButton.icon(
            onPressed: onOpenTelemetry,
            icon: const Icon(Icons.satellite_alt, size: 18),
            label: const Text('Inspect channels'),
          ),
        ]),
      ]),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.title, required this.icon, required this.children, this.footer});
  final String title;
  final IconData icon;
  final List<Widget> children;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 280, maxWidth: 360),
      child: SectionCard(
        title: title,
        icon: icon,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 24, runSpacing: 10, children: children),
          if (footer != null) ...[
            const SizedBox(height: 12),
            Text(footer!, style: const TextStyle(color: kInkFaint, fontSize: 12, height: 1.4)),
          ],
        ]),
      ),
    );
  }
}

/// The notebook's `comparison` DataFrame.
class _ComparisonTable extends StatelessWidget {
  const _ComparisonTable({required this.rows, required this.models, required this.best});
  final Map<String, dynamic> rows;
  final List<String> models;
  final String? best;

  @override
  Widget build(BuildContext context) {
    String f(dynamic v, [int nd = 3]) => v == null ? '–' : (v as num).toStringAsFixed(nd);
    const cols = ['threshold', 'accuracy', 'precision', 'recall', 'f1', 'tp', 'fp', 'fn', 'tn', 'ranges found'];
    DataCell cell(String text, {Color? color, bool bold = false}) => DataCell(Text(text,
        style: readout(size: 12, color: color ?? kInk, weight: bold ? FontWeight.w600 : FontWeight.w400)));

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowHeight: 34,
        dataRowMinHeight: 34,
        dataRowMaxHeight: 38,
        columnSpacing: 22,
        horizontalMargin: 4,
        dividerThickness: 0.5,
        columns: [
          DataColumn(label: Text('MODEL', style: consoleLabel(size: 10))),
          for (final c in cols) DataColumn(numeric: true, label: Text(c.toUpperCase(), style: consoleLabel(size: 10))),
        ],
        rows: [
          for (final m in models)
            DataRow(cells: [
              DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 8, height: 8, color: modelColors[m] ?? kInkFaint),
                const SizedBox(width: 8),
                Text(m, style: TextStyle(fontSize: 12.5, color: modelColors.containsKey(m) ? kInk : kInkDim)),
              ])),
              cell(f(rows[m]['threshold'])),
              cell(f(rows[m]['accuracy'])),
              cell(f(rows[m]['precision'])),
              cell(f(rows[m]['recall'])),
              cell(f(rows[m]['f1']), color: m == best ? kGo : null, bold: m == best),
              cell('${rows[m]['tp']}'),
              cell('${rows[m]['fp']}'),
              cell('${rows[m]['fn']}'),
              cell('${rows[m]['tn']}'),
              cell('${rows[m]['ranges_found']} / ${rows[m]['ranges_total']}'),
            ]),
        ],
      ),
    );
  }
}

/// Grouped bars like the notebook's "Evaluation of all models" plot.
class _MetricBars extends StatelessWidget {
  const _MetricBars({required this.rows, required this.models});
  final Map<String, dynamic> rows;
  final List<String> models;

  static const _metrics = [('precision', Color(0xFF9ACD32)), ('recall', kGo), ('f1', Color(0xFF1F7A45))];

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 700;
    return BarChart(
      duration: Duration.zero,
      BarChartData(
        maxY: 1,
        minY: 0,
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => kPanel2,
            getTooltipItem: (group, gi, rod, ri) => BarTooltipItem(
                '${_metrics[ri].$1} ${rod.toY.toStringAsFixed(2)}', readout(size: 11, color: _metrics[ri].$2)),
          ),
        ),
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: 0.2,
          getDrawingHorizontalLine: (_) => const FlLine(color: kChartGrid, strokeWidth: 1),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              interval: 0.2,
              getTitlesWidget: (v, meta) =>
                  SideTitleWidget(meta: meta, child: Text(v.toStringAsFixed(1), style: chartAxis())),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 26,
              getTitlesWidget: (v, meta) {
                final i = v.toInt();
                if (i < 0 || i >= models.length) return const SizedBox.shrink();
                final m = models[i];
                return SideTitleWidget(
                    meta: meta,
                    child: Text(narrow ? modelShort[m]! : m, style: chartAxis().copyWith(color: modelColors[m])));
              },
            ),
          ),
        ),
        barGroups: [
          for (int i = 0; i < models.length; i++)
            BarChartGroupData(x: i, barsSpace: 4, barRods: [
              for (final (k, c) in _metrics)
                BarChartRodData(
                    toY: (rows[models[i]][k] as num).toDouble(),
                    color: c,
                    width: narrow ? 8 : 16,
                    borderRadius: BorderRadius.zero),
            ]),
        ],
      ),
    );
  }
}

/// 2 × 2 confusion matrix (rows = true, columns = predicted), as in the notebook.
class _Confusion extends StatelessWidget {
  const _Confusion({required this.name, required this.row});
  final String name;
  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context) {
    final cm = [
      [row['tn'] as int, row['fp'] as int],
      [row['fn'] as int, row['tp'] as int],
    ];
    final maxV = math.max(1, [for (final r in cm) ...r].reduce(math.max));
    const labels = ['normal', 'anomaly'];
    Widget box(int i, int j) {
      final v = cm[i][j];
      final good = i == j;
      final c = good ? kGo : kCaution;
      return Container(
        width: 78,
        height: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: c.withValues(alpha: 0.08 + 0.45 * v / maxV), border: Border.all(color: kSeam)),
        child: Text('$v', style: readout(size: 14, weight: FontWeight.w500)),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 8, height: 8, color: modelColors[name]),
        const SizedBox(width: 8),
        Text(name, style: consoleLabel(color: kInk, size: 11, weight: FontWeight.w600)),
        const SizedBox(width: 8),
        Text('F1 ${(row['f1'] as num).toStringAsFixed(2)}', style: readout(size: 11, color: kInkDim)),
      ]),
      const SizedBox(height: 8),
      Row(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(width: 62),
        for (final l in labels)
          SizedBox(width: 78, child: Center(child: Text('pred. $l', style: readout(size: 10, color: kInkFaint)))),
      ]),
      for (int i = 0; i < 2; i++)
        Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 62, child: Text('true ${labels[i]}', style: readout(size: 10, color: kInkFaint))),
          box(i, 0),
          box(i, 1),
        ]),
    ]);
  }
}
