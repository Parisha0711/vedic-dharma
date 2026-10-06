import 'package:flutter/material.dart';

class VedicTextDetailScreen extends StatelessWidget {
  const VedicTextDetailScreen({
    super.key,
    required this.title,
    required this.subtitle,
    required this.overview,
    required this.contents,
  });

  final String title;
  final String subtitle;
  final String overview;
  final String contents;

  Widget buildInfoCard({
    required IconData icon,
    required String title,
    required String content,
  }) {
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(content),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 8),

            Text(subtitle),

            const SizedBox(height: 20),

            buildInfoCard(
              icon: Icons.info_outline_rounded,
              title: 'OVERVIEW',
              content: overview,
            ),

            const SizedBox(height: 8),

            buildInfoCard(
              icon: Icons.menu_book_rounded,
              title: 'WHAT IT CONTAINS',
              content: contents,
            ),

            const SizedBox(height: 16),

            Card(
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.library_books_outlined),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Open an uploaded PDF resource below the Vedic Library to read complete documents inside the app.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
