import 'package:flutter/material.dart';
import 'package:vedic_dharma/models/mantra.dart';
import 'package:vedic_dharma/services/mantra_service.dart';
import 'package:vedic_dharma/screens/mantra_detail_screen.dart';
import 'package:vedic_dharma/services/audio_player_service.dart';
import 'package:vedic_dharma/models/mantra_group.dart';
import 'package:vedic_dharma/services/mantra_group_service.dart';

// Displays Mantra Library screen
// Users can browse all mantras stored in Firebase Firestore.
// Stateful because this screen will later support search text, filters and selected categories
class MantraLibraryScreen extends StatefulWidget {
  const MantraLibraryScreen({super.key});

  @override
  State<MantraLibraryScreen> createState() => _MantraLibraryScreenState();
}

class _MantraLibraryScreenState extends State<MantraLibraryScreen> {
  // Stores whatever users types in the search box
  final TextEditingController searchController = TextEditingController();

  // Tracks whether user is browsing individual mantras or mantra groups.
  bool showingGroups = false;

  // Converts one mantra card object into one visible card in the list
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
              // Small icon box on the left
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

              // Expanded gives text remaining horizontal space without pushing the play button off-screen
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

              // Audio playback
              IconButton(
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

  // Opens a bottom sheet showing all mantras inside one group.
  // This lets users read grouped mantras without leaving the library screen first.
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
              // Search box UI.
              TextField(
                controller: searchController,
                // runs everytime user types
                onChanged: (String value) {
                  // Rebuilds screen because something changed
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

              // Gives Firebase list the remaining vertical space inside the column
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
