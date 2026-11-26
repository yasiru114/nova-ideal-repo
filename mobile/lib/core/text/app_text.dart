import 'package:flutter/widgets.dart';

/// How every screen writes a sentence: `context.tr('Mark absent')`.
///
/// The app is in English. A value that changes is written as `{name}` in
/// the sentence and passed beside it:
/// `context.tr('Hi {name}', {'name': 'Nadeesha'})` gives "Hi Nadeesha".
extension AppText on BuildContext {
  String tr(String sentence, [Map<String, Object?> values = const {}]) =>
      fillIn(sentence, values);
}

/// Puts each of [values] in the place of its `{name}` in [sentence].
/// A missing value leaves nothing behind, never the word "null".
String fillIn(String sentence, Map<String, Object?> values) {
  var text = sentence;
  values.forEach((name, value) {
    text = text.replaceAll('{$name}', '${value ?? ''}');
  });
  return text;
}
