import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/core/formatters/colombo_time.dart';
import 'package:novasys_mobile/core/utils/card_rules.dart';
import 'package:novasys_mobile/models/payment_options.dart';

import '../support/fixtures.dart';

/// The checks of the demo card form. The card numbers used here are the
/// well-known test numbers of payment providers, never a real card.
void main() {
  // The two test cards of the demo backend.
  const approved = '4242 4242 4242 4242';
  const declined = '4000 0000 0000 0002';

  group('reading what was typed', () {
    test('only the digits count', () {
      expect(CardRules.digitsOf('4242 4242-4242.4242'), '4242424242424242');
      expect(CardRules.digitsOf('abc'), '');
      expect(CardRules.digitsOf(null), '');
    });

    test('the digits are shown in groups of four, as on a card', () {
      expect(CardRules.grouped('4242424242424242'), approved);
      expect(CardRules.grouped('42424'), '4242 4');
      expect(CardRules.grouped('4242'), '4242');
      expect(CardRules.grouped('4 2 4 2 4 2'), '4242 42');
      expect(CardRules.grouped(''), '');
      expect(CardRules.grouped(null), '');
    });

    test('the last four digits: all of a number that is ever sent', () {
      expect(CardRules.last4(approved), '4242');
      expect(CardRules.last4(declined), '0002');
      expect(CardRules.last4('123'), '123');
      expect(CardRules.last4(''), '');
    });
  });

  group('the brand', () {
    test('Visa starts with 4, and is known from the first digit', () {
      expect(CardRules.brandOf('4'), CardBrand.visa);
      expect(CardRules.brandOf(approved), CardBrand.visa);
      expect(CardBrand.visa.label, 'Visa');
    });

    test('Mastercard starts with 51 to 55 or with 2221 to 2720', () {
      expect(CardRules.brandOf('51'), CardBrand.mastercard);
      expect(CardRules.brandOf('5555 5555 5555 4444'), CardBrand.mastercard);
      expect(CardRules.brandOf('2221'), CardBrand.mastercard);
      expect(CardRules.brandOf('2720 99'), CardBrand.mastercard);
      expect(CardBrand.mastercard.label, 'Mastercard');
    });

    test('too few digits, or another brand: not known', () {
      expect(CardRules.brandOf(''), isNull);
      expect(CardRules.brandOf(null), isNull);
      // One digit of a Mastercard is not enough to tell.
      expect(CardRules.brandOf('5'), isNull);
      expect(CardRules.brandOf('222'), isNull);
      expect(CardRules.brandOf('50'), isNull);
      expect(CardRules.brandOf('56'), isNull);
      expect(CardRules.brandOf('2220'), isNull);
      expect(CardRules.brandOf('2721'), isNull);
      // American Express and Discover.
      expect(CardRules.brandOf('3782 822463 10005'), isNull);
      expect(CardRules.brandOf('6011 1111 1111 1117'), isNull);
    });
  });

  group('the card number', () {
    test('the check digit catches a mistyped digit', () {
      expect(CardRules.passesLuhn('4242424242424242'), isTrue);
      expect(CardRules.passesLuhn('4000000000000002'), isTrue);
      expect(CardRules.passesLuhn('4242424242424241'), isFalse);
      // Two neighbouring digits swapped.
      expect(CardRules.passesLuhn('4242424242424224'), isFalse);
      expect(CardRules.passesLuhn(''), isFalse);
    });

    test('the test cards the server lists are accepted', () {
      final options = PaymentOptions.fromJson(fixtureMap('payment_options'));
      expect(options.testCards.map((card) => card.number), [
        approved,
        declined,
      ]);
      for (final card in options.testCards) {
        expect(CardRules.number(card.number), isNull, reason: card.number);
      }
    });

    test('a Mastercard is accepted too', () {
      expect(CardRules.number('5555 5555 5555 4444'), isNull);
      expect(CardRules.number('2223003122003222'), isNull);
    });

    test('what is wrong is said in a sentence', () {
      expect(CardRules.number(''), 'Enter the card number');
      expect(CardRules.number(null), 'Enter the card number');
      expect(CardRules.number('4242 4242 4242'), 'A card number has 16 digits');
      expect(
        CardRules.number('4242 4242 4242 4242 4'),
        'A card number has 16 digits',
      );
      expect(
        CardRules.number('6011 1111 1111 1117'),
        'Enter a Visa or Mastercard number',
      );
      expect(CardRules.number('4242 4242 4242 4241'), 'Check the card number');
    });
  });

  group('the expiry date', () {
    const today = Day(2026, 11, 25);

    test('a card is good until the end of its month', () {
      expect(CardRules.expiry('11/26', today), isNull);
      expect(CardRules.expiry('12/26', today), isNull);
      expect(CardRules.expiry('01/27', today), isNull);
      expect(CardRules.expiry(' 11/28 ', today), isNull);
    });

    test('the month before, or a year ago: expired', () {
      expect(CardRules.expiry('10/26', today), 'This card has expired');
      expect(CardRules.expiry('12/25', today), 'This card has expired');
    });

    test('what is wrong is said in a sentence', () {
      expect(CardRules.expiry('', today), 'Enter the expiry date');
      expect(CardRules.expiry(null, today), 'Enter the expiry date');
      expect(CardRules.expiry('1128', today), 'Use the format MM/YY');
      expect(CardRules.expiry('11/2028', today), 'Use the format MM/YY');
      expect(CardRules.expiry('1/28', today), 'Use the format MM/YY');
      expect(CardRules.expiry('13/28', today), 'The month must be 01 to 12');
      expect(CardRules.expiry('00/28', today), 'The month must be 01 to 12');
    });
  });

  test('the security code has three digits', () {
    expect(CardRules.securityCode('123'), isNull);
    expect(CardRules.securityCode(' 123 '), isNull);
    expect(CardRules.securityCode(''), 'Enter the security code');
    expect(CardRules.securityCode(null), 'Enter the security code');
    expect(CardRules.securityCode('12'), 'The security code has 3 digits');
    expect(CardRules.securityCode('1234'), 'The security code has 3 digits');
    expect(CardRules.securityCode('12a'), 'The security code has 3 digits');
  });

  test('the name on the card', () {
    expect(CardRules.holder('N Perera'), isNull);
    expect(CardRules.holder('Li'), isNull);
    expect(CardRules.holder(''), 'Enter the name on the card');
    expect(CardRules.holder(' A '), 'Enter the name on the card');
    expect(CardRules.holder(null), 'Enter the name on the card');
  });

  test('a card entry that is printed by mistake shows nothing of the card', () {
    const entry = CardEntry(
      number: approved,
      expiry: '11/28',
      securityCode: '123',
      holder: 'N Perera',
    );

    expect('$entry', 'CardEntry(hidden)');
    expect('$entry', isNot(contains('4242')));
  });
}
