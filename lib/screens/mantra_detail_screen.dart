import 'package:flutter/material.dart';
import 'package:vedic_dharma/models/mantra.dart';
import 'package:vedic_dharma/services/audio_player_service.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';
import 'package:vedic_dharma/theme/app_colors.dart';
import 'package:vedic_dharma/services/bookmark_service.dart';
import 'package:vedic_dharma/services/offline_download_service.dart';
import 'package:vedic_dharma/models/audio_recording.dart';
import 'package:vedic_dharma/services/audio_recording_service.dart';

// Screen only receives one mantra and displays it
class MantraDetailScreen extends StatelessWidget {
  const MantraDetailScreen({
    super.key,
    // The detail screen needs on Mantra object so it knows what content to display
    required this.mantra,
  });

  // Stores selected mantra so its text,translations, and source can be shown.
  final Mantra mantra;

  // Removes structural import labels that should never be learner-facing.
  String cleanEnglishTranslation(String value) {
    final RegExp straySourceLabel = RegExp(
      r'^\s*(?:SCRIPTURAL SOURCE|BOOK SOURCE|SOURCE)\s*:?\s*$',
      caseSensitive: false,
      multiLine: true,
    );

    return value
        .replaceAll(straySourceLabel, '')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  // Builds one readable section, such as Sanskrit, English, or Explanation
  Widget buildInfoSection({
    required String title,
    required String content,
    required IconData icon,
    required Color color,
  }) {
    return Card(
      elevation: 0,
      child: Container(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),

        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Section header with an icon helps users scan the page quickly
            Row(
              children: [
                Icon(icon, color: color),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(content, style: const TextStyle(height: 1.5)),
          ],
        ),
      ),
    );
  }

  // Does not build an empty card. Source books can legitimately omit a
  // translation, title, source, or explanation, so blank content stays hidden.
  Widget buildOptionalInfoSection({
    required String title,
    required String content,
    required IconData icon,
    required Color color,
  }) {
    if (content.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: buildInfoSection(
        title: title,
        content: content,
        icon: icon,
        color: color,
      ),
    );
  }

