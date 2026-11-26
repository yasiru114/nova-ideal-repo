import 'package:material_ui/material_ui.dart';

/// The colours of the two emergency screens. They are the same in the
/// light and the dark theme on purpose: a dark red screen that cannot be
/// mistaken for any other, with white text for the strongest contrast.
class SosColors {
  const SosColors._();

  static const Color background = Color(0xFF3A0D0B);
  static const Color tile = Color(0xFF55201C);
  static const Color text = Colors.white;

  /// White at 80 %, for the less important lines.
  static const Color faded = Color(0xCCFFFFFF);
}
