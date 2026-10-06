import 'package:flutter/material.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  // Card helper build
  Widget buildAboutCard({required String title, required String content}) {
    return Card(
      child: ListTile(title: Text(title), subtitle: Text(content)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            buildAboutCard(
              title: 'Purpose',
              content:
                  'Vedic Dharma is a learning app designed to preserve and teach Vedic knowledge through mantras, bhajans, translations, audio pronunciation, prayer sets, and guided learning.',
            ),
            const SizedBox(height: 16),
            buildAboutCard(
              title: 'Content Sources',
              content:
                  'The app content will be reviewed and prepared from trusted family and community sources, including scanned books, recordings, and verified translations.',
            ),
          ],
        ),
      ),
    );
  }
}
