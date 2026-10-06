import 'package:flutter/material.dart';
import 'package:vedic_dharma/screens/festival_calendar_screen.dart';
import 'package:vedic_dharma/screens/mantra_library_screen.dart';
import 'package:vedic_dharma/screens/bhajan_library_screen.dart';
import 'package:vedic_dharma/screens/prayer_sets_screen.dart';
import 'package:vedic_dharma/screens/vedic_library_screen.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';
import 'package:vedic_dharma/screens/pronunciation_practice_screen.dart';

class LearnScreen extends StatelessWidget {
  const LearnScreen({super.key});

  // Builds one navigation card for a learning section.
  Widget buildLearnCard({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget screen,
  }) {
    return Card(
      elevation: 0,
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => screen),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ListView(
            children: [
              Text('LEARN', style: AppTextStyles.sectionTitle),

              const SizedBox(height: 16),

              buildLearnCard(
                context: context,
                icon: Icons.menu_book_rounded,
                title: 'Mantra Library',
                subtitle: 'Read Sanskrit, transliteration, and meanings.',
                screen: const MantraLibraryScreen(),
              ),

              buildLearnCard(
                context: context,
                icon: Icons.music_note_rounded,
                title: 'Bhajan Library',
                subtitle: 'Explore devotional songs and meanings',
                screen: const BhajanLibraryScreen(),
              ),

              buildLearnCard(
                context: context,
                icon: Icons.auto_stories_rounded,
                title: 'Prayer Sets',
                subtitle: 'Follow ready-made prayer sequences.',
                screen: const PrayerSetsScreen(),
              ),

              buildLearnCard(
                context: context,
                icon: Icons.local_library_rounded,
                title: 'Vedic Library',
                subtitle: 'Explore the Vedas and learning collections.',
                screen: const VedicLibraryScreen(),
              ),

              buildLearnCard(
                context: context,
                icon: Icons.mic_rounded,
                title: 'Pronunciation Practice',
                subtitle: 'Practice mantra pronunciation with guided audio.',
                screen: const PronunciationPracticeScreen(),
              ),

              buildLearnCard(
                context: context,
                icon: Icons.calendar_month_rounded,
                title: 'Vedic Calendar',
                subtitle: 'View important dates and reminders.',
                screen: const FestivalCalendarScreen(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
