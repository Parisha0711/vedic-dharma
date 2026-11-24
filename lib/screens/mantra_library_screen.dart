import 'dart:io';

import 'package:flutter/material.dart';
import 'package:vedic_dharma/models/audio_recording.dart';
import 'package:vedic_dharma/models/mantra.dart';
import 'package:vedic_dharma/services/mantra_service.dart';
import 'package:vedic_dharma/screens/mantra_detail_screen.dart';
import 'package:vedic_dharma/services/audio_player_service.dart';
import 'package:vedic_dharma/models/mantra_group.dart';
import 'package:vedic_dharma/services/mantra_group_service.dart';
import 'package:vedic_dharma/services/audio_recording_service.dart';
import 'package:vedic_dharma/services/offline_download_service.dart';

// Displays mantras and groups from Firestore with search.
class MantraLibraryScreen extends StatefulWidget {
  const MantraLibraryScreen({super.key});

  @override
  State<MantraLibraryScreen> createState() => _MantraLibraryScreenState();
}

class _MantraLibraryScreenState extends State<MantraLibraryScreen> {
  late final _audioPlayback = MantraLibraryAudioPlayback(
    loadRecordings: (id) => AudioRecordingService.getRecordingsForContent(
      contentType: 'mantra',
      contentId: id,
    ),
    localPathFor: OfflineDownloadService.getLocalAudioPath,
    localFileExists: (path) => File(path).exists(),
    playLocal: (path, onRequested) => AudioPlayerService.playLocalFile(
      path,
      onPlaybackRequested: onRequested,
    ),
    playUrl: (url, onRequested) => AudioPlayerService.playFromUrl(
      url,
      onPlaybackRequested: onRequested,
    ),
    isCurrent: () => mounted && (ModalRoute.of(context)?.isCurrent ?? true),
  );

  final TextEditingController searchController = TextEditingController();

  // Tracks whether user is browsing individual mantras or mantra groups.
  bool showingGroups = false;

  // Builds a mantra card with its playback button.
  Widget buildMantraCard(Mantra mantra) {
    return Card(
      elevation: 0,
      // Makes whole card open the detail page, not only the play button.
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => MantraDetailScreen(mantra: mantra),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Theme.of(
                    context,
                  ).colorScheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.self_improvement_rounded),
              ),

