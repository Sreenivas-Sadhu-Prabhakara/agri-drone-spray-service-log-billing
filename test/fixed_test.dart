import 'package:drone_spray_log/domain/billing.dart';
import 'package:drone_spray_log/domain/fixed.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parse refuses more decimals than held, never rounds', () {
    expect(parseRupees('650'), 65000);
    expect(parseRupees('1,200.75'), 120075);
    expect(parseRupees('650.555'), isNull);
    expect(parseMilli('1.248'), 1248);
    expect(parseMilli('1.2485'), isNull);
    expect(parseMilli('-1'), isNull);
    expect(parseMilli(''), isNull);
  });

  test('rupees print grouped the Indian way', () {
    expect(formatRupees(152555), '₹1,525.55');
    expect(formatRupees(123456789), '₹12,34,567.89');
    expect(formatRupees(5), '₹0.05');
    expect(formatRupees(-81120), '-₹811.20');
  });

  test('bill = rate × area, rounded half up to the paisa, once', () {
    // ₹650/acre × 1.248 ac = ₹811.20 exactly.
    expect(amountFor(65000, 1248), 81120);
    // ₹733.33 × 1.248 = 915.19584 → ₹915.20.
    expect(amountFor(73333, 1248), 91520);
    // Half a paisa rounds up: ₹0.01 × 0.5 ac = 0.5 paisa → 1 paisa.
    expect(amountFor(1, 500), 1);
    expect(amountFor(1, 499), 0);
  });

  test('acres to hectares exactly', () {
    expect(milliAcresToHaE4(1000), 4047); // 0.40468564224 → 0.4047
    expect(formatArea(1248), '1.248 acres (0.5050 ha)');
  });
}
