/// Lebanese pounds to a dollar: the central bank's rate since early 2024.
/// Budgets and prices are kept in dollars, which is what most menus use.
const poundsPerDollar = 89500;

/// The amounts to choose a budget from in Settings, in dollars.
const budgetChoices = <double>[3, 5, 8, 10, 15, 20, 30];

/// An amount of money in a question: "$5", "5 دولار", "450,000 LL", "450 ألف",
/// or a bare number after "under".
///
/// A lone number is otherwise a time ("by 6"), so this is looked for first.
final moneyPattern = RegExp(
  r'(^|[^\p{L}\p{N}.,:$]|(?<![\p{L}\p{N}])[بلو]ـ?)'
  '(?:'
  // "under 5", but not "under 5 min" or "under 5 dollars".
  '(?<=(?:$_under)\\s*)($_number)(?!\\s*[:%]|\\s*(?:$_other|$_thousand|$_million|$_dollar|$_pound))'
  // With a currency, or in thousands or millions.
  '|(\\\$\\s*)?($_number)(?:\\s*($_thousand|$_million))?(?:\\s*($_dollar|$_pound))?'
  ')'
  r'(?![\p{L}\p{N}]|[.,]\d)',
  caseSensitive: false,
  unicode: true,
);

const _number = r'\d{1,3}(?:[,.]\d{3})+|\d+(?:[.,]\d{1,2})?';
const _thousand = r'k|thousand|alf|2alf|alef|[أا]لف|[آا]لاف';
const _million = r'million|malyoun|malyon|mlyoun|مليون';
const _dollar = r'\$|usd|dollars?|bucks|dolar|دولار(?:ات)?';
const _pound = r'l\.?l\.?|lbp|liras?|lebanese pounds?|pounds?|ل\.?\s?ل\.?|لير[ةه]|ليرات';
const _other =
    r'(?:am|pm|a\.m|p\.m|min|mins|minutes?|hours?|hr|hrs|h|km|kilomet\p{L}*|دقيقة|دقائق|دقايق|ساعة|ساعات|كم|كيلو\p{L}*)(?![\p{L}])';
const _under = r'under|below|less than|at most|max|maximum|up to|budget(?: of| is)?|[أا]قل من|تحت';

/// The dollars in a match of [moneyPattern], or null when it is only a number.
double? dollarsIn(RegExpMatch m) {
  double number(String s) => RegExp(r'^\d{1,3}(?:[,.]\d{3})+$').hasMatch(s)
      ? double.parse(s.replaceAll(RegExp('[,.]'), ''))
      : double.parse(s.replaceAll(',', '.'));

  if (m[2] case final bare?) {
    final n = number(bare);
    return n < 1000 ? n : n / poundsPerDollar;
  }
  final sign = m[3], size = m[5], currency = m[6];
  if (sign == null && size == null && currency == null) return null;
  var n = number(m[4]!);
  if (size != null) {
    n *= RegExp('^(?:$_million)\$', caseSensitive: false).hasMatch(size) ? 1000000 : 1000;
  }
  if (sign != null || RegExp('^(?:$_dollar)\$', caseSensitive: false).hasMatch(currency ?? '')) {
    return n;
  }
  // "450 lira" is how people say 450,000.
  if (n < 10000) n *= 1000;
  return n / poundsPerDollar;
}

/// "$3", "$2.50".
String dollars(double d) =>
    '\$${d == d.roundToDouble() ? d.toStringAsFixed(0) : d.toStringAsFixed(2)}';

/// "about 450,000", to the nearest 10,000 pounds.
String poundsFor(double d) {
  final n = (d * poundsPerDollar / 10000).round() * 10000;
  return n.toString().replaceAllMapped(RegExp(r'(?<=\d)(?=(?:\d{3})+$)'), (_) => ',');
}