  // Each content uses the same helper so that the page stays consistent
  @override
  Widget build(BuildContext context) {
    final String storedTitle = mantra.title.trim();

    return Scaffold(
      appBar: AppBar(
        title: Text(storedTitle.isEmpty ? 'Mantra' : storedTitle),
        actions: [
          // Listens to Firestore so the bookmark icon shows the current saved state.
          StreamBuilder(
            stream: BookmarkService.isBookmarked(
              type: 'mantra',
              resourceId: mantra.id,
            ),
            builder: (context, snapshot) {
              final bool isSaved = snapshot.data ?? false;

              return IconButton(
                onPressed: () async {
                  // If already saved, tapping removes it. Otherwise, tapping saves it
                  if (isSaved) {
                    await BookmarkService.removeBookmark(
                      type: 'mantra',
                      resourceId: mantra.id,
                    );
                  } else {
                    await BookmarkService.saveMantraBookmark(mantra);
                  }
                  if (!context.mounted) return;

                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        isSaved
                            ? 'Removed from bookmarks'
                            : 'Saved to bookmarks',
                      ),
                    ),
                  );
                },
                icon: Icon(
                  isSaved
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                ),
                tooltip: isSaved ? 'Remove bookmark' : 'Save bookmark',
              );
            },
          ),
          // Listens to Firestore so the download icon shows whether this mantra is marked offline.
          StreamBuilder<bool>(
            stream: OfflineDownloadService.isDownloaded(
              type: 'mantra',
              resourceId: mantra.id,
            ),
            builder: (context, snapshot) {
              final bool isDownloaded = snapshot.data ?? false;

              return IconButton(
                onPressed: () async {
                  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(
                    context,
                  );

                  try {
                    final List<AudioRecording> recordings =
                        await AudioRecordingService.getRecordingsForContent(
                          contentType: 'mantra',
                          contentId: mantra.id,
                        );

                    if (isDownloaded) {
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text('Removing offline mantra...'),
                        ),
                      );

                      for (final AudioRecording recording in recordings) {
                        await OfflineDownloadService.removeLocalAudioFile(
                          recording,
                        );
                      }

                      await OfflineDownloadService.removeDownload(
                        type: 'mantra',
                        resourceId: mantra.id,
                      );

                      messenger.hideCurrentSnackBar();
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text('Removed from offline downloads'),
                        ),
                      );
                    } else {
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text('Saving mantra and audio offline...'),
                        ),
                      );

                      for (final AudioRecording recording in recordings) {
                        await OfflineDownloadService.downloadAudioRecording(
                          recording,
                        );
                      }

                      await OfflineDownloadService.saveDownload(
                        type: 'mantra',
                        resourceId: mantra.id,
                        title: mantra.displayTitle,
                        category: mantra.category,
                        includesAudio: recordings.isNotEmpty,
                        audioCount: recordings.length,
                      );

                      messenger.hideCurrentSnackBar();
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            recordings.isEmpty
                                ? 'Mantra saved offline'
                                : 'Mantra saved offline with ${recordings.length} recording(s)',
                          ),
                        ),
                      );
                    }
                  } catch (error) {
                    messenger.hideCurrentSnackBar();
                    messenger.showSnackBar(
                      SnackBar(content: Text('Offline update failed: $error')),
                    );
                  }
                },
                icon: Icon(
                  isDownloaded
                      ? Icons.download_done_rounded
                      : Icons.download_outlined,
                ),
                tooltip: isDownloaded ? 'Remove offline' : 'Save offline',
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        // Allows long mantra content to scroll instead of overflowing the screen
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (storedTitle.isNotEmpty) ...[
                Text(storedTitle, style: AppTextStyles.sectionTitle),
                const SizedBox(height: 16),
              ],

              if (mantra.practiceInstruction.trim().isNotEmpty) ...[
                buildInfoSection(
                  title: 'Practice Instruction',
                  content: mantra.practiceInstruction,
                  icon: Icons.touch_app_rounded,
                  color: Colors.deepOrange,
                ),
                const SizedBox(height: 20),
              ],

              StreamBuilder<List<AudioRecording>>(
                stream: AudioRecordingService.watchRecordingsForContent(
                  contentType: 'mantra',
                  contentId: mantra.id,
                ),
                builder: (context, snapshot) {
                  final List<AudioRecording> recordings = snapshot.data ?? [];

                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (recordings.isEmpty) {
                    return const SizedBox.shrink();
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Recordings',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 8),

                      ...recordings.map((recording) {
                        return Card(
                          elevation: 0,
                          child: ListTile(
                            leading: Icon(
                              recording.isPrimary
                                  ? Icons.volume_up_rounded
                                  : Icons.graphic_eq_rounded,
                            ),
                            title: Text(recording.title),
                            subtitle: Text(
                              '${recording.speakerName} • ${recording.language}',
                            ),
                            trailing: IconButton(
                              onPressed: () async {
                                await AudioPlayerService.playRecording(
                                  recording,
                                );
                              },
                              icon: const Icon(Icons.play_arrow_rounded),
                            ),
                          ),
                        );
                      }),

                      StreamBuilder<bool>(
                        stream: AudioPlayerService.isPlayingStream,
                        builder: (context, snapshot) {
                          final bool isPlaying = snapshot.data ?? false;

                          if (!isPlaying) {
                            return const SizedBox.shrink();
                          }

                          return SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                await AudioPlayerService.stop();
                              },
                              icon: const Icon(Icons.stop_rounded),
                              label: const Text('Stop Audio'),
                            ),
                          );
                        },
                      ),
                    ],
                  );
                },
              ),

              const SizedBox(height: 20),

              buildOptionalInfoSection(
                title: 'Sanskrit',
                content: mantra.sanskritText,
                icon: Icons.language_rounded,
                color: AppColors.saffron,
              ),

              buildOptionalInfoSection(
                title: 'Roman Transliteration',
                content: mantra.romanTransliteration,
                icon: Icons.text_fields_rounded,
                color: AppColors.gold,
              ),

              buildOptionalInfoSection(
                title: 'Hindi',
                content: mantra.hindiTranslation,
                icon: Icons.translate_rounded,
                color: Colors.deepOrange,
              ),

              buildOptionalInfoSection(
                title: 'English',
                content: cleanEnglishTranslation(mantra.englishTranslation),
                icon: Icons.menu_book_rounded,
                color: Colors.teal,
              ),

              buildOptionalInfoSection(
                title: 'Explanation',
                content: mantra.explanation,
                icon: Icons.lightbulb_outline_rounded,
                color: Colors.indigo,
              ),

              buildOptionalInfoSection(
                title: 'Source',
                content: mantra.source,
                icon: Icons.history_edu_rounded,
                color: Colors.brown,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
