import 'package:flutter/material.dart';
import 'package:vedic_dharma/theme/app_colors.dart';
import 'package:google_fonts/google_fonts.dart';

// Defines consistent light and dark appearance across the application
class AppTheme {
  AppTheme._();

  // Light mode Theme
  static final ThemeData lightTheme = ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: AppColors.cream,
    // Uses clean interface font consistently across platforms
    textTheme: GoogleFonts.interTextTheme(ThemeData.light().textTheme),
    colorScheme:
        ColorScheme.fromSeed(
          seedColor: AppColors.saffron,
          brightness: Brightness.light,
        ).copyWith(
          primary: AppColors.saffron,
          secondary: AppColors.gold,
          surface: AppColors.lightSurface,
          outline: AppColors.lightBorder,
        ),
  );

  // Dark Mode Theme
  static final ThemeData darkTheme = ThemeData(
    useMaterial3: true,
    textTheme: GoogleFonts.interTextTheme(ThemeData.dark().textTheme),
    scaffoldBackgroundColor: AppColors.darkBrown,
    colorScheme:
        ColorScheme.fromSeed(
          seedColor: AppColors.saffron,
          brightness: Brightness.dark,
        ).copyWith(
          primary: AppColors.saffron,
          secondary: AppColors.gold,
          surface: AppColors.darkSurface,
          outline: AppColors.darkBorder,
        ),
  );
}
