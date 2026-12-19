// The opening animation: plays for its full length, a tap skips it, and it
// doesn't play when the phone asks for no animations.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sawai/screens/splash_screen.dart';

void main() {
  Future<List<int>> show(WidgetTester tester, {bool noAnimations = false}) async {
    final done = <int>[];
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(disableAnimations: noAnimations),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: SplashScreen(onDone: () => done.add(1)),
        ),
      ),
    );
    return done;
  }

  testWidgets('Plays wordmark → icon, then hands over', (tester) async {
    final done = await show(tester);
    expect(SplashScreen.duration, const Duration(milliseconds: 2750));

    await tester.pump(const Duration(milliseconds: 2700));
    expect(done, isEmpty, reason: 'the icon is still held');

    await tester.pumpAndSettle();
    expect(done, [1]);
  });

  testWidgets('A tap skips it, once', (tester) async {
    final done = await show(tester);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byType(SplashScreen));
    expect(done, [1]);

    await tester.pumpAndSettle();
    expect(done, [1], reason: 'the end of the animation doesn\'t call it again');
  });

  testWidgets('No animation when the phone asks for none', (tester) async {
    final done = await show(tester, noAnimations: true);
    await tester.pump();
    expect(done, [1]);
  });
}
