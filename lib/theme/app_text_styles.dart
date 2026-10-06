import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// Stores reusable typography for the Vedic Dharma design system.
class AppTextStyles {
  AppTextStyles._();

  // Serif style used for important screen and section headings
  static final TextStyle sectionTitle = GoogleFonts.cormorantGaramond(
    fontSize: 22,
    fontWeight: FontWeight.w600,
    height: 1.12,
  );

  // Smaller serif style used for names and card headings
  static final TextStyle smallTitle = GoogleFonts.cormorantGaramond(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    height: 1.15,
  );
}
