import 'package:flutter/services.dart';

import '../../../core/utils/card_rules.dart';

/// Groups a card number in fours while it is typed: "4242 4242 4242 4242".
/// Anything that is not a digit is dropped, and so is a seventeenth digit.
class CardNumberFormatter extends TextInputFormatter {
  const CardNumberFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = CardRules.digitsOf(newValue.text);
    if (digits.length > CardRules.numberLength) {
      digits = digits.substring(0, CardRules.numberLength);
    }
    final text = CardRules.grouped(digits);
    // The cursor stays behind the digit it was behind, wherever the
    // spaces now are.
    final cursor = newValue.selection.baseOffset.clamp(0, newValue.text.length);
    final digitsBefore = CardRules.digitsOf(
      newValue.text.substring(0, cursor),
    ).length;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(
        offset: _offsetAfter(digitsBefore, text),
      ),
    );
  }

  /// Where the cursor sits in [grouped] after [count] digits.
  static int _offsetAfter(int count, String grouped) {
    if (count <= 0) return 0;
    var seen = 0;
    for (var i = 0; i < grouped.length; i++) {
      if (grouped[i] != ' ') seen++;
      if (seen == count) return i + 1;
    }
    return grouped.length;
  }
}

/// Writes an expiry date as `MM/YY` while it is typed: the slash appears
/// by itself, and a first digit above 1 becomes a month ("5" gives "05/").
class ExpiryFormatter extends TextInputFormatter {
  const ExpiryFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = CardRules.digitsOf(newValue.text);
    final typing = newValue.text.length > oldValue.text.length;
    if (typing && digits.length == 1 && int.parse(digits) > 1) {
      digits = '0$digits';
    }
    if (digits.length > 4) digits = digits.substring(0, 4);
    // While deleting, "12/" must be allowed to become "12" again.
    final slash = digits.length > 2 || (digits.length == 2 && typing);
    final text = slash
        ? '${digits.substring(0, 2)}/${digits.substring(2)}'
        : digits;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
