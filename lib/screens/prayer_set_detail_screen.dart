import 'package:flutter/material.dart';
import 'package:vedic_dharma/models/prayer_set.dart';
import 'package:vedic_dharma/screens/prayer_mode_screen.dart';
import 'package:vedic_dharma/screens/prayer_book_mode_screen.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';
import 'package:vedic_dharma/services/bookmark_service.dart';
import 'package:vedic_dharma/services/offline_download_service.dart';
import 'package:vedic_dharma/models/mantra.dart';
import 'package:vedic_dharma/models/bhajan.dart';
import 'package:vedic_dharma/services/mantra_service.dart';
import 'package:vedic_dharma/services/bhajan_service.dart';
import 'package:vedic_dharma/screens/mantra_detail_screen.dart';
import 'package:vedic_dharma/screens/bhajan_detail_screen.dart';
import 'package:vedic_dharma/main.dart';
import 'package:vedic_dharma/models/audio_recording.dart';
import 'package:vedic_dharma/models/mantra_group.dart';
import 'package:vedic_dharma/screens/mantra_group_detail_screen.dart';
import 'package:vedic_dharma/services/mantra_group_service.dart';
import 'package:vedic_dharma/services/prayer_item_resolver.dart';

class PrayerSetDetailScreen extends StatelessWidget {
  const PrayerSetDetailScreen({super.key, required this.prayerSet});

  final PrayerSet prayerSet;

  // Loads recordings for direct items and for mantras nested in a selected group.
  Future<List<AudioRecording>> loadPrayerSetRecordings() async {
    return PrayerItemResolver.loadAudioRecordings(prayerSet.items);
  }

  IconData iconForItemType(String type) {
    switch (type) {
      case 'mantra':
        return Icons.self_improvement_rounded;
      case 'bhajan':
        return Icons.music_note_rounded;
      case PrayerItemResolver.mantraGroupType:
        return Icons.folder_copy_rounded;
      default:
        return Icons.info_outline_rounded;
    }
  }

