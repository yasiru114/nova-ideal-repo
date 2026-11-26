import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Sizes shared by the whole app.
class AppSizes {
  const AppSizes._();

  static const double cardRadius = 16;
  static const double buttonRadius = 14;
  static const double fieldRadius = 12;

  /// Minimum size of anything that can be tapped (accessibility).
  static const double tapTarget = 48;
  static const double buttonHeight = 52;
  static const double pagePadding = 20;

  /// The app is designed for a phone; on a wide browser window the content
  /// is centred at this width.
  static const double maxContentWidth = 480;
}

/// Builds the light and dark Material themes from [AppPalette].
class AppTheme {
  const AppTheme._();

  static const String fontFamily = 'PlusJakartaSans';

  static ThemeData light() => _build(AppPalette.light, Brightness.light);

  static ThemeData dark() => _build(AppPalette.dark, Brightness.dark);

  static ThemeData _build(AppPalette p, Brightness brightness) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.primaryTeal,
          brightness: brightness,
        ).copyWith(
          primary: p.primary,
          onPrimary: Colors.white,
          secondary: p.coral,
          onSecondary: Colors.white,
          error: p.danger,
          surface: p.card,
          onSurface: p.text,
          onSurfaceVariant: p.textSecondary,
          outline: p.border,
          outlineVariant: p.border,
        );

    final base = ThemeData(
      colorScheme: scheme,
      brightness: brightness,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: p.background,
      extensions: [p],
    );

    final text = base.textTheme.apply(
      bodyColor: p.text,
      displayColor: p.text,
      fontFamily: fontFamily,
    );

    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSizes.buttonRadius),
    );
    const buttonText = TextStyle(
      fontFamily: fontFamily,
      fontSize: 15,
      fontWeight: FontWeight.w700,
    );

    OutlineInputBorder fieldBorder(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSizes.fieldRadius),
          borderSide: BorderSide(color: color, width: width),
        );

    return base.copyWith(
      textTheme: text.copyWith(
        headlineSmall: text.headlineSmall?.copyWith(
          fontWeight: FontWeight.w800,
          fontSize: 24,
          height: 1.2,
        ),
        titleLarge: text.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          fontSize: 20,
        ),
        titleMedium: text.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 16,
        ),
        titleSmall: text.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
        bodyLarge: text.bodyLarge?.copyWith(fontSize: 15, height: 1.4),
        bodyMedium: text.bodyMedium?.copyWith(fontSize: 14, height: 1.4),
        bodySmall: text.bodySmall?.copyWith(
          fontSize: 12.5,
          height: 1.35,
          color: p.textSecondary,
        ),
        labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        labelMedium: text.labelMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: p.textSecondary,
        ),
      ),
      pageTransitionsTheme: _pageTransitions(p),
      appBarTheme: AppBarTheme(
        backgroundColor: p.background,
        foregroundColor: p.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: p.neutralSoft,
          disabledForegroundColor: p.textSecondary,
          minimumSize: const Size(64, AppSizes.buttonHeight),
          shape: buttonShape,
          textStyle: buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.link,
          minimumSize: const Size(64, AppSizes.buttonHeight),
          side: BorderSide(color: p.link),
          shape: buttonShape,
          textStyle: buttonText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.link,
          minimumSize: const Size(AppSizes.tapTarget, AppSizes.tapTarget),
          textStyle: buttonText.copyWith(fontSize: 14),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(AppSizes.tapTarget, AppSizes.tapTarget),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: p.field,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        hintStyle: TextStyle(color: p.textSecondary),
        errorMaxLines: 3,
        border: fieldBorder(p.border),
        enabledBorder: fieldBorder(p.border),
        disabledBorder: fieldBorder(p.border),
        focusedBorder: fieldBorder(p.link, 1.5),
        errorBorder: fieldBorder(p.danger),
        focusedErrorBorder: fieldBorder(p.danger, 1.5),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        indicatorColor: p.soft,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: fontFamily,
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? p.link : p.textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(color: selected ? p.link : p.textSecondary);
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSizes.fieldRadius),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSizes.cardRadius),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: p.link,
        unselectedLabelColor: p.textSecondary,
        indicatorColor: p.link,
        dividerColor: p.border,
        labelStyle: buttonText.copyWith(fontSize: 14),
        unselectedLabelStyle: buttonText.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: p.link),
    );
  }

  /// How one screen follows another: the new screen slides in from the
  /// right while it fades in, on every device. Left alone, Flutter would
  /// zoom the pages in a computer's browser and slide them on a phone.
  static PageTransitionsTheme _pageTransitions(AppPalette p) {
    final slide = FadeForwardsPageTransitionsBuilder(
      backgroundColor: p.background,
    );
    return PageTransitionsTheme(
      builders: {
        // An iPhone keeps its own slide from the right, which also lets
        // the user go back by swiping from the edge of the screen.
        ...const PageTransitionsTheme().builders,
        for (final platform in const [
          TargetPlatform.windows,
          TargetPlatform.linux,
          TargetPlatform.fuchsia,
        ])
          platform: slide,
        // The same slide; Android adds its preview of the screen behind
        // while the system back gesture is held.
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(
          fallbackColor: p.background,
        ),
      },
    );
  }
}
