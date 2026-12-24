import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/learn/learned.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/shop_habits.dart';
import 'package:sawai/stops/poi.dart';
import 'package:sawai/suggest/engine.dart';
import 'package:sawai/suggest/record.dart';
import 'package:sawai/trips/suggestion_notice.dart';

/// A suggestion's own notification: what it says, how long it stays, and
/// how the driver's answer comes back.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('sawai/suggestion');
  final calls = <MethodCall>[];
  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (c) async {
      calls.add(c);
      return null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  final learned = Learned(
    places: [
      Place(id: 1, lat: 0, lng: 0, visits: 20),
      Place(id: 2, lat: 1, lng: 1, visits: 15),
      Place(id: 3, lat: 2, lng: 2, visits: 4, name: 'Saydaliyat Nour'),
    ],
    kinds: const {1: PlaceKind.home, 2: PlaceKind.campus, 3: PlaceKind.other},
    routines: const [],
    daysRecorded: 20,
  );
  Suggestion s({int dest = 1}) => Suggestion(
    at: 2,
    stop: 3,
    dest: dest,
    departAt: DateTime(2026, 12, 18, 16, 5),
    arriveAt: DateTime(2026, 12, 18, 17, 22),
    promised: DateTime(2026, 12, 18, 17, 30),
    dwell: const Duration(minutes: 8),
    weekdays: const {5},
  );

  test('says the stop, the promise and the two answers', () async {
    await showSuggestionNotice(7, s(), learned, now: DateTime(2026, 12, 18, 15, 40), arabic: false);
    expect(calls.single.method, 'show');
    final a = calls.single.arguments as Map;
    expect(a['id'], 7);
    expect(a['title'], 'Saydaliyat Nour on your way');
    expect(a['text'], 'You can stop and still be home by 5:30 PM.');
    expect(a['add'], 'Add stop');
    expect(a['straight'], 'Go straight home');
    // And what it says once they add it.
    expect(a['addedTitle'], 'Your stop: Saydaliyat Nour');
    expect(a['addedText'], 'Home by 5:30 PM with this stop.');
    expect(a['directions'], 'Directions');
  });

  test('for a kind of shop, names the one to stop at', () async {
    final base = s();
    final cafe = Suggestion(
      at: base.at,
      stop: anyShop(Category.cafe),
      dest: base.dest,
      departAt: base.departAt,
      arriveAt: base.arriveAt,
      promised: base.promised,
      dwell: base.dwell,
      weekdays: base.weekdays,
      shop: const ShopStop(
        Poi(id: 1, category: Category.cafe, lat: 0, lng: 0, name: 'Café Younes'),
        alongM: 900,
      ),
    );
    await showSuggestionNotice(
      7,
      cafe,
      learned,
      now: DateTime(2026, 12, 18, 15, 40),
      arabic: false,
    );
    final a = calls.single.arguments as Map;
    expect(a['title'], 'Café on your way: Café Younes');
    expect(a['text'], 'You can stop and still be home by 5:30 PM.');
  });

  test('in Arabic, and to somewhere else than home', () async {
    await showSuggestionNotice(
      7,
      s(dest: 2),
      learned,
      now: DateTime(2026, 12, 18, 15, 40),
      arabic: true,
    );
    final a = calls.single.arguments as Map;
    expect(a['add'], 'إضافة التوقف');
    expect(a['straight'], 'مباشرةً');
    expect(a['text'], contains('5:30'));
  });

  test('goes away 20 minutes after the usual departure', () async {
    await showSuggestionNotice(7, s(), learned, now: DateTime(2026, 12, 18, 15, 40), arabic: false);
    expect((calls.single.arguments as Map)['forMs'], const Duration(minutes: 45).inMilliseconds);
  });

  test('an answer on the notification comes back with its suggestion', () async {
    final got = <(int, SuggestionResponse)>[];
    onSuggestionAnswer((id, r) => got.add((id, r)));
    addTearDown(() => onSuggestionAnswer(null));
    Future<void> answer(Object? args) => messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(MethodCall('answer', args)),
      (_) {},
    );
    await answer({'id': 7, 'answer': 'add'});
    await answer({'id': 8, 'answer': 'straight'});
    await answer({'id': 9, 'answer': 'something else'});
    await answer(null);
    expect(got, [(7, SuggestionResponse.add), (8, SuggestionResponse.straight)]);
  });

  test('is taken back, and does nothing where there is no such channel', () async {
    await hideSuggestionNotice();
    expect(calls.single.method, 'hide');
    messenger.setMockMethodCallHandler(channel, null);
    await hideSuggestionNotice();
    await showSuggestionNotice(7, s(), learned, now: DateTime(2026, 12, 18, 15, 40), arabic: false);
  });
}
