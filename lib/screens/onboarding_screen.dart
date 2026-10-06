import 'package:flutter/material.dart';
import 'package:vedic_dharma/theme/app_colors.dart';
import 'package:vedic_dharma/screens/login_screen.dart';

// StatefulWidget used because the selected onboarding page will change
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

// Stores changing data and builds the onboarding interface
class _OnboardingScreenState extends State<OnboardingScreen> {
  // Tracks which onboarding page is currently visible
  int currentPage = 0;
  final PageController pageController = PageController();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: PageView(
        controller: pageController,
        // Rebuilds button label and final-page behavior
        onPageChanged: (int newPage) {
          setState(() {
            currentPage = newPage;
          });
        },
        children: const [
          Padding(
            // Introduces daily spiritual guidance
            padding: EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.wb_sunny_rounded,
                  color: AppColors.saffron,
                  size: 88,
                ),

                SizedBox(height: 32),
                Text(
                  "Daily Wisdom",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 16),
                Text(
                  "Begin each day with a mantra and timeless Vedic guidance",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, height: 1.5),
                ),
              ],
            ),
          ),

          Padding(
            // Introduces pronunciation and audio learning
            padding: EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.headphones_rounded,
                  color: AppColors.saffron,
                  size: 88,
                ),

                SizedBox(height: 32),
                Text(
                  "Learn Through Audio",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 16),
                Text(
                  "Listen to authentic pronunciation, transliteration, and translations.",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, height: 1.5),
                ),
              ],
            ),
          ),

          Padding(
            // Introduces the VedaBot assistant
            padding: EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  color: AppColors.saffron,
                  size: 88,
                ),

                SizedBox(height: 32),
                Text(
                  "Ask VedaBot",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 16),
                Text(
                  "Explore Vedic knowledge with an AI assistant built for thoughtful learning.",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.all(24),
        child: FilledButton(
          onPressed: () {
            // Opens login on the final page; otherwise moves forward.
            if (currentPage == 2) {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (context) => const LoginScreen()),
              );
            } else {
              // Controls page movement when the user presses Continue
              pageController.nextPage(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
              );
            }
          },
          child: Text(currentPage == 2 ? 'Get Started' : 'Continue'),
        ),
      ),
    );
  }

  @override
  // Releases the PageController when onboarding is removed
  void dispose() {
    pageController.dispose();
    super.dispose();
  }
}
