import 'package:flutter_test/flutter_test.dart';

import 'package:btl_gestion/services/format.dart';

void main() {
  test('montants', () {
    expect(money(12500), '12 500 DA');
    expect(money(0), '0 DA');
  });

  test('montant en lettres', () {
    expect(numberToFrench(12500), 'douze mille cinq cents');
    expect(numberToFrench(80), 'quatre-vingts');
    expect(numberToFrench(71), 'soixante et onze');
    expect(numberToFrench(200000), 'deux cent mille');
  });
}
