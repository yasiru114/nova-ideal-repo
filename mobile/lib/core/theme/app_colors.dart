import 'package:material_ui/material_ui.dart';

/// The design tokens from docs/CLIENT_GUIDE.md, section 8.
class AppColors {
  const AppColors._();

  static const Color deepTeal = Color(0xFF0E3F3A);
  static const Color primaryTeal = Color(0xFF0F766E);
  static const Color softTeal = Color(0xFFD7EEEA);
  static const Color coral = Color(0xFFF2694B);
  static const Color danger = Color(0xFFD92D20);
  static const Color amber = Color(0xFFB7791F);
  static const Color amberSoft = Color(0xFFFDF3D7);
  static const Color background = Color(0xFFF1F5F4);
  static const Color card = Color(0xFFFFFFFF);
  static const Color border = Color(0xFFE3EAE8);
  static const Color text = Color(0xFF0F1F1C);
  static const Color textSecondary = Color(0xFF5F6F6B);
}

/// The colours a widget may use, resolved for the light or the dark theme.
/// Read it with `context.palette`.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.background,
    required this.card,
    required this.border,
    required this.field,
    required this.text,
    required this.textSecondary,
    required this.primary,
    required this.link,
    required this.hero,
    required this.onHero,
    required this.soft,
    required this.onSoft,
    required this.coral,
    required this.coralSoft,
    required this.danger,
    required this.dangerSoft,
    required this.warning,
    required this.warningSoft,
    required this.success,
    required this.successSoft,
    required this.neutral,
    required this.neutralSoft,
  });

  /// Screen background.
  final Color background;
  final Color card;
  final Color border;

  /// Fill of read-only value boxes and text fields.
  final Color field;
  final Color text;
  final Color textSecondary;

  /// Filled buttons and bars.
  final Color primary;

  /// Text links and selected navigation labels (lighter in the dark theme
  /// so they stay readable).
  final Color link;

  /// Deep teal hero cards and headers, with [onHero] on top.
  final Color hero;
  final Color onHero;

  /// Selected chips and tints, with [onSoft] on top.
  final Color soft;
  final Color onSoft;
  final Color coral;
  final Color coralSoft;
  final Color danger;
  final Color dangerSoft;
  final Color warning;
  final Color warningSoft;
  final Color success;
  final Color successSoft;
  final Color neutral;
  final Color neutralSoft;

  static const AppPalette light = AppPalette(
    background: AppColors.background,
    card: AppColors.card,
    border: AppColors.border,
    field: AppColors.card,
    text: AppColors.text,
    textSecondary: AppColors.textSecondary,
    primary: AppColors.primaryTeal,
    link: AppColors.primaryTeal,
    hero: AppColors.deepTeal,
    onHero: Color(0xFFFFFFFF),
    soft: AppColors.softTeal,
    onSoft: AppColors.deepTeal,
    coral: AppColors.coral,
    coralSoft: Color(0xFFFDE4DD),
    danger: AppColors.danger,
    dangerSoft: Color(0xFFFDE7E5),
    warning: AppColors.amber,
    warningSoft: AppColors.amberSoft,
    success: Color(0xFF15803D),
    successSoft: Color(0xFFDDF3E4),
    neutral: AppColors.textSecondary,
    neutralSoft: Color(0xFFE8EEEC),
  );

  static const AppPalette dark = AppPalette(
    background: Color(0xFF0B1513),
    card: Color(0xFF13211E),
    border: Color(0xFF24332F),
    field: Color(0xFF182825),
    text: Color(0xFFEAF2F0),
    textSecondary: Color(0xFF9FB1AD),
    primary: AppColors.primaryTeal,
    link: Color(0xFF4FD1C1),
    hero: Color(0xFF123F3A),
    onHero: Color(0xFFFFFFFF),
    soft: Color(0xFF1D3F3A),
    onSoft: Color(0xFFBFEDE5),
    coral: AppColors.coral,
    coralSoft: Color(0xFF45241C),
    danger: Color(0xFFF97066),
    dangerSoft: Color(0xFF45201D),
    warning: Color(0xFFF2C063),
    warningSoft: Color(0xFF3F3214),
    success: Color(0xFF5FD38D),
    successSoft: Color(0xFF173A26),
    neutral: Color(0xFF9FB1AD),
    neutralSoft: Color(0xFF22302D),
  );

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return t < 0.5 ? this : other;
  }
}

extension AppPaletteContext on BuildContext {
  AppPalette get palette =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.light;
}
