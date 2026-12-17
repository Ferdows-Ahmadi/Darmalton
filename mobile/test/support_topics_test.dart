import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/support/support_center.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const original = ['prescription', 'order', 'payment', 'return'];
  const additions = [
    'account',
    'availability',
    'delivery',
    'complaint',
    'general',
  ];
  test('Older support channels never receive unadvertised new topic codes', () {
    for (final value in [
      null,
      'account',
      ['unknown'],
      [null, 123],
    ]) {
      expect(supportTopicsFor(value), original);
    }
    expect(supportTopicsFor(['general', 'general', 'unknown']), [
      ...original,
      'general',
    ]);
    expect(supportTopicsFor([...original, ...additions]), [
      ...original,
      ...additions,
    ]);
  });

  test(
    'New support topics have localized labels while unknown history remains readable',
    () {
      addTearDown(() => DariStrings.configure('fa'));
      DariStrings.configure('en');
      final english = additions.map(supportTopicTitle).toList();
      expect(english, [
        'Account help',
        'Product availability',
        'Delivery problem',
        'Complaint',
        'General question',
      ]);
      expect(supportTopicTitle('future-topic'), 'Support');
      for (final language in ['fa', 'ps']) {
        DariStrings.configure(language);
        final localized = additions.map(supportTopicTitle).toSet();
        expect(localized, hasLength(additions.length));
        expect(localized.intersection(english.toSet()), isEmpty);
        expect(
          supportTopicTitle('future-topic'),
          isNot(contains('future-topic')),
        );
      }
    },
  );
}
