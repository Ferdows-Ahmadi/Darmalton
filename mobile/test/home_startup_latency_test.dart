import 'package:flutter/foundation.dart' show debugPrint;
import 'package:darmalton_pharmacy/src/features/home/home_feed.dart';
import 'package:flutter_test/flutter_test.dart';
import 'v2_home_feed_test.dart' as fixtures;

void main() {
  test('first product page is usable within one network round trip', () async {
    final measurements = <int>[];
    final requests = <int>[];
    for (var run = 0; run < 5; run++) {
      var calls = 0;
      final scope = fixtures.container(
        fixtures.Pages((number) async {
          calls++;
          await Future<void>.delayed(const Duration(milliseconds: 75));
          return HomePage([fixtures.product('sku-$number')], 100, number + 1);
        }),
      );
      final watch = Stopwatch()..start();
      await scope.read(homeFeedProvider.future);
      measurements.add(watch.elapsedMilliseconds);
      requests.add(calls);
    }
    debugPrint(
      'Home first catalogue page, 75 ms/page fixture: '
      '${measurements.join(', ')} ms; requests: ${requests.join(', ')}',
    );
    expect(requests, everyElement(1));
  });
}
