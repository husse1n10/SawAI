// Amounts of money in a question, in dollars and in pounds, and how a budget is
// written.

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/ask/redact.dart';
import 'package:sawai/learn/learned.dart';
import 'package:sawai/stops/money.dart';

void main() {
  final now = DateTime(2027, 2, 1, 15);
  Redacted r(String q) => redact(q, Learned.empty, now);

  test('dollars, however they are written', () {
    for (final q in [
      r'under $5',
      r'under $ 5',
      r'under 5$',
      'under 5 dollars',
      'under 5 USD',
      'under 5 bucks',
      'under 5',
      'less than 5',
      'budget of 5',
      'أقل من 5 دولار',
      'اقل من ٥',
      r'تحت ٥$',
    ]) {
      expect(r(q).money, {'M1': 5.0}, reason: q);
      expect(r(q).times, isEmpty, reason: q);
      expect(r(q).text, isNot(contains(RegExp(r'[\d$٥]\d*(?<!M1)'))), reason: r(q).text);
    }
    expect(r(r'with $7.50').money, {'M1': 7.5});
    expect(r(r'بـ3$').text, 'بـM1');
    expect(r(r'ب3$').text, 'بM1');
  });

  test('pounds, in full, in thousands and the way people say them', () {
    for (final q in [
      '450,000 LL',
      '450.000 L.L.',
      '450000 lira',
      '450 alf',
      '450k',
      '450 thousand',
      '450 ألف',
      '450 الف ليرة',
      '٤٥٠ ألف ل.ل.',
      '450 ليرة',
      '0.45 million',
    ]) {
      expect(r(q).money['M1'], closeTo(5.03, 0.01), reason: q);
      expect(r(q).text.trim(), startsWith('M1'), reason: q);
    }
    expect(r('مليون ليرة').money, isEmpty, reason: 'no number to read');
    expect(r('1 مليون').money['M1'], closeTo(11.17, 0.01));
  });

  test('times, lengths and other numbers are not money', () {
    for (final (q, text) in [
      ('home by 6', 'home by T1'),
      ('home by 6:30', 'home by T1'),
      ('by 6 pm', 'by T1'),
      ('less than 20 min away', 'less than 20 min away'),
      ('under 5 km', 'under 5 km'),
      ('أقل من 10 دقايق', 'أقل من 10 دقايق'),
    ]) {
      expect(r(q).money, isEmpty, reason: q);
      expect(r(q).text, text, reason: q);
    }
    expect(r('call 70123456').text, 'call #');
  });

  test('a price and a time in one question', () {
    final q = r(r'Pizza under $8 and home by 7?');
    expect(q.text, 'Pizza under M1 and home by T1?');
    expect(q.money, {'M1': 8.0});
    expect(q.times, {'T1': 19 * 60});
    // Without the sign too.
    expect(r('food under 8 and home by 7').text, 'food under M1 and home by T1');
  });

  test('how amounts are written', () {
    expect([dollars(3), dollars(2.5), dollars(10)], [r'$3', r'$2.50', r'$10']);
    expect([poundsFor(5), poundsFor(30)], ['450,000', '2,690,000']);
  });
}
