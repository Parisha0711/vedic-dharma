import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:vedic_dharma/screens/main_shell.dart';
import 'package:vedic_dharma/screens/onboarding_screen.dart';
import 'package:vedic_dharma/screens/splash_screen.dart';

// Decides which screen to show based on Firebase authentication state
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    // Rebuilds whenever the user signs in or signs out
    // User? is mullable because Firebase emits null when nobody is signed in
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      // AsyncSnapshot contains the latest user and connection state.
      builder: (BuildContext context, AsyncSnapshot<User?> snapshot) {
        // Shows splash screen while Firebase checks saved session
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SplashScreen();
        }
        // A Firebase user exists, so user is authenticated
        if (snapshot.hasData) {
          return const MainShell();
        }
        //No firebase User exists, so begin the sign-in journey
        return const OnboardingScreen();
      },
    );
  }
}
