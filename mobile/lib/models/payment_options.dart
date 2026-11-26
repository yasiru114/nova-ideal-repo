import 'enums.dart';
import 'json.dart';

/// One way of paying that the checkout offers (`PaymentMethodOption`).
class PaymentOption {
  const PaymentOption({
    this.method,
    this.label,
    this.description,
    this.providers = const [],
  });

  factory PaymentOption.fromJson(JsonMap json) => PaymentOption(
    method: parseWire(PaymentMethod.values, json['method']),
    label: asString(json['label']),
    description: asString(json['description']),
    providers: asStringList(json['providers']),
  );

  /// Null when the server offers a way of paying this version does not
  /// know; the checkout leaves such an option out.
  final PaymentMethod? method;
  final String? label;
  final String? description;

  /// The banks or wallets to choose from. Empty for a card.
  final List<String> providers;

  JsonMap toJson() => withoutNulls({
    'method': method?.wire,
    'label': label,
    'description': description,
    'providers': providers,
  });
}

/// A card number of the demo payment provider and what paying with it
/// does (`TestCard`).
class TestCard {
  const TestCard({required this.number, this.outcome, this.label});

  factory TestCard.fromJson(JsonMap json) => TestCard(
    number: asString(json['number']) ?? '',
    outcome: parseWire(PaymentStatus.values, json['outcome']),
    label: asString(json['label']),
  );

  final String number;
  final PaymentStatus? outcome;
  final String? label;

  /// True for the card whose payment goes through.
  bool get approves => outcome == PaymentStatus.success;

  JsonMap toJson() => withoutNulls({
    'number': number,
    'outcome': outcome?.wire,
    'label': label,
  });
}

/// What the checkout shows (`PaymentOptionsDto`): the ways of paying, the
/// demo notice and the test cards. The server's lists are the source of
/// truth; the app has no banks, wallets or card numbers of its own.
class PaymentOptions {
  const PaymentOptions({
    this.demo = false,
    this.notice,
    this.methods = const [],
    this.testCards = const [],
  });

  factory PaymentOptions.fromJson(JsonMap json) => PaymentOptions(
    demo: asBool(json['demo']),
    notice: asString(json['notice']),
    methods: asList(json['methods'], PaymentOption.fromJson),
    testCards: asList(json['testCards'], TestCard.fromJson),
  );

  /// True while payments are simulated and no money moves.
  final bool demo;

  /// The server's sentence about the demo, shown above the form.
  final String? notice;
  final List<PaymentOption> methods;
  final List<TestCard> testCards;

  /// The options this version can show a form for.
  List<PaymentOption> get usable => [
    for (final option in methods)
      if (option.method != null) option,
  ];

  /// The server's entry for [method]; null when it is not offered.
  PaymentOption? option(PaymentMethod? method) {
    // "No method chosen" must not match an option this version does not
    // know, whose method is null too.
    if (method == null) return null;
    for (final option in methods) {
      if (option.method == method) return option;
    }
    return null;
  }

  JsonMap toJson() => withoutNulls({
    'demo': demo,
    'notice': notice,
    'methods': [for (final option in methods) option.toJson()],
    'testCards': [for (final card in testCards) card.toJson()],
  });
}
