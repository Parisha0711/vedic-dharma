import 'package:flutter/material.dart';
import 'package:vedic_dharma/services/learning_progress_service.dart';
import 'package:vedic_dharma/theme/app_colors.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';

// Shows real activity statistics from the signed-in user's Firebase data.
class LearningProgressScreen extends StatelessWidget {
  const LearningProgressScreen({super.key});

  Widget buildStatCard({
    required BuildContext context,
    required IconData icon,
    required String value,
    required String label,
    required String description,
  }) {
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: AppColors.saffron.withValues(alpha: 0.14),
              child: Icon(icon, color: AppColors.saffron),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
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
      appBar: AppBar(title: const Text('Learning Progress')),
      body: SafeArea(
        child: FutureBuilder<LearningProgressStats>(
          future: LearningProgressService.loadStats(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (snapshot.hasError || snapshot.data == null) {
              return const Center(
                child: Text('Unable to load learning progress'),
              );
            }

            final LearningProgressStats stats = snapshot.data!;

            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text('LEARNING ACTIVITY', style: AppTextStyles.sectionTitle),

                const SizedBox(height: 8),

                const Text(
                  'Your activity is calculated from the resources saved in your account.',
                ),

                const SizedBox(height: 20),

                buildStatCard(
                  context: context,
                  icon: Icons.self_improvement_rounded,
                  value: stats.savedMantras.toString(),
                  label: 'Saved Mantras',
                  description: 'Mantras bookmarked for learning and review.',
                ),

                const SizedBox(height: 12),

                buildStatCard(
                  context: context,
                  icon: Icons.music_note_rounded,
                  value: stats.savedBhajans.toString(),
                  label: 'Saved Bhajans',
                  description: 'Bhajans saved to your personal collection.',
                ),

                const SizedBox(height: 12),

                buildStatCard(
                  context: context,
                  icon: Icons.download_done_rounded,
                  value: stats.offlineItems.toString(),
                  label: 'Offline Resources',
                  description:
                      'Resources available without an internet connection.',
                ),

                const SizedBox(height: 12),

                buildStatCard(
                  context: context,
                  icon: Icons.library_books_rounded,
                  value: stats.personalPrayerSets.toString(),
                  label: 'Personal Prayer Sets',
                  description: 'Prayer sequences created in your account.',
                ),

                const SizedBox(height: 20),

                Card(
                  elevation: 0,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.info_outline_rounded),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'These figures reflect your actual saved and offline activity. Vedic Dharma does not assign artificial completion percentages.',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
