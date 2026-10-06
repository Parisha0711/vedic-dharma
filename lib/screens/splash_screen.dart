import 'package:flutter/material.dart';
import 'package:vedic_dharma/theme/app_colors.dart';

// Displays the Vedic Dharma branding when the application opens.
// Shows branded loading UI while Firebase restores previous session
class SplashScreen extends StatelessWidget {
  // This is stateless because content does not change
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border.all(
                  color: Theme.of(context).colorScheme.outline,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(
                Icons.local_fire_department_rounded,
                color: AppColors.saffron,
                size: 36,
              ),
            ),
            SizedBox(height: 16),
            Text('Vedic Dharma'),
          ],
        ),
      ),
    );
  }
}
