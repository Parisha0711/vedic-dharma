import 'package:flutter/material.dart';
import 'package:vedic_dharma/models/bhajan.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';
import 'package:vedic_dharma/services/audio_player_service.dart';
import 'package:vedic_dharma/services/bookmark_service.dart';
import 'package:vedic_dharma/services/offline_download_service.dart';
import 'package:vedic_dharma/models/audio_recording.dart';
import 'package:vedic_dharma/services/audio_recording_service.dart';

class BhajanDetailScreen extends StatelessWidget {
  const BhajanDetailScreen({super.key, required this.bhajan});

  final Bhajan bhajan;

  // Build one readable section for lyrics or meaning
  Widget buildInfoSection({required String title, required String content}) {
    return SizedBox(
      width: double.infinity,
      child: Card(
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTextStyles.smallTitle.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(content, style: const TextStyle(height: 1.5)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(bhajan.title),
        actions: [
          StreamBuilder<bool>(
            stream: BookmarkService.isBookmarked(
              type: 'bhajan',
              resourceId: bhajan.id,
            ),
            builder: (context, snapshot) {
              final bool isSaved = snapshot.data ?? false;

              return IconButton(
                onPressed: () async {
                  if (isSaved) {
                    await BookmarkService.removeBookmark(
                      type: 'bhajan',
                      resourceId: bhajan.id,
                    );
                  } else {
                    await BookmarkService.saveBhajanBookmark(bhajan);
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
          // Listens to Firestore so the download icon shows whether this bhajan is marked offline.
          StreamBuilder<bool>(
            stream: OfflineDownloadService.isDownloaded(
              type: 'bhajan',
              resourceId: bhajan.id,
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
                          contentType: 'bhajan',
                          contentId: bhajan.id,
                        );

                    if (isDownloaded) {
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text('Removing offline bhajan...'),
                        ),
                      );

                      for (final AudioRecording recording in recordings) {
                        await OfflineDownloadService.removeLocalAudioFile(
                          recording,
                        );
                      }

                      await OfflineDownloadService.removeDownload(
                        type: 'bhajan',
                        resourceId: bhajan.id,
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
                          content: Text('Saving bhajan and audio offline...'),
                        ),
                      );

                      for (final AudioRecording recording in recordings) {
                        await OfflineDownloadService.downloadAudioRecording(
                          recording,
                        );
                      }

                      await OfflineDownloadService.saveDownload(
                        type: 'bhajan',
                        resourceId: bhajan.id,
                        title: bhajan.title,
                        category: bhajan.category,
                        includesAudio: recordings.isNotEmpty,
                        audioCount: recordings.length,
                      );

                      messenger.hideCurrentSnackBar();
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            recordings.isEmpty
                                ? 'Bhajan saved offline'
                                : 'Bhajan saved offline with ${recordings.length} recording(s)',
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
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Loads all uploaded recordings for this bhajan.
              // This is better than using bhajan.audioUrl because one bhajan can have many recordings later.
              StreamBuilder<List<AudioRecording>>(
                stream: AudioRecordingService.watchRecordingsForContent(
                  contentType: 'bhajan',
                  contentId: bhajan.id,
                ),
                builder: (context, snapshot) {
                  final List<AudioRecording> recordings = snapshot.data ?? [];

                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (recordings.isEmpty) {
                    return const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('No bhajan recording uploaded yet'),
                      ),
                    );
                  }

                  return Column(
                    children: recordings.map((recording) {
                      return Card(
                        child: ListTile(
                          leading: const Icon(Icons.music_note_rounded),
                          title: Text(recording.title),
                          subtitle: Text(
                            '${recording.speakerName} • ${recording.language}',
                          ),
                          trailing: IconButton(
                            onPressed: () async {
                              await AudioPlayerService.playRecording(recording);
                            },
                            icon: const Icon(Icons.play_arrow_rounded),
                            tooltip: 'Play recording',
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),

              const SizedBox(height: 12),

              StreamBuilder<bool>(
                stream: AudioPlayerService.isPlayingStream,
                builder: (context, snapshot) {
                  final bool isPlaying = snapshot.data ?? false;

                  if (!isPlaying) {
                    return const SizedBox.shrink();
                  }

                  return FilledButton.icon(
                    onPressed: () async {
                      await AudioPlayerService.stop();
                    },
                    icon: const Icon(Icons.stop_rounded),
                    label: const Text('Stop Audio'),
                  );
                },
              ),

              const SizedBox(height: 20),

              if (bhajan.lyrics.trim().isNotEmpty)
                buildInfoSection(title: 'Lyrics', content: bhajan.lyrics),

              if (bhajan.romanTransliteration.trim().isNotEmpty)
                buildInfoSection(
                  title: 'Roman Transliteration',
                  content: bhajan.romanTransliteration,
                ),

              if (bhajan.hindiMeaning.trim().isNotEmpty)
                buildInfoSection(
                  title: 'Hindi Meaning',
                  content: bhajan.hindiMeaning,
                ),

              if (bhajan.meaning.trim().isNotEmpty)
                buildInfoSection(
                  title: 'English Meaning',
                  content: bhajan.meaning,
                ),

              if (bhajan.source.trim().isNotEmpty)
                buildInfoSection(title: 'Source', content: bhajan.source),
            ],
          ),
        ),
      ),
    );
  }
}
