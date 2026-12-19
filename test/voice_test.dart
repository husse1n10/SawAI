import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/voice/voice.dart';

void main() {
  test('English: units in full, dots between facts become pauses', () {
    expect(
      spoken('Home around 5:14 PM, 46\u00A0min before 6:00 PM.', arabic: false),
      'Home around 5:14 PM, 46 minutes before 6:00 PM.',
    );
    expect(spoken('1\u00A0min', arabic: false), '1 minute');
    expect(spoken('1\u00A0h\u00A010\u00A0min', arabic: false), '1 hour 10 minutes');
    expect(spoken('2\u00A0h', arabic: false), '2 hours');
    expect(
      spoken('adds about 6\u00A0min · Home by 5:25 PM', arabic: false),
      'adds about 6 minutes, Home by 5:25 PM',
    );
    expect(spoken('Within 300 m of the road', arabic: false), 'Within 300 metres of the road');
    expect(spoken('sent \u2068P1 to T1\u2069', arabic: false), 'sent P1 to T1');
  });

  test('Arabic: times say morning or evening, and metres are not mistaken for them', () {
    expect(
      spoken('نحو 5:14 م، قبل 6:00 م بـ46\u00A0د.', arabic: true),
      'نحو 5:14 مساءً، قبل 6:00 مساءً بـ46 دقيقة.',
    );
    expect(spoken('انطلق قبل 7:45 ص', arabic: true), 'انطلق قبل 7:45 صباحًا');
    expect(spoken('على بُعد 300 م أو أقل', arabic: true), 'على بُعد 300 متر أو أقل');
    expect(spoken('1\u00A0س\u00A010\u00A0د', arabic: true), '1 ساعة 10 دقيقة');
  });
}
