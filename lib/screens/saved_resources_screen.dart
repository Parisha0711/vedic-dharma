import 'package:flutter/material.dart';
import 'package:vedic_dharma/services/bookmark_service.dart';
import 'package:vedic_dharma/models/mantra.dart';
import 'package:vedic_dharma/screens/mantra_detail_screen.dart';
import 'package:vedic_dharma/services/mantra_service.dart';
import 'package:vedic_dharma/models/bhajan.dart';
import 'package:vedic_dharma/screens/bhajan_detail_screen.dart';
import 'package:vedic_dharma/services/bhajan_service.dart';
import 'package:vedic_dharma/models/prayer_set.dart';
import 'package:vedic_dharma/screens/prayer_set_detail_screen.dart';
import 'package:vedic_dharma/services/prayer_set_service.dart';
import 'package:vedic_dharma/services/offline_download_service.dart';
import 'package:vedic_dharma/models/pdf_resource.dart';
import 'package:vedic_dharma/screens/pdf_resource_detail_screen.dart';
import 'package:vedic_dharma/services/pdf_resource_service.dart';

class SavedResourcesScreen extends StatefulWidget {
  const SavedResourcesScreen({super.key});

  @override
  State<SavedResourcesScreen> createState() => _SavedResourcesScreenState();
}

class _SavedResourcesScreenState extends State<SavedResourcesScreen> {
  bool showingDownloads = false;

  // Converts internal Firebase type names into user-friendly labels.
  String readableResourceType(String type) {
    switch (type) {
      case 'pdf_resource':
        return 'PDF';
      case 'prayerSet':
        return 'Prayer Set';
      case 'bhajan':
        return 'Bhajan';
      case 'mantra':
        return 'Mantra';
      default:
        return 'Resource';
    }
  }

  // Chooses an icon that matches the saved/offline resource type.
  IconData iconForResourceType(String type) {
    switch (type) {
      case 'pdf_resource':
        return Icons.picture_as_pdf_rounded;
      case 'prayerSet':
        return Icons.library_books_rounded;
      case 'bhajan':
        return Icons.music_note_rounded;
      case 'mantra':
        return Icons.self_improvement_rounded;
      default:
        return Icons.bookmark_rounded;
    }
  }