              const SizedBox(width: 14),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mantra.displayTitle,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      mantra.romanTransliteration,
                      // Long transliterations are shortened so card stays neat
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 12),

              IconButton(
                icon: const Icon(Icons.play_arrow_rounded),
                onPressed: () async {
                  final result = await _audioPlayback.play(
                    mantra.id,
                    legacyUrl: mantra.audioUrl,
                  );
                  if (!mounted ||
                      result == MantraAudioResult.played ||
                      result == MantraAudioResult.ignored) {
                    return;
                  }

                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        result == MantraAudioResult.unavailable
                            ? 'No audio recording available for this mantra'
                            : 'Unable to play audio. Please try again.',
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Converts one mantra group into a visible card in the Groups tab.
  Widget buildMantraGroupCard(MantraGroup group) {
    return Card(
      elevation: 0,
      child: ListTile(
        leading: const Icon(Icons.folder_rounded),
        title: Text(group.title),
        subtitle: Text('${group.category} • ${group.mantraIds.length} mantras'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () {
          showMantraGroupSheet(group);
        },
      ),
    );
  }

  // Previews the group's mantras without leaving the library.
  Future<void> showMantraGroupSheet(MantraGroup group) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: SizedBox(
              height: MediaQuery.of(sheetContext).size.height * 0.75,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    group.title,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 8),

                  Text(group.description),

                  const SizedBox(height: 8),

                  Text('${group.category} • ${group.mantraIds.length} mantras'),

                  const SizedBox(height: 20),

                  Expanded(
                    child: group.mantraIds.isEmpty
                        ? const Center(
                            child: Text('No mantras added to this group yet.'),
                          )
                        : ListView.separated(
                            itemCount: group.mantraIds.length,
                            separatorBuilder: (context, index) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final String mantraId = group.mantraIds[index];

                              return FutureBuilder<Mantra?>(
                                future: MantraService.getMantraById(mantraId),
                                builder: (context, snapshot) {
                                  if (snapshot.connectionState ==
                                      ConnectionState.waiting) {
                                    return const Card(
                                      child: ListTile(
                                        title: Text('Loading mantra...'),
                                      ),
                                    );
                                  }

                                  final Mantra? mantra = snapshot.data;

                                  if (mantra == null) {
                                    return Card(
                                      child: ListTile(
                                        leading: const Icon(
                                          Icons.error_outline,
                                        ),
                                        title: Text(mantraId),
                                        subtitle: const Text(
                                          'This mantra could not be loaded.',
                                        ),
                                      ),
                                    );
                                  }

                                  return Card(
                                    elevation: 0,
                                    child: ListTile(
                                      leading: CircleAvatar(
                                        child: Text('${index + 1}'),
                                      ),
                                      title: Text(mantra.displayTitle),
                                      subtitle: Text(mantra.category),
                                      trailing: const Icon(
                                        Icons.chevron_right_rounded,
                                      ),
                                      onTap: () {
                                        Navigator.pop(sheetContext);

                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) =>
                                                MantraDetailScreen(
                                                  mantra: mantra,
                                                ),
                                          ),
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
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mantra Library')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: searchController,
                onChanged: (String value) {
                  // Refreshes the filtered list when the search text changes.
                  setState(() {});
                },
                decoration: InputDecoration(
                  hintText: 'Search Mantras....',
                  prefixIcon: const Icon(Icons.search_rounded),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment<bool>(
                    value: false,
                    label: Text('Mantras'),
                    icon: Icon(Icons.self_improvement_rounded),
                  ),
                  ButtonSegment<bool>(
                    value: true,
                    label: Text('Groups'),
                    icon: Icon(Icons.folder_rounded),
                  ),
                ],
                selected: {showingGroups},
                onSelectionChanged: (Set<bool> selected) {
                  setState(() {
                    showingGroups = selected.first;
                  });
                },
              ),

              const SizedBox(height: 20),

              Expanded(
                child: showingGroups
                    // Groups tab: loads mantra groups from Firestore.
                    ? StreamBuilder<List<MantraGroup>>(
                        stream: MantraGroupService.watchMantraGroups(),
                        builder: (context, snapshot) {
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }

                          if (snapshot.hasError) {
                            return const Center(
                              child: Text('Unable to load mantra groups'),
                            );
                          }

                          final List<MantraGroup> groups = snapshot.data ?? [];

                          final String searchText = searchController.text
                              .trim()
                              .toLowerCase();

                          final List<MantraGroup> visibleGroups =
                              searchText.isEmpty
                              ? groups
                              : groups.where((group) {
                                  return group.title.toLowerCase().contains(
                                        searchText,
                                      ) ||
                                      group.description.toLowerCase().contains(
                                        searchText,
                                      ) ||
                                      group.category.toLowerCase().contains(
                                        searchText,
                                      ) ||
                                      group.mantraIds.any(
                                        (id) => id.toLowerCase().contains(
                                          searchText,
                                        ),
                                      );
                                }).toList();

                          if (visibleGroups.isEmpty) {
                            return const Center(
                              child: Text('No mantra groups found'),
                            );
                          }

                          return ListView.separated(
                            itemCount: visibleGroups.length,
                            separatorBuilder: (context, index) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final MantraGroup group = visibleGroups[index];
                              return buildMantraGroupCard(group);
                            },
                          );
                        },
                      )
                    // Mantras tab: loads individual mantras from Firestore.
                    : StreamBuilder<List<Mantra>>(
                        stream: MantraService.watchMantras(),
                        builder: (context, snapshot) {
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }

                          if (snapshot.hasError) {
                            return const Center(
                              child: Text('Unable to load mantras'),
                            );
                          }

                          final List<Mantra> mantras = snapshot.data ?? [];

                          final String searchText = searchController.text
                              .trim()
                              .toLowerCase();

                          final List<Mantra> visibleMantras = searchText.isEmpty
                              ? mantras
                              : mantras.where((mantra) {
                                  return mantra.displayTitle
                                          .toLowerCase()
                                          .contains(searchText) ||
                                      mantra.romanTransliteration
                                          .toLowerCase()
                                          .contains(searchText) ||
                                      mantra.category.toLowerCase().contains(
                                        searchText,
                                      ) ||
                                      mantra.tags.any(
                                        (tag) => tag.toLowerCase().contains(
                                          searchText,
                                        ),
                                      );
                                }).toList();

                          if (visibleMantras.isEmpty) {
                            return const Center(
                              child: Text('No mantras found'),
                            );
                          }

                          return ListView.separated(
                            itemCount: visibleMantras.length,
                            separatorBuilder: (context, index) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final Mantra mantra = visibleMantras[index];
                              return buildMantraCard(mantra);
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

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }
}

enum MantraAudioResult { played, unavailable, failed, ignored }

// Keeps recording selection and fallbacks local to the Mantra Library.
class MantraLibraryAudioPlayback {
  MantraLibraryAudioPlayback({
    required this.loadRecordings,
    required this.localPathFor,
    required this.localFileExists,
    required this.playLocal,
    required this.playUrl,
    required this.isCurrent,
  });

  final Future<List<AudioRecording>> Function(String) loadRecordings;
  final Future<String> Function(AudioRecording) localPathFor;
  final Future<bool> Function(String) localFileExists;
  final Future<void> Function(String, VoidCallback) playLocal;
  final Future<void> Function(String, VoidCallback) playUrl;
  final bool Function() isCurrent;

  bool _loading = false;
  int _request = 0;

  bool _isHttpUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  Future<MantraAudioResult> play(String mantraId, {String? legacyUrl}) async {
    if (_loading || !isCurrent()) return MantraAudioResult.ignored;
    _loading = true;
    final request = ++_request;
    var failed = false;

    bool current() => request == _request && isCurrent();

    Future<bool> attempt(
      Future<void> Function(VoidCallback) playback,
    ) async {
      if (!current()) return false;
      _loading = true;
      try {
        await playback(() {
          // Allow track changes once loading finishes, not only when audio ends.
          if (current()) _loading = false;
        });
        return true;
      } catch (_) {
        failed = true;
        return false;
      } finally {
        if (current()) _loading = true;
      }
    }

    try {
      var recordings = <AudioRecording>[];
      try {
        recordings = await loadRecordings(mantraId);
      } catch (_) {
        failed = true;
      }
      if (!current()) return MantraAudioResult.ignored;

      // Prefer the recording marked as primary.
      final ordered = [
        ...recordings.where((recording) => recording.isPrimary),
        ...recordings.where((recording) => !recording.isPrimary),
      ];
      for (final recording in ordered) {
        if (!current()) return MantraAudioResult.ignored;
        String? localPath;
        try {
          final path = await localPathFor(recording);
          if (!current()) return MantraAudioResult.ignored;
          if (await localFileExists(path)) localPath = path;
        } catch (_) {
          failed = true;
        }
        if (!current()) return MantraAudioResult.ignored;

        if (localPath != null &&
            await attempt((ready) => playLocal(localPath!, ready))) {
          return current()
              ? MantraAudioResult.played
              : MantraAudioResult.ignored;
        }
        if (!current()) return MantraAudioResult.ignored;

        final url = recording.audioUrl.trim();
        if (_isHttpUrl(url)) {
          if (await attempt((ready) => playUrl(url, ready))) {
            return current()
                ? MantraAudioResult.played
                : MantraAudioResult.ignored;
          }
        } else if (url.isNotEmpty) {
          failed = true;
        }
      }
      if (!current()) return MantraAudioResult.ignored;

      // Fallback for older mantras using a direct URL.
      final url = legacyUrl?.trim() ?? '';
      if (_isHttpUrl(url)) {
        if (await attempt((ready) => playUrl(url, ready))) {
          return current()
              ? MantraAudioResult.played
              : MantraAudioResult.ignored;
        }
      } else if (url.isNotEmpty) {
        failed = true;
      }
      if (!current()) return MantraAudioResult.ignored;
      return failed ? MantraAudioResult.failed : MantraAudioResult.unavailable;
    } finally {
      // An older request must not unlock or retry over a newer selection.
      if (request == _request) _loading = false;
    }
  }
}
