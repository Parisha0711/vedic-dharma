import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:vedic_dharma/theme/app_colors.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';
import 'package:vedic_dharma/models/mantra.dart';
import 'package:vedic_dharma/services/mantra_service.dart';
import 'package:vedic_dharma/screens/search_screen.dart';
import 'package:vedic_dharma/screens/notifications_screen.dart';
import 'package:vedic_dharma/screens/mantra_library_screen.dart';
import 'package:vedic_dharma/screens/bhajan_library_screen.dart';
import 'package:vedic_dharma/screens/pronunciation_practice_screen.dart';
import 'package:vedic_dharma/screens/festival_calendar_screen.dart';
import 'package:vedic_dharma/screens/mantra_detail_screen.dart';
import 'package:vedic_dharma/screens/vedic_library_screen.dart';
import 'package:vedic_dharma/services/audio_player_service.dart';

// Builds dashboard content and will later manage audio and loading state
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

// Stores changing Home state, such as selected navigation tab
class _HomeScreenState extends State<HomeScreen> {
  // Builds one equal-width Quick Access button.
  // Different icons and labels can reuse the same layout.
  Widget buildQuickAccessButton({
    required VoidCallback onPressed,
    required IconData icon,
    required String label,
  }) {
    return Expanded(
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.saffron,
          backgroundColor: Theme.of(context).colorScheme.surface,
          minimumSize: const Size(0, 92),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),

          side: BorderSide(
            color: Theme.of(
              context,
            ).colorScheme.outline.withValues(alpha: 0.55),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [Icon(icon), const SizedBox(height: 8), Text(label)],
        ),
      ),
    );
  }

  // Builds Daily Mantra card.
  // Dark mode keeps the rich orange gradient.
  // Light mode uses a softer premium cream-gold card so it does not look harsh.
  Widget buildDailyMantraCard(Mantra mantra) {
    final bool isDarkMode = Theme.of(context).brightness == Brightness.dark;

    final List<Color> cardGradientColors = isDarkMode
        ? const [AppColors.mantraOrange, AppColors.mantraAmber]
        : const [Color(0xFFFFF2E2), Color(0xFFFFE0B8)];

    final Color textColor = isDarkMode ? Colors.white : const Color(0xFF3A2417);

    final Color subtleTextColor = isDarkMode
        ? Colors.white70
        : const Color(0xFF7A4A24);

    final Color buttonColor = isDarkMode
        ? Colors.white.withValues(alpha: 0.22)
        : AppColors.saffron;

    final Color buttonTextColor = isDarkMode ? Colors.white : Colors.white;

    return SizedBox(
      width: double.infinity,
      child: Card(
        clipBehavior: Clip.antiAlias,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: cardGradientColors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'DAILY MANTRA',
                style: TextStyle(
                  color: subtleTextColor,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),

              const SizedBox(height: 12),

              Text(
                mantra.displayTitle,
                style: TextStyle(
                  color: textColor,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 12),

              Text(mantra.sanskritText, style: TextStyle(color: textColor)),

              const SizedBox(height: 12),

              Text(
                mantra.romanTransliteration,
                style: TextStyle(color: subtleTextColor),
              ),

              const SizedBox(height: 20),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final String? audioUrl = mantra.audioUrl;

                        if (audioUrl == null || audioUrl.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Audio is not available yet'),
                            ),
                          );
                          return;
                        }

                        await AudioPlayerService.playFromUrl(audioUrl);
                      },
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Listen'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: textColor,
                        side: BorderSide(
                          color: isDarkMode
                              ? Colors.white.withValues(alpha: 0.45)
                              : AppColors.saffron.withValues(alpha: 0.45),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(width: 12),

                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                MantraDetailScreen(mantra: mantra),
                          ),
                        );
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: buttonColor,
                        foregroundColor: buttonTextColor,
                      ),
                      child: const Text('Learn More'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Builds complete Home Interface.
  @override
  Widget build(BuildContext context) {
    // Reads signed-in user's name with a safe fallback
    final User? user = FirebaseAuth.instance.currentUser;
    final String displayName = user?.displayName ?? 'Vedic Learner';

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Namaste \u{1F64F},'),
                      Text(
                        displayName.toUpperCase(),
                        style: AppTextStyles.smallTitle,
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      IconButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const SearchScreen(),
                            ),
                          );
                        },
                        icon: const Icon(Icons.search_rounded),
                        tooltip: 'Search',
                      ),
                      IconButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const NotificationsScreen(),
                            ),
                          );
                        },
                        icon: const Icon(Icons.notifications_outlined),
                        tooltip: 'Notifications',
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 24),
              // This widget expects a live stream that gives a list of Mantra objects
              StreamBuilder<List<Mantra>>(
                // What are we listening to
                stream: MantraService.watchFeaturedMantras(),
                // UI look depending on what Firebase provides
                builder: (context, snapshot) {
                  // Firebase not answered yet
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  // Firebase tried but something went wrong
                  if (snapshot.hasError) {
                    return const Text('Unable to load daily mantra');
                  }

                  final List<Mantra> mantras = snapshot.data ?? [];
                  // Firebase gices data, use it; if not, use empty list
                  if (mantras.isEmpty) {
                    return const Card(
                      elevation: 0,
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          'No featured daily mantra yet. Add one from Admin > Manage Mantras.',
                        ),
                      ),
                    );
                  }

                  // Takes first featured mantra from list
                  final Mantra featuredMantra = mantras.first;

                  return buildDailyMantraCard(featuredMantra);
                },
              ),

              const SizedBox(height: 28),
              Text('QUICK ACCESS', style: AppTextStyles.sectionTitle),

              const SizedBox(height: 12),
              // Provides shortcuts to the app's main learning features.
              Row(
                children: [
                  buildQuickAccessButton(
                    icon: Icons.menu_book_rounded,
                    label: 'Mantras',
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const MantraLibraryScreen(),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 8),
                  buildQuickAccessButton(
                    icon: Icons.music_note_rounded,
                    label: 'Bhajans',
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const BhajanLibraryScreen(),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 8),
                  buildQuickAccessButton(
                    icon: Icons.mic_rounded,
                    label: 'Practice',
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) =>
                              const PronunciationPracticeScreen(),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 8),
                  buildQuickAccessButton(
                    icon: Icons.calendar_month_rounded,
                    label: 'Calendar',
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const FestivalCalendarScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 28),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                // Will display the user's latest lesson and saved progress
                children: [
                  Text('CONTINUE LEARNING', style: AppTextStyles.sectionTitle),
                  TextButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const VedicLibraryScreen(),
                        ),
                      );
                    },
                    child: const Text('See All'),
                  ),
                ],
              ),
              Card(
                elevation: 0,
                child: ListTile(
                  leading: const Icon(Icons.local_library_rounded),
                  title: const Text('Open Vedic Library'),
                  subtitle: const Text(
                    'Continue reading uploaded books and resources.',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const VedicLibraryScreen(),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
