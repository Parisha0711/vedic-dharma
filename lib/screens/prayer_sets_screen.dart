import 'package:flutter/material.dart';
import 'package:vedic_dharma/models/prayer_set.dart';
import 'package:vedic_dharma/services/prayer_set_service.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';
import 'package:vedic_dharma/screens/prayer_set_detail_screen.dart';
import 'package:vedic_dharma/services/user_prayer_set_service.dart';
import 'package:vedic_dharma/models/mantra.dart';
import 'package:vedic_dharma/models/bhajan.dart';
import 'package:vedic_dharma/services/mantra_service.dart';
import 'package:vedic_dharma/services/bhajan_service.dart';

// Displays ready-made prayer sequences
class PrayerSetsScreen extends StatefulWidget {
  const PrayerSetsScreen({super.key});

  @override
  State<PrayerSetsScreen> createState() => _PrayerSetsScreenState();
}

class _PrayerSetsScreenState extends State<PrayerSetsScreen> {
  String searchText = '';

  // Converts one PrayerSet object into tappable card
  Widget buildPrayerSetCard(
    BuildContext context,
    PrayerSet prayerSet, {
    bool canEdit = false,
  }) {
    final int stepCount = prayerSet.items.length;
    final String stepLabel = stepCount == 1 ? '1 step' : '$stepCount steps';

    final String categoryLabel = prayerSet.category.trim().isEmpty
        ? 'General'
        : prayerSet.category.trim();
    return Card(
      elevation: 0,
      child: ListTile(
        leading: const Icon(Icons.auto_stories_rounded),
        title: Text(prayerSet.title),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (prayerSet.description.trim().isNotEmpty)
                Text(prayerSet.description),

              const SizedBox(height: 4),

              Text(
                '$stepLabel • $categoryLabel',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        trailing: canEdit
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed: () {
                      showUserPrayerSetForm(context, prayerSet: prayerSet);
                    },
                    icon: const Icon(Icons.edit_outlined),
                  ),
                  IconButton(
                    onPressed: () {
                      confirmDeleteUserPrayerSet(context, prayerSet);
                    },
                    icon: const Icon(Icons.delete_outline_rounded),
                  ),
                ],
              )
            : const Icon(Icons.chevron_right_rounded),
        onTap: () {
          // Opens selected prayer sequence
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => PrayerSetDetailScreen(prayerSet: prayerSet),
            ),
          );
        },
      ),
    );
  }

  // Opens a simple form so a signed-in user can create a private prayer set.
  // This is the user version, so it saves to users/{userId}/prayer_sets.
  Future<void> showUserPrayerSetForm(
    BuildContext context, {
    PrayerSet? prayerSet,
  }) async {
    final formKey = GlobalKey<FormState>();

    final titleController = TextEditingController(text: prayerSet?.title ?? '');
    final descriptionController = TextEditingController(
      text: prayerSet?.description ?? '',
    );
    final categoryController = TextEditingController(
      text: prayerSet?.category ?? '',
    );

    final List<PrayerSetItem> selectedItems = List<PrayerSetItem>.from(
      prayerSet?.items ?? const <PrayerSetItem>[],
    );

    final List<Mantra> availableMantras =
        await MantraService.watchMantras().first;
    final List<Bhajan> availableBhajans =
        await BhajanService.watchBhajans().first;

    if (!context.mounted) return;

    String itemTitle(PrayerSetItem item) {
      if (item.type == 'mantra') {
        for (final Mantra mantra in availableMantras) {
          if (mantra.id == item.id) {
            return mantra.displayTitle;
          }
        }
      }

      if (item.type == 'bhajan') {
        for (final Bhajan bhajan in availableBhajans) {
          if (bhajan.id == item.id) {
            return bhajan.title;
          }
        }
      }

      return 'Instruction';
    }

    IconData itemIcon(PrayerSetItem item) {
      if (item.type == 'mantra') return Icons.self_improvement_rounded;
      if (item.type == 'bhajan') return Icons.music_note_rounded;
      return Icons.info_outline_rounded;
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 24,
                right: 24,
                top: 24,
                bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        prayerSet == null
                            ? 'CREATE MY PRAYER SET'
                            : 'EDIT MY PRAYER SET',
                        style: AppTextStyles.sectionTitle,
                      ),

                      const SizedBox(height: 16),

                      TextFormField(
                        controller: titleController,
                        decoration: const InputDecoration(
                          labelText: 'Title',
                          hintText: 'My Morning Prayer',
                          border: OutlineInputBorder(),
                        ),
                        validator: (String? value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Please enter a title';
                          }
                          return null;
                        },
                      ),

                      const SizedBox(height: 16),

                      TextFormField(
                        controller: descriptionController,
                        decoration: const InputDecoration(
                          labelText: 'Description',
                          hintText: 'A prayer set I use every morning',
                          border: OutlineInputBorder(),
                        ),
                        maxLines: 2,
                      ),

                      const SizedBox(height: 16),

                      TextFormField(
                        controller: categoryController,
                        decoration: const InputDecoration(
                          labelText: 'Category',
                          hintText: 'Daily',
                          border: OutlineInputBorder(),
                        ),
                      ),

                      const SizedBox(height: 20),

                      Text('Prayer Items', style: AppTextStyles.smallTitle),

                      const SizedBox(height: 8),

                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                final Mantra? selectedMantra =
                                    await chooseMantra(
                                      sheetContext,
                                      availableMantras,
                                    );

                                if (selectedMantra == null) return;

                                setModalState(() {
                                  selectedItems.add(
                                    PrayerSetItem(
                                      type: 'mantra',
                                      id: selectedMantra.id,
                                      instruction: '',
                                    ),
                                  );
                                });
                              },
                              icon: const Icon(Icons.self_improvement_rounded),
                              label: const Text('Mantra'),
                            ),
                          ),

                          const SizedBox(width: 8),

                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                final Bhajan? selectedBhajan =
                                    await chooseBhajan(
                                      sheetContext,
                                      availableBhajans,
                                    );

                                if (selectedBhajan == null) return;

                                setModalState(() {
                                  selectedItems.add(
                                    PrayerSetItem(
                                      type: 'bhajan',
                                      id: selectedBhajan.id,
                                      instruction: '',
                                    ),
                                  );
                                });
                              },
                              icon: const Icon(Icons.music_note_rounded),
                              label: const Text('Bhajan'),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 8),

                      OutlinedButton.icon(
                        onPressed: () {
                          setModalState(() {
                            selectedItems.add(
                              const PrayerSetItem(
                                type: 'instruction',
                                id: '',
                                instruction: 'New instruction',
                              ),
                            );
                          });
                        },
                        icon: const Icon(Icons.info_outline_rounded),
                        label: const Text('Instruction'),
                      ),

                      const SizedBox(height: 12),

                      if (selectedItems.isEmpty)
                        const Card(
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: Text('No prayer items added yet'),
                          ),
                        )
                      else
                        Column(
                          children: selectedItems.asMap().entries.map((entry) {
                            final int index = entry.key;
                            final PrayerSetItem item = entry.value;
                            return Card(
                              child: ListTile(
                                leading: Icon(itemIcon(item)),
                                title: Text('${index + 1}. ${itemTitle(item)}'),
                                subtitle: Text(
                                  item.instruction.isEmpty
                                      ? '${item.type.toUpperCase()} • Tap to add instruction'
                                      : '${item.type.toUpperCase()}\n${item.instruction}',
                                ),

                                // Any prayer item can store an optional instruction for guided prayer mode.
                                onTap: () async {
                                  final instructionController =
                                      TextEditingController(
                                        text: item.instruction,
                                      );

                                  final String? updatedInstruction =
                                      await showDialog<String>(
                                        context: sheetContext,
                                        builder: (context) {
                                          return AlertDialog(
                                            title: const Text(
                                              'Edit Instruction',
                                            ),
                                            content: TextField(
                                              controller: instructionController,
                                              maxLines: 4,
                                              decoration: const InputDecoration(
                                                labelText: 'Instruction',
                                                border: OutlineInputBorder(),
                                              ),
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () {
                                                  Navigator.pop(context);
                                                },
                                                child: const Text('Cancel'),
                                              ),
                                              FilledButton(
                                                onPressed: () {
                                                  Navigator.pop(
                                                    context,
                                                    instructionController.text
                                                        .trim(),
                                                  );
                                                },
                                                child: const Text('Save'),
                                              ),
                                            ],
                                          );
                                        },
                                      );

                                  instructionController.dispose();

                                  if (updatedInstruction == null) {
                                    return;
                                  }

                                  setModalState(() {
                                    selectedItems[index] = PrayerSetItem(
                                      type: item.type,
                                      id: item.id,
                                      instruction: updatedInstruction,
                                    );
                                  });
                                },

                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      onPressed: index == 0
                                          ? null
                                          : () {
                                              setModalState(() {
                                                final PrayerSetItem itemToMove =
                                                    selectedItems.removeAt(
                                                      index,
                                                    );
                                                selectedItems.insert(
                                                  index - 1,
                                                  itemToMove,
                                                );
                                              });
                                            },
                                      icon: const Icon(
                                        Icons.arrow_upward_rounded,
                                      ),
                                      tooltip: 'Move up',
                                    ),
                                    IconButton(
                                      onPressed:
                                          index == selectedItems.length - 1
                                          ? null
                                          : () {
                                              setModalState(() {
                                                final PrayerSetItem itemToMove =
                                                    selectedItems.removeAt(
                                                      index,
                                                    );
                                                selectedItems.insert(
                                                  index + 1,
                                                  itemToMove,
                                                );
                                              });
                                            },
                                      icon: const Icon(
                                        Icons.arrow_downward_rounded,
                                      ),
                                      tooltip: 'Move down',
                                    ),
                                    IconButton(
                                      onPressed: () {
                                        setModalState(() {
                                          selectedItems.removeAt(index);
                                        });
                                      },
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                      ),
                                      tooltip: 'Remove',
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),

                      const SizedBox(height: 20),

                      FilledButton(
                        onPressed: () async {
                          final bool isValid = formKey.currentState!.validate();

                          if (!isValid) return;

                          if (selectedItems.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Please add at least one mantra, bhajan, or instruction',
                                ),
                              ),
                            );
                            return;
                          }

                          final String title = titleController.text.trim();

                          final String generatedId = title
                              .toLowerCase()
                              .replaceAll(RegExp(r'\s+'), '_')
                              .replaceAll(RegExp(r'[^a-z0-9_]'), '');

                          final PrayerSet updatedPrayerSet = PrayerSet(
                            id:
                                prayerSet?.id ??
                                'user_set_${generatedId}_${DateTime.now().millisecondsSinceEpoch}',
                            title: title,
                            description: descriptionController.text.trim(),
                            category: categoryController.text.trim(),
                            items: List<PrayerSetItem>.from(selectedItems),
                            isFeatured: false,
                            // Private sets keep their existing rhythm. New
                            // private sets use the same one-second default.
                            transitionDelaySeconds:
                                prayerSet?.transitionDelaySeconds ?? 1,
                          );

                          await UserPrayerSetService.savePrayerSet(
                            updatedPrayerSet,
                          );

                          if (!context.mounted) return;

                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                prayerSet == null
                                    ? 'Prayer set created'
                                    : 'Prayer set updated',
                              ),
                            ),
                          );

                          if (!sheetContext.mounted) return;
                          Navigator.pop(sheetContext);
                        },
                        child: Text(
                          prayerSet == null
                              ? 'Create Prayer Set'
                              : 'Save Changes',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    titleController.dispose();
    descriptionController.dispose();
    categoryController.dispose();
  }

  Future<Mantra?> chooseMantra(
    BuildContext context,
    List<Mantra> mantras,
  ) async {
    String searchText = '';

    return showModalBottomSheet<Mantra>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final List<Mantra> filteredMantras = mantras.where((mantra) {
              return mantra.displayTitle.toLowerCase().contains(
                    searchText.toLowerCase(),
                  ) ||
                  mantra.category.toLowerCase().contains(
                    searchText.toLowerCase(),
                  );
            }).toList();

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    TextField(
                      decoration: const InputDecoration(
                        hintText: 'Search mantras...',
                        prefixIcon: Icon(Icons.search_rounded),
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (String value) {
                        setModalState(() {
                          searchText = value;
                        });
                      },
                    ),

                    const SizedBox(height: 12),

                    Expanded(
                      child: ListView.builder(
                        itemCount: filteredMantras.length,
                        itemBuilder: (context, index) {
                          final Mantra mantra = filteredMantras[index];

                          return ListTile(
                            leading: const Icon(Icons.self_improvement_rounded),
                            title: Text(mantra.displayTitle),
                            subtitle: Text(mantra.category),
                            onTap: () {
                              Navigator.pop(context, mantra);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<Bhajan?> chooseBhajan(
    BuildContext context,
    List<Bhajan> bhajans,
  ) async {
    String searchText = '';

    return showModalBottomSheet<Bhajan>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final List<Bhajan> filteredBhajans = bhajans.where((bhajan) {
              return bhajan.title.toLowerCase().contains(
                    searchText.toLowerCase(),
                  ) ||
                  bhajan.category.toLowerCase().contains(
                    searchText.toLowerCase(),
                  );
            }).toList();

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    TextField(
                      decoration: const InputDecoration(
                        hintText: 'Search bhajans...',
                        prefixIcon: Icon(Icons.search_rounded),
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (String value) {
                        setModalState(() {
                          searchText = value;
                        });
                      },
                    ),

                    const SizedBox(height: 12),

                    Expanded(
                      child: ListView.builder(
                        itemCount: filteredBhajans.length,
                        itemBuilder: (context, index) {
                          final Bhajan bhajan = filteredBhajans[index];

                          return ListTile(
                            leading: const Icon(Icons.music_note_rounded),
                            title: Text(bhajan.title),
                            subtitle: Text(bhajan.category),
                            onTap: () {
                              Navigator.pop(context, bhajan);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // Confirms before deleting a private prayer set created by the user.
  Future<void> confirmDeleteUserPrayerSet(
    BuildContext context,
    PrayerSet prayerSet,
  ) async {
    final bool? shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Delete Prayer Set?'),
          content: Text(
            'Are you sure you want to delete "${prayerSet.title}"?',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context, false);
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(context, true);
              },
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (shouldDelete != true) {
      return;
    }

    await UserPrayerSetService.deletePrayerSet(prayerSet.id);

    if (!context.mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Prayer set deleted')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Prayer Sets')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          showUserPrayerSetForm(context);
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Create Set'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('PRAYER SETS', style: AppTextStyles.sectionTitle),

              const SizedBox(height: 8),

              const Text('Ready-made mantra sequences for daily prayer.'),

              const SizedBox(height: 20),

              TextField(
                decoration: const InputDecoration(
                  hintText: 'Search prayer sets...',
                  prefixIcon: Icon(Icons.search_rounded),
                  border: OutlineInputBorder(),
                ),
                onChanged: (String value) {
                  setState(() {
                    searchText = value;
                  });
                },
              ),

              const SizedBox(height: 20),

              Expanded(
                child: ListView(
                  children: [
                    Text('MY PRAYER SETS', style: AppTextStyles.smallTitle),

                    const SizedBox(height: 12),

                    StreamBuilder<List<PrayerSet>>(
                      stream: UserPrayerSetService.watchPrayerSets(),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }

                        if (snapshot.hasError) {
                          return const Text('Unable to load your prayer sets');
                        }

                        final List<PrayerSet> allMyPrayerSets =
                            snapshot.data ?? [];
                        final String query = searchText.trim().toLowerCase();

                        final List<PrayerSet>
                        myPrayerSets = allMyPrayerSets.where((prayerSet) {
                          return query.isEmpty ||
                              prayerSet.title.toLowerCase().contains(query) ||
                              prayerSet.description.toLowerCase().contains(
                                query,
                              ) ||
                              prayerSet.category.toLowerCase().contains(query);
                        }).toList();

                        if (allMyPrayerSets.isEmpty) {
                          return const Text(
                            'You have not created any prayer sets yet.',
                          );
                        }

                        if (myPrayerSets.isEmpty) {
                          return const Text(
                            'No matching personal prayer sets found.',
                          );
                        }

                        return Column(
                          children: myPrayerSets.map((prayerSet) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: buildPrayerSetCard(
                                context,
                                prayerSet,
                                canEdit: true,
                              ),
                            );
                          }).toList(),
                        );
                      },
                    ),

                    const SizedBox(height: 28),

                    Text(
                      'OFFICIAL PRAYER SETS',
                      style: AppTextStyles.smallTitle,
                    ),

                    const SizedBox(height: 12),

                    StreamBuilder<List<PrayerSet>>(
                      stream: PrayerSetService.watchPrayerSets(),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }

                        if (snapshot.hasError) {
                          return const Text(
                            'Unable to load official prayer sets',
                          );
                        }

                        final List<PrayerSet> allPrayerSets =
                            snapshot.data ?? [];
                        final String query = searchText.trim().toLowerCase();

                        final List<PrayerSet> prayerSets = allPrayerSets.where((
                          prayerSet,
                        ) {
                          return query.isEmpty ||
                              prayerSet.title.toLowerCase().contains(query) ||
                              prayerSet.description.toLowerCase().contains(
                                query,
                              ) ||
                              prayerSet.category.toLowerCase().contains(query);
                        }).toList();

                        if (allPrayerSets.isEmpty) {
                          return const Text('No official prayer sets found');
                        }

                        if (prayerSets.isEmpty) {
                          return const Text(
                            'No matching official prayer sets found.',
                          );
                        }

                        return Column(
                          children: prayerSets.map((prayerSet) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: buildPrayerSetCard(context, prayerSet),
                            );
                          }).toList(),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
