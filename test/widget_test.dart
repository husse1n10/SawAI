// Logger screen renders in English and Arabic (RTL) with no overflow.

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sawai/main.dart';
import 'package:sawai/trips/logger_repo.dart';
import 'package:sawai/trips/segmenter.dart';
import 'package:sawai/trips/store.dart';

class FakeRepo extends LoggerRepo {
  FakeRepo({this.items = const []});

  final List<TimelineItem> items;
  bool running = false;

  @override
  Future<bool> isRunning() async => running;

  @override
  Future<DaySummary> summary() async =>
      DaySummary(fixes: 412, stops: 3, drives: 2, lastFix: DateTime(2026, 12, 18, 17, 55));

  @override
  Future<List<TimelineItem>> timeline() async => items;

  @override
  Future<StartResult> start({required bool arabic}) async {
    running = true;
    return StartResult.ok;
  }

  @override
  Future<void> stop() async => running = false;

  @override
  void listen(DataCallback onData) {}

  @override
  void unlisten(DataCallback onData) {}
}

final day = [
  StopItem(start: DateTime(2026, 12, 18, 17, 55), end: null, lat: 33.8463, lng: 35.9020),
  MoveItem(
    start: DateTime(2026, 12, 18, 16, 47),
    end: DateTime(2026, 12, 18, 17, 55),
    distanceM: 21400,
    mode: TripMode.drive,
  ),
  StopItem(
    start: DateTime(2026, 12, 18, 16, 39),
    end: DateTime(2026, 12, 18, 16, 47),
    lat: 33.8195,
    lng: 35.8520,
  ),
];

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> pump(WidgetTester tester, String lang, FakeRepo repo) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(SawApp(repo: repo, initialLocale: Locale(lang)));
    await tester.pumpAndSettle();
  }

  testWidgets('English: off, then recording, with today\'s stops and drives', (tester) async {
    final repo = FakeRepo(items: day);
    await pump(tester, 'en', repo);
    expect(find.text('Trip logger'), findsOneWidget);
    expect(find.text('Off'), findsOneWidget);
    expect(find.text('Drive · 21.4 km'), findsOneWidget);
    expect(find.textContaining('still here'), findsOneWidget);

    await tester.tap(find.text('Start recording'));
    await tester.pumpAndSettle();
    expect(find.text('Recording'), findsOneWidget);
    expect(find.text('Stop'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Arabic: right-to-left and translated', (tester) async {
    await pump(tester, 'ar', FakeRepo(items: day));
    expect(find.text('مسجّل الرحلات'), findsOneWidget);
    expect(find.text('بدء التسجيل'), findsOneWidget);
    final dir = Directionality.of(tester.element(find.text('مسجّل الرحلات')));
    expect(dir, TextDirection.rtl);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Empty day shows a plain hint', (tester) async {
    await pump(tester, 'en', FakeRepo());
    expect(find.textContaining('Nothing yet'), findsOneWidget);
  });
}
