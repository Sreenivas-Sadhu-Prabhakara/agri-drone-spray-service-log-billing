/// Exact decimals held as whole numbers of a fixed fraction. Money is in
/// paise (2 decimals), areas in milli-acres (thousandths of an acre),
/// chemical quantities and water in thousandths of a ml / g / litre. No
/// binary float is used for money, an area that is billed, or a dose.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// Thousandths: areas (milli-acres), chemical quantities, water.
const int milli = 3;

/// Hundredths: paise in a rupee.
const int paiseDecimals = 2;

int pow10(int n) {
  var r = 1;
  for (var i = 0; i < n; i++) {
    r *= 10;
  }
  return r;
}

/// Reads a non-negative decimal (`2`, `2.5`, `0.005`, `1,200.5`) with at most
/// [decimals] fraction digits as a whole number of that fraction, or `null`.
/// A longer fraction is refused, never silently rounded.
int? parseFixed(String raw, int decimals, {int maxWhole = 999999999}) {
  final s = raw.trim().replaceAll(',', '');
  final m = RegExp(r'^(\d{1,9})?(?:\.(\d+))?$').firstMatch(s);
  if (m == null || s.isEmpty || s == '.') return null;
  final frac = m.group(2) ?? '';
  if (frac.length > decimals) return null;
  final whole = int.parse(m.group(1) ?? '0');
  if (whole > maxWhole) return null;
  return whole * pow10(decimals) + int.parse(frac.padRight(decimals, '0'));
}

/// `2500` at 3 decimals → `2.5`; trailing zeros dropped, `0` stays `0`.
String formatFixed(int value, int decimals, {int minFraction = 0}) {
  final neg = value < 0;
  final v = value.abs();
  final p = pow10(decimals);
  final whole = v ~/ p;
  var frac = (v % p).toString().padLeft(decimals, '0');
  while (frac.length > minFraction && frac.endsWith('0')) {
    frac = frac.substring(0, frac.length - 1);
  }
  final s = frac.isEmpty ? '$whole' : '$whole.$frac';
  return neg ? '-$s' : s;
}

String formatMilli(int v) => formatFixed(v, milli);
int? parseMilli(String raw) => parseFixed(raw, milli);

/// `a × b ÷ den`, rounded half up (away from zero for a negative product).
/// Done in [BigInt] so the product cannot overflow.
int mulDivRound(int a, int b, int den) {
  assert(den > 0);
  final top = BigInt.from(a) * BigInt.from(b);
  final d = BigInt.from(den);
  final neg = top.isNegative;
  final q = (top.abs() * BigInt.two + d) ~/ (d * BigInt.two);
  return (neg ? -q : q).toInt();
}

/// Rupees typed by the user (`650`, `650.5`, `1,200.75`) → paise.
int? parseRupees(String raw) => parseFixed(raw, paiseDecimals);

/// `152555` → `₹1,525.55`, grouped the Indian way (`₹12,34,567.00`).
String formatRupees(int paise) {
  final neg = paise < 0;
  final v = paise.abs();
  final whole = (v ~/ 100).toString();
  final frac = (v % 100).toString().padLeft(2, '0');
  String grouped;
  if (whole.length <= 3) {
    grouped = whole;
  } else {
    final last3 = whole.substring(whole.length - 3);
    var rest = whole.substring(0, whole.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    grouped = '${parts.join(',')},$last3';
  }
  return '${neg ? '-' : ''}₹$grouped.$frac';
}

/// Square metres in one international acre, 4046.8564224, as an exact ratio.
const int acreM2Num = 40468564224;
const int acreM2Den = 10000000;

/// Milli-acres → hectares in ten-thousandths (`2347` → `9498` = 0.9498 ha),
/// rounded half up. 1 acre = 0.40468564224 ha.
int milliAcresToHaE4(int milliAcres) =>
    mulDivRound(milliAcres, acreM2Num, acreM2Den * 1000);

/// `2347` → `2.347 acres (0.9498 ha)`.
String formatArea(int milliAcres) =>
    '${formatFixed(milliAcres, milli, minFraction: 3)} acres '
    '(${formatFixed(milliAcresToHaE4(milliAcres), 4, minFraction: 4)} ha)';

/// `2347` → `2.347 ac`.
String formatAcres(int milliAcres) =>
    '${formatFixed(milliAcres, milli, minFraction: 3)} ac';
