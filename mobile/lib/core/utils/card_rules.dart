import '../formatters/colombo_time.dart';

/// The card brands the demo checkout accepts.
enum CardBrand {
  visa('Visa'),
  mastercard('Mastercard');

  const CardBrand(this.label);

  final String label;
}

/// The checks of the demo card form. Pure Dart.
///
/// Like `Validators`, each check returns the problem as a sentence for
/// the user, or null when the value is acceptable. Nothing here keeps or
/// prints a card number.
class CardRules {
  const CardRules._();

  /// Visa and Mastercard numbers both have sixteen digits.
  static const int numberLength = 16;
  static const int securityCodeLength = 3;

  /// Only the digits of [text]: "4242 4242" gives "42424242".
  static String digitsOf(String? text) =>
      (text ?? '').replaceAll(RegExp(r'\D'), '');

  /// The digits in groups of four, as printed on a card.
  static String grouped(String? text) {
    final digits = digitsOf(text);
    final groups = [
      for (var i = 0; i < digits.length; i += 4)
        digits.substring(i, i + 4 > digits.length ? digits.length : i + 4),
    ];
    return groups.join(' ');
  }

  /// The brand, known from the first digits; null while it cannot be
  /// told or for a brand the checkout does not accept.
  static CardBrand? brandOf(String? number) {
    final digits = digitsOf(number);
    if (digits.startsWith('4')) return CardBrand.visa;
    final two = digits.length < 2 ? null : int.parse(digits.substring(0, 2));
    if (two != null && two >= 51 && two <= 55) return CardBrand.mastercard;
    final four = digits.length < 4 ? null : int.parse(digits.substring(0, 4));
    if (four != null && four >= 2221 && four <= 2720) {
      return CardBrand.mastercard;
    }
    return null;
  }

  /// The last four digits: all of a card number that is ever sent.
  static String last4(String? number) {
    final digits = digitsOf(number);
    return digits.length <= 4 ? digits : digits.substring(digits.length - 4);
  }

  /// The check digit every real card number carries (the Luhn formula):
  /// it catches a mistyped digit before anything is sent.
  static bool passesLuhn(String digits) {
    if (digits.isEmpty) return false;
    var sum = 0;
    for (var i = 0; i < digits.length; i++) {
      var digit = int.parse(digits[digits.length - 1 - i]);
      if (i.isOdd) {
        digit *= 2;
        if (digit > 9) digit -= 9;
      }
      sum += digit;
    }
    return sum % 10 == 0;
  }

  static String? number(String? value) {
    final digits = digitsOf(value);
    if (digits.isEmpty) return 'Enter the card number';
    if (digits.length != numberLength) {
      return 'A card number has 16 digits';
    }
    if (brandOf(digits) == null) return 'Enter a Visa or Mastercard number';
    return passesLuhn(digits) ? null : 'Check the card number';
  }

  /// [value] is `MM/YY`. A card is good until the end of its month.
  static String? expiry(String? value, Day today) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return 'Enter the expiry date';
    final match = RegExp(r'^(\d{2})/(\d{2})$').firstMatch(text);
    if (match == null) return 'Use the format MM/YY';
    final month = int.parse(match.group(1)!);
    final year = 2000 + int.parse(match.group(2)!);
    if (month < 1 || month > 12) return 'The month must be 01 to 12';
    final thisMonth = Month(today.year, today.month);
    final expired = Month(year, month).compareTo(thisMonth) < 0;
    return expired ? 'This card has expired' : null;
  }

  static String? securityCode(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return 'Enter the security code';
    return RegExp(r'^\d{3}$').hasMatch(text)
        ? null
        : 'The security code has 3 digits';
  }

  static String? holder(String? value) =>
      (value ?? '').trim().length < 2 ? 'Enter the name on the card' : null;
}

/// What was typed into the card form. It lives only while a payment is
/// being checked and sent: it has no `toJson` and is never stored.
class CardEntry {
  const CardEntry({
    this.number = '',
    this.expiry = '',
    this.securityCode = '',
    this.holder = '',
  });

  final String number;

  /// `MM/YY`.
  final String expiry;
  final String securityCode;
  final String holder;

  /// Never the number: an entry that is printed by mistake shows nothing.
  @override
  String toString() => 'CardEntry(hidden)';
}