  // Opens Guided Mode.
  // startAutomatically decides whether audio starts immediately or waits for user.
  void openPrayerMode(
    BuildContext context, {
    required bool startAutomatically,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PrayerModeScreen(
          prayerSet: prayerSet,
          startAutomatically: startAutomatically,
        ),
      ),
    );
  }

  // Shows the user the available ways to use this prayer set.
  void showPrayerModeOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: Icon(
                    guidedAutoplayPreference.value
                        ? Icons.queue_music_rounded
                        : Icons.play_arrow_rounded,
                  ),
                  title: const Text('Use My Default'),
                  subtitle: Text(
                    guidedAutoplayPreference.value
                        ? 'Auto Guided Mode'
                        : 'Guided Mode',
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    openPrayerMode(
                      context,
                      startAutomatically: guidedAutoplayPreference.value,
                    );
                  },
                ),
                const Divider(),

                ListTile(
                  leading: const Icon(Icons.menu_book_rounded),
                  title: const Text('Book Mode'),
                  subtitle: const Text('Read the prayer set manually'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            PrayerBookModeScreen(prayerSet: prayerSet),
                      ),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.play_arrow_rounded),
                  title: const Text('Guided Mode'),
                  subtitle: const Text('Move step by step with audio controls'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    openPrayerMode(context, startAutomatically: false);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.queue_music_rounded),
                  title: const Text('Auto Guided Mode'),
                  subtitle: Text(
                    guidedAutoplayPreference.value
                        ? 'Default from your audio settings'
                        : 'Play the full sequence automatically',
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    openPrayerMode(context, startAutomatically: true);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Loads the real mantra or bhajan object for one prayer-set step.
  Future<Object?> loadPrayerSetItemContent(PrayerSetItem item) {
    if (item.type == 'mantra') {
      return MantraService.getMantraById(item.id);
    }

    if (item.type == 'bhajan') {
      return BhajanService.getBhajanById(item.id);
    }

    if (item.type == PrayerItemResolver.mantraGroupType) {
      return MantraGroupService.getMantraGroupById(item.id);
    }

    return Future.value(null);
  }

  // Builds one Book Mode row.
  // It shows the actual title instead of showing only the Firebase id.
  Widget buildPrayerSetItemTile(
    BuildContext context,
    PrayerSetItem item,
    int index,
  ) {
    return FutureBuilder<Object?>(
      future: loadPrayerSetItemContent(item),
      builder: (context, snapshot) {
        final Object? content = snapshot.data;

        String title = item.type.toUpperCase();
        String preview = '';

        if (snapshot.connectionState == ConnectionState.waiting) {
          title = 'Loading ${item.type}...';
        } else if (content is Mantra) {
          title = content.displayTitle;

          final String source = content.source.trim();
          final String category = content.category.trim();

          preview = source.isNotEmpty
              ? source
              : category.isNotEmpty
              ? category
              : 'Mantra';
        } else if (content is Bhajan) {
          title = content.title;

          final String source = content.source.trim();
          final String category = content.category.trim();

          preview = source.isNotEmpty
              ? source
              : category.isNotEmpty
              ? category
              : 'Bhajan';
        } else if (content is MantraGroup) {
          title = content.title;
          preview = '${content.mantraIds.length} saved mantras';
        } else if (item.type == 'instruction') {
          title = 'Instruction';
          preview = item.instruction;
        } else {
          title = 'Missing ${item.type}';
          preview = item.id;
        }

        final String subtitle = [
          if (item.instruction.isNotEmpty && item.type != 'instruction')
            item.instruction,
          if (preview.isNotEmpty) preview,
        ].join('\n');

        return Card(
          elevation: 0,
          child: ListTile(
            leading: CircleAvatar(child: Icon(iconForItemType(item.type))),
            title: Text(
              '${index + 1}. $title',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: subtitle.isEmpty
                ? null
                : Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(height: 1.35),
                  ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () {
              if (content is Mantra) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => MantraDetailScreen(mantra: content),
                  ),
                );
              }

              if (content is Bhajan) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => BhajanDetailScreen(bhajan: content),
                  ),
                );
              }

              if (content is MantraGroup) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) =>
                        MantraGroupDetailScreen(group: content),
                  ),
                );
              }
            },
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(prayerSet.title),
        actions: [
          StreamBuilder<bool>(
            stream: BookmarkService.isBookmarked(
              type: 'prayerSet',
              resourceId: prayerSet.id,
            ),
            builder: (context, snapshot) {
              final bool isSaved = snapshot.data ?? false;

              return IconButton(
                onPressed: () async {
                  if (isSaved) {
                    await BookmarkService.removeBookmark(
                      type: 'prayerSet',
                      resourceId: prayerSet.id,
                    );
                  } else {
                    await BookmarkService.savePrayerSetBookmark(prayerSet);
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
          // Listens to Firestore so the download icon shows whether this prayer set is marked offline.
          StreamBuilder<bool>(
            stream: OfflineDownloadService.isDownloaded(
              type: 'prayerSet',
              resourceId: prayerSet.id,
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
                        await loadPrayerSetRecordings();

                    if (isDownloaded) {
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text('Removing offline prayer set...'),
                        ),
                      );

                      for (final AudioRecording recording in recordings) {
                        await OfflineDownloadService.removeLocalAudioFile(
                          recording,
                        );
                      }

                      await OfflineDownloadService.removeDownload(
                        type: 'prayerSet',
                        resourceId: prayerSet.id,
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
                          content: Text(
                            'Saving prayer set and audio offline...',
                          ),
                        ),
                      );

                      for (final AudioRecording recording in recordings) {
                        await OfflineDownloadService.downloadAudioRecording(
                          recording,
                        );
                      }

                      await OfflineDownloadService.saveDownload(
                        type: 'prayerSet',
                        resourceId: prayerSet.id,
                        title: prayerSet.title,
                        category: prayerSet.category,
                        includesAudio: recordings.isNotEmpty,
                        audioCount: recordings.length,
                      );

                      messenger.hideCurrentSnackBar();
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            recordings.isEmpty
                                ? 'Prayer set saved offline'
                                : 'Prayer set saved offline with ${recordings.length} recording(s)',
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
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (prayerSet.description.trim().isNotEmpty)
                Text(prayerSet.description),
              const SizedBox(height: 20),

              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: prayerSet.items.isEmpty
                      ? null
                      : () {
                          showPrayerModeOptions(context);
                        },
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Start Prayer Set'),
                ),
              ),

              const SizedBox(height: 20),

              Text('Book Mode', style: AppTextStyles.smallTitle),
              const SizedBox(height: 12),

              Expanded(
                child: prayerSet.items.isEmpty
                    ? const Center(
                        child: Text(
                          'No items added to this prayer set yet.',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.separated(
                        itemCount: prayerSet.items.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final PrayerSetItem item = prayerSet.items[index];

                          return buildPrayerSetItemTile(context, item, index);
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
