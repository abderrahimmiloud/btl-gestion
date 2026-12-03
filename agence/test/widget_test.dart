import 'package:flutter_test/flutter_test.dart';

import 'package:btl_agence/services/format.dart';

void main() {
  test('montants', () {
    expect(money(120000), '120 000 DA');
  });
}
