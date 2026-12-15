import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:spacecraft_ai_app/api.dart';
import 'package:spacecraft_ai_app/main.dart';
import 'package:spacecraft_ai_app/theme.dart';

void main() {
  test('percent formatting', () {
    expect(pct(0.4832), '48 %');
    expect(pct(null), '–');
  });

  testWidgets('shows an error with retry when the API is down', (tester) async {
    final api = Api(base: 'http://test', client: MockClient((_) async => http.Response('down', 503)));
    await tester.pumpWidget(SpacecraftAiApp(api: api));
    await tester.pumpAndSettle();
    expect(find.text('SPACECRAFT AI'), findsOneWidget);
    expect(find.text('Could not reach the API'), findsWidgets);
    expect(find.widgetWithText(FilledButton, 'Retry'), findsWidgets);
  });

  testWidgets('overview shows the notebook results', (tester) async {
    tester.view.physicalSize = const Size(1400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // the summary committed in the repo (scripts/train_models.py on the full dataset)
    final summary = File('../results/summary.json').readAsStringSync();
    final api = Api(
        base: 'http://test',
        client: MockClient((r) async => switch (r.url.path) {
              '/api/health' => http.Response(jsonEncode({'status': 'ok', 'channels_ready': false}), 200),
              '/api/summary' => http.Response(summary, 200),
              _ => http.Response(jsonEncode({'detail': 'No per-channel results yet: run scripts/train_models.py'}), 503),
            }));
    await tester.pumpWidget(SpacecraftAiApp(api: api));
    // the "online" light pulses forever, so wait a fixed time instead of pumpAndSettle
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Comparison table'.toUpperCase()), findsOneWidget);
    expect(find.text('Neural network (NumPy)'), findsWidgets);
    expect(find.text('0.447'), findsOneWidget); // best F1: the NumPy network
  });
}