  // Opens the correct detail screen depending on the saved resource type.
  Future<void> openResource(
    BuildContext context, {
    required String type,
    required String resourceId,
  }) async {
    if (resourceId.isEmpty) {
      return;
    }

    if (type == 'pdf_resource') {
      final PdfResource? resource = await PdfResourceService.getPdfResourceById(
        resourceId,
      );

      if (!context.mounted) return;

      if (resource == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This PDF is no longer available')),
        );
        return;
      }

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => PdfResourceDetailScreen(resource: resource),
        ),
      );
      return;
    }

    if (type == 'bhajan') {
      final Bhajan? bhajan = await BhajanService.getBhajanById(resourceId);

      if (!context.mounted) return;

      if (bhajan == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This bhajan is no longer available')),
        );
        return;
      }

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => BhajanDetailScreen(bhajan: bhajan),
        ),
      );
    } else if (type == 'prayerSet') {
      final PrayerSet? prayerSet = await PrayerSetService.getPrayerSetById(
        resourceId,
      );

      if (!context.mounted) return;

      if (prayerSet == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('This prayer set is no longer available'),
          ),
        );
        return;
      }

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => PrayerSetDetailScreen(prayerSet: prayerSet),
        ),
      );
    } else {
      final Mantra? mantra = await MantraService.getMantraById(resourceId);

      if (!context.mounted) return;

      if (mantra == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This mantra is no longer available')),
        );
        return;
      }

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => MantraDetailScreen(mantra: mantra),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Saved Resources')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment<bool>(
                    value: false,
                    label: Text('Saved'),
                    icon: Icon(Icons.bookmark_rounded),
                  ),
                  ButtonSegment<bool>(
                    value: true,
                    label: Text('Offline'),
                    icon: Icon(Icons.download_rounded),
                  ),
                ],
                selected: {showingDownloads},
                onSelectionChanged: (Set<bool> selected) {
                  setState(() {
                    showingDownloads = selected.first;
                  });
                },
              ),

              const SizedBox(height: 16),

              Expanded(
                child: showingDownloads
                    // Offline tab: shows resources marked for offline use.
                    ? StreamBuilder<List<Map<String, dynamic>>>(
                        stream: OfflineDownloadService.watchDownloads(),
                        builder: (context, snapshot) {
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }

                          if (snapshot.hasError) {
                            return const Center(
                              child: Text('Unable to load offline downloads'),
                            );
                          }

                          final List<Map<String, dynamic>> downloads =
                              snapshot.data ?? [];

                          if (downloads.isEmpty) {
                            return const Center(
                              child: Text('No offline downloads yet'),
                            );
                          }

                          return ListView.separated(
                            itemCount: downloads.length,
                            separatorBuilder: (context, index) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final Map<String, dynamic> download =
                                  downloads[index];

                              final String type =
                                  download['type'] as String? ?? 'resource';
                              final String resourceId =
                                  download['resourceId'] as String? ?? '';
                              final String title =
                                  download['title'] as String? ?? 'Untitled';
                              final String category =
                                  download['category'] as String? ?? 'General';
                              final bool includesAudio =
                                  download['includesAudio'] as bool? ?? false;

                              final int audioCount =
                                  (download['audioCount'] as num? ?? 0).toInt();

                              final String audioLabel = includesAudio
                                  ? ' • $audioCount audio'
                                  : '';

                              return Card(
                                child: ListTile(
                                  leading: Icon(iconForResourceType(type)),
                                  title: Text(title),
                                  subtitle: Text(
                                    '${readableResourceType(type)} • $category$audioLabel',
                                  ),
                                  onTap: () {
                                    openResource(
                                      context,
                                      type: type,
                                      resourceId: resourceId,
                                    );
                                  },
                                  trailing: IconButton(
                                    onPressed: () async {
                                      if (resourceId.isEmpty) {
                                        return;
                                      }

                                      await OfflineDownloadService.removeDownload(
                                        type: type,
                                        resourceId: resourceId,
                                      );

                                      if (!context.mounted) return;

                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Removed from offline downloads',
                                          ),
                                        ),
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                    ),
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      )
                    // Saved tab: shows normal bookmarked resources.
                    : StreamBuilder<List<Map<String, dynamic>>>(
                        stream: BookmarkService.watchBookmarks(),
                        builder: (context, snapshot) {
                          // Loading state
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }

                          // error state
                          if (snapshot.hasError) {
                            return const Center(
                              child: Text('Unable to load saved resources'),
                            );
                          }

                          // get bookmarks list
                          final List<Map<String, dynamic>> bookmarks =
                              snapshot.data ?? [];

                          // empty state
                          if (bookmarks.isEmpty) {
                            return const Center(
                              child: Text('No saved resources yet'),
                            );
                          }

                          // list view
                          return ListView.separated(
                            itemCount: bookmarks.length,
                            separatorBuilder: (context, index) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final Map<String, dynamic> bookmark =
                                  bookmarks[index];

                              return Card(
                                child: ListTile(
                                  leading: Icon(
                                    iconForResourceType(
                                      bookmark['type'] as String? ?? 'mantra',
                                    ),
                                  ),
                                  title: Text(
                                    bookmark['title'] as String? ?? 'Untitled',
                                  ),
                                  subtitle: Text(
                                    '${readableResourceType(bookmark['type'] as String? ?? 'mantra')} • ${bookmark['category'] as String? ?? 'General'}',
                                  ),
                                  trailing: IconButton(
                                    onPressed: () async {
                                      final String type =
                                          bookmark['type'] as String? ??
                                          'mantra';

                                      final String resourceId =
                                          (bookmark['resourceId'] as String?) ??
                                          (bookmark['mantraId'] as String?) ??
                                          '';

                                      if (resourceId.isEmpty) {
                                        return;
                                      }

                                      await BookmarkService.removeBookmark(
                                        type: type,
                                        resourceId: resourceId,
                                      );

                                      if (!context.mounted) return;

                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Removed from saved resources',
                                          ),
                                        ),
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                    ),
                                    tooltip: 'Remove saved resource',
                                  ),
                                  onTap: () {
                                    final String type =
                                        bookmark['type'] as String? ?? 'mantra';

                                    final String resourceId =
                                        (bookmark['resourceId'] as String?) ??
                                        (bookmark['mantraId'] as String?) ??
                                        '';

                                    openResource(
                                      context,
                                      type: type,
                                      resourceId: resourceId,
                                    );
                                  },
                                ),
                              );
                            },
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
