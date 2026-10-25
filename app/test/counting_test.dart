import 'package:flutter_test/flutter_test.dart';

import 'package:app/core/counting/running_total.dart';

void main() {
  test('accumulates multiple scans and resets', () {
    final total = RunningTotal();

    total.add(['bill_100', 'coin_5']);
    total.add(['bill_100', 'coin_025']);

    expect(
      total.valueFor(
        (className) =>
            {'bill_100': 100.0, 'coin_5': 5.0, 'coin_025': 0.25}[className]!,
      ),
      205.25,
    );
    expect(total.counts['bill_100'], 2);

    total.reset();

    expect(total.isEmpty, isTrue);
    expect(total.counts, isEmpty);
  });
}
