import 'package:material_ui/material_ui.dart';

import '../../../core/utils/card_rules.dart';

/// The text fields of the checkout. They belong to the checkout screen
/// and exist only while it is open: nothing typed here is stored, and
/// [clear] empties them as soon as a payment attempt is over.
class CheckoutFields {
  final TextEditingController cardNumber = TextEditingController();
  final TextEditingController expiry = TextEditingController();
  final TextEditingController securityCode = TextEditingController();
  final TextEditingController holder = TextEditingController();
  final TextEditingController walletNumber = TextEditingController();

  /// What the card form holds right now.
  CardEntry get card => CardEntry(
    number: cardNumber.text,
    expiry: expiry.text,
    securityCode: securityCode.text,
    holder: holder.text,
  );

  /// Writes [entry] into the card form (a test card).
  void fill(CardEntry entry) {
    cardNumber.text = entry.number;
    expiry.text = entry.expiry;
    securityCode.text = entry.securityCode;
    holder.text = entry.holder;
  }

  void clear() {
    cardNumber.clear();
    expiry.clear();
    securityCode.clear();
    holder.clear();
    walletNumber.clear();
  }

  void dispose() {
    cardNumber.dispose();
    expiry.dispose();
    securityCode.dispose();
    holder.dispose();
    walletNumber.dispose();
  }
}
