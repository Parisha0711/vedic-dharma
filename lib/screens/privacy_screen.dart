import 'package:flutter/material.dart';

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  // Card helper build
  Widget buildPrivacyCard({required String title, required String content}) {
    return Card(
      child: ListTile(title: Text(title), subtitle: Text(content)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            buildPrivacyCard(
              title: 'Account Data',
              content:
                  'Your email and display name are used to identify your account and personalize your app experience.',
            ),
            const SizedBox(height: 16),
            buildPrivacyCard(
              title: 'Saved Resources',
              content:
                  'Bookmarks are stored under your Firebase user account so they remain private to you.',
            ),

            const SizedBox(height: 16),
            buildPrivacyCard(
              title: 'Future Audio Features',
              content:
                  'If recording features are added, recordings will only be uploaded when an authorized admin chooses to save them.',
            ),
            const SizedBox(height: 16),
            buildPrivacyCard(
              title: 'Data Control',
              content:
                  'Users can sign out at any time. Account deletion and data export features can be added before public release.',
            ),
          ],
        ),
      ),
    );
  }
}
