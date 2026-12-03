import 'package:flutter/material.dart';
import 'package:heliumapp/config/semantic_colors.dart';
import 'package:heliumapp/core/contrast_service.dart';
import 'package:heliumapp/presentation/ui/components/helium_elevated_button.dart';
import 'package:heliumapp/utils/app_globals.dart';
import 'package:heliumapp/utils/app_style.dart';
import 'package:heliumapp/utils/color_helpers.dart';
import 'package:heliumapp/utils/platform_behavior.dart';

const Color seedColor = Color(0xff418eb9);
class AppTheme {
  static ThemeData light({bool reduceMotion = false}) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: Brightness.light,
      primary: seedColor,
      error: const Color(0xffc51d4b),
    );
    return _buildTheme(colorScheme, SemanticColors.light, reduceMotion: reduceMotion);
  }

  static ThemeData dark({bool reduceMotion = false}) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: Brightness.dark,
      primary: const Color(0xff5aa2c2),
      error: const Color(0xffe15c7b),
    );
    return _buildTheme(colorScheme, SemanticColors.dark, reduceMotion: reduceMotion);
  }

  /// Text color for labels sitting on the brand primary. The primary itself is
  /// never adjusted; when the OS asks for increased contrast the label flips
  /// to whichever of black or white reads better on it.
  static Color onPrimaryText(ColorScheme colorScheme) => ContrastService().increaseContrast
      ? HeliumColors.contrastingTextColor(colorScheme.primary)
      : colorScheme.onPrimary;

  /// Color for labels rendered in the brand primary on the surface (text and
  /// outlined buttons). Unchanged by default; when the OS asks for increased
  /// contrast it is moved only as far as WCAG AA requires.
  static Color primaryText(ColorScheme colorScheme) => ContrastService().increaseContrast
      ? HeliumColors.ensureContrast(
          colorScheme.primary,
          background: colorScheme.surface,
          target: colorScheme.brightness == Brightness.dark ? Colors.white : Colors.black,
        )
      : colorScheme.primary;

  /// Semantic colors for text, icons, and borders on the surface. Unchanged by
  /// default; when the OS asks for increased contrast, success, warning, and
  /// info are moved only as far as WCAG AA requires, including on their own
  /// tints and on container surfaces.
  static SemanticColors applyIncreasedContrast(
    SemanticColors semantic,
    ColorScheme colorScheme,
  ) {
    if (!ContrastService().increaseContrast) return semantic;

    return semantic.copyWith(
      success: _increaseContrast(semantic.success, colorScheme),
      warning: _increaseContrast(semantic.warning, colorScheme),
      info: _increaseContrast(semantic.info, colorScheme),
    );
  }

  static Color _increaseContrast(Color color, ColorScheme colorScheme) {
    final target = colorScheme.brightness == Brightness.dark ? Colors.white : Colors.black;

    for (var amount = 0.0; amount < 1.0; amount += 0.05) {
      final candidate = Color.lerp(color, target, amount)!;
      final tint = Color.lerp(colorScheme.surfaceContainer, candidate, 0.15)!;
      if (HeliumColors.contrastRatio(candidate, tint) >= 4.5) return candidate;
    }
    return target;
  }

  static ThemeData _buildTheme(
    ColorScheme colorScheme,
    SemanticColors semantic, {
    bool reduceMotion = false,
  }) {
    return ThemeData(
      pageTransitionsTheme: reduceMotion
          ? const PageTransitionsTheme(builders: {
              TargetPlatform.android: _NoMotionPageTransitionsBuilder(),
              TargetPlatform.iOS: _NoMotionPageTransitionsBuilder(),
              TargetPlatform.macOS: _NoMotionPageTransitionsBuilder(),
              TargetPlatform.windows: _NoMotionPageTransitionsBuilder(),
              TargetPlatform.linux: _NoMotionPageTransitionsBuilder(),
            })
          : const PageTransitionsTheme(),
      platform: PlatformBehavior.hostPlatform,
      useMaterial3: true,
      colorScheme: colorScheme,
      textTheme: AppStyles.defaultTextTheme(colorScheme),
      scaffoldBackgroundColor: colorScheme.surface,
      appBarTheme: AppBarTheme(
        centerTitle: true,
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
      ),
      scrollbarTheme: PlatformBehavior.isDesktopHost
          ? const ScrollbarThemeData(
              thickness: WidgetStatePropertyAll(AppConstants.scrollbarThickness),
              crossAxisMargin: AppConstants.scrollbarCrossAxisMargin,
            )
          : null,
      cardTheme: CardThemeData(
        color: colorScheme.surface,
        margin: const EdgeInsets.only(bottom: 12),
        elevation: 2,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: colorScheme.outline.withValues(alpha: 0.2)),
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colorScheme.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(
            color: colorScheme.outline.withValues(alpha: 0.2),
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(
            color: colorScheme.outline.withValues(alpha: 0.2),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primaryText(colorScheme),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: colorScheme.primary,
          foregroundColor: onPrimaryText(colorScheme),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primaryText(colorScheme),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          textStyle: WidgetStateProperty.all(
            AppStyles.poppins(fontWeight: FontWeight.w600),
          ),
          backgroundColor: WidgetStateColor.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return colorScheme.primary;
            } else {
              return colorScheme.primary.withValues(alpha: 0.3);
            }
          }),
          foregroundColor: WidgetStateColor.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return onPrimaryText(colorScheme);
            }
            return colorScheme.onSurfaceVariant;
          }),
          shape: WidgetStateProperty.all<OutlinedBorder>(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          ),
          side: WidgetStateProperty.all<BorderSide>(
            BorderSide(
              color: colorScheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          ),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return colorScheme.onSurface.withValues(alpha: 0.38);
            }
            return colorScheme.primary;
          }),
          overlayColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return Colors.transparent;
            }
            return null; // Use default overlay
          }),
        ),
      ),
      sliderTheme: const SliderThemeData(trackHeight: 6.0),
      timePickerTheme: TimePickerThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        dayPeriodColor: colorScheme.primary.withValues(alpha: 0.3),
        hourMinuteTextStyle: AppStyles.poppins(
          fontSize: 56,
          fontWeight: FontWeight.w400,
        ),
        dayPeriodTextStyle: AppStyles.poppins(
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        helpTextStyle: AppStyles.poppins(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: colorScheme.onSurface.withValues(alpha: AppStyles.mutedTextAlpha),
        ),
        cancelButtonStyle: HeliumElevatedButton.baseStyle(
          colorScheme,
          backgroundColor: colorScheme.outline,
          minimumWidth: 0,
        ),
        confirmButtonStyle: HeliumElevatedButton.baseStyle(
          colorScheme,
          minimumWidth: 0,
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        headerHelpStyle: AppStyles.poppins(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: colorScheme.onSurface.withValues(alpha: AppStyles.mutedTextAlpha),
        ),
        headerHeadlineStyle: AppStyles.poppins(
          fontSize: 32,
          fontWeight: FontWeight.w400,
        ),
        weekdayStyle: AppStyles.poppins(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: colorScheme.onSurface.withValues(alpha: AppStyles.mutedTextAlpha),
        ),
        dayStyle: AppStyles.poppins(fontSize: 14, fontWeight: FontWeight.w400),
        yearStyle: AppStyles.poppins(fontSize: 14, fontWeight: FontWeight.w400),
        cancelButtonStyle: HeliumElevatedButton.baseStyle(
          colorScheme,
          backgroundColor: colorScheme.outline,
          minimumWidth: 0,
        ),
        confirmButtonStyle: HeliumElevatedButton.baseStyle(
          colorScheme,
          minimumWidth: 0,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        contentTextStyle: AppStyles.poppins(
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      dividerTheme: DividerThemeData(
        color: colorScheme.outline.withValues(alpha: 0.2),
        thickness: 1,
      ),
      extensions: [applyIncreasedContrast(semantic, colorScheme)],
    );
  }
}

extension ThemeContextExtension on BuildContext {
  ThemeData get theme => Theme.of(this);

  ColorScheme get colorScheme => Theme.of(this).colorScheme;

  SemanticColors get semanticColors =>
      Theme.of(this).extension<SemanticColors>() ?? SemanticColors.light;

  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;
}

class _NoMotionPageTransitionsBuilder extends PageTransitionsBuilder {
  const _NoMotionPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}
