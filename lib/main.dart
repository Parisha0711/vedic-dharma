import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:vedic_dharma/firebase_options.dart';
import 'package:vedic_dharma/services/app_settings_service.dart';
import 'package:vedic_dharma/services/notification_service.dart';
import 'package:vedic_dharma/theme/app_theme.dart';
import 'package:vedic_dharma/widgets/auth_gate.dart';

// Stores the user's current theme choice while the app is running.
final ValueNotifier<ThemeMode> appThemeMode = ValueNotifier<ThemeMode>(
  ThemeMode.system,
);

// Stores the user's preferred text language while the app is running.
final ValueNotifier<AppLanguagePreference> appLanguagePreference =
    ValueNotifier<AppLanguagePreference>(AppLanguagePreference.english);

// Stores whether guided prayer audio should autoplay by default.
final ValueNotifier<bool> guidedAutoplayPreference = ValueNotifier<bool>(false);

// Stores preferred language for spoken instructions.
final ValueNotifier<InstructionAudioLanguage> instructionAudioLanguage =
    ValueNotifier<InstructionAudioLanguage>(InstructionAudioLanguage.english);

// Application entry point.
// Firebase, Google sign-in, notifications, and saved settings load before UI starts.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  await GoogleSignIn.instance.initialize(
    serverClientId:
        '198661453366-cjqakfefaum93rdgfdigt7jsm3fnhlsr.apps.googleusercontent.com',
  );
  await NotificationService.initialize();

  appThemeMode.value = await AppSettingsService.loadThemeMode();
  appLanguagePreference.value =
      await AppSettingsService.loadLanguagePreference();
  guidedAutoplayPreference.value =
      await AppSettingsService.loadGuidedAutoplay();
  instructionAudioLanguage.value =
      await AppSettingsService.loadInstructionAudioLanguage();

  runApp(const VedicDharma());
}

// Root widget that provides app-wide themes and first screen.
class VedicDharma extends StatelessWidget {
  const VedicDharma({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: appThemeMode,
      builder: (context, themeMode, child) {
        return MaterialApp(
          title: 'Vedic Dharma',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeMode,
          home: const AuthGate(),
        );
      },
    );
  }
}
