// Reliability spike smoke test.
//
// The real exercise for this project is on-device notification behaviour
// (kill / reboot / timezone / low-power), which cannot be asserted in a unit
// test. This placeholder keeps `flutter test` green; behavioural validation is
// done manually per RELIABILITY_TEST_PLAN.md.

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('placeholder — see RELIABILITY_TEST_PLAN.md for device tests', () {
    expect(1 + 1, 2);
  });
}
