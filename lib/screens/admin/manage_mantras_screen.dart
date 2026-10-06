import 'package:flutter/material.dart';
import 'package:vedic_dharma/models/mantra.dart';
import 'package:vedic_dharma/services/mantra_service.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';
import 'package:vedic_dharma/models/mantra_group.dart';
import 'package:vedic_dharma/services/mantra_group_service.dart';

class ManageMantrasScreen extends StatefulWidget {
  const ManageMantrasScreen({super.key});

  @override
  State<ManageMantrasScreen> createState() => _ManageMantrasScreenState();
}

class _ManageMantrasScreenState extends State<ManageMantrasScreen> {
  bool showingGroups = false;

  // Builds one mantra group row in the Groups tab.
  Widget buildMantraGroupTile(BuildContext context, MantraGroup group) {
    return Card(
      elevation: 0,
      child: ListTile(
        leading: const Icon(Icons.folder_rounded),
        title: Text(group.title),
        subtitle: Text('${group.category} • ${group.mantraIds.length} mantras'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              onPressed: () {
                showMantraGroupForm(context, group: group);
              },
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              onPressed: () {
                confirmDeleteGroup(context, group);
              },
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    int maxLines = 1,
    bool isRequired = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: controller,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          border: const OutlineInputBorder(),
        ),
        validator: (String? value) {
          if (isRequired && (value == null || value.trim().isEmpty)) {
            return 'Please enter $label';
          }
          return null;
        },
      ),
    );
  }

  // Finds the full Mantra object for an id stored inside a group.
  Mantra? findMantraById(List<Mantra> mantras, String mantraId) {
    for (final Mantra mantra in mantras) {
      if (mantra.id == mantraId) {
        return mantra;
      }
    }

    return null;
  }

  // Lets an admin choose existing mantras by visible name, search them, and
  // preserve the chosen order. The group only stores the selected ids.
  Future<List<String>?> showMantraPicker(
    BuildContext context, {
    required List<Mantra> availableMantras,
    required List<String> initialMantraIds,
  }) async {
    final List<String> selectedMantraIds = List<String>.from(initialMantraIds);
    String searchText = '';

    return showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (pickerContext) {
        return StatefulBuilder(
          builder: (pickerContext, setPickerState) {
            final String query = searchText.trim().toLowerCase();
            final List<Mantra> visibleMantras = availableMantras.where((
              mantra,
            ) {
              return query.isEmpty ||
                  mantra.displayTitle.toLowerCase().contains(query) ||
                  mantra.sanskritText.toLowerCase().contains(query) ||
                  mantra.romanTransliteration.toLowerCase().contains(query) ||
                  mantra.category.toLowerCase().contains(query);
            }).toList();

            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(pickerContext).size.height * 0.72,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Choose Existing Mantras',
                        style: AppTextStyles.sectionTitle,
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        onChanged: (String value) {
                          setPickerState(() {
                            searchText = value;
                          });
                        },
                        decoration: const InputDecoration(
                          hintText:
                              'Search title, Sanskrit, Roman text, or category',
                          prefixIcon: Icon(Icons.search_rounded),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: visibleMantras.isEmpty
                            ? const Center(
                                child: Text(
                                  'No saved mantras match this search',
                                ),
                              )
                            : ListView.separated(
                                itemCount: visibleMantras.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 4),
                                itemBuilder: (context, index) {
                                  final Mantra mantra = visibleMantras[index];
                                  final bool isSelected = selectedMantraIds
                                      .contains(mantra.id);

                                  return CheckboxListTile(
                                    value: isSelected,
                                    title: Text(mantra.displayTitle),
                                    subtitle: Text(
                                      mantra.category.trim().isEmpty
                                          ? mantra.id
                                          : mantra.category,
                                    ),
                                    secondary: const Icon(
                                      Icons.self_improvement_rounded,
                                    ),
                                    onChanged: (bool? value) {
                                      setPickerState(() {
                                        if (value == true) {
                                          if (!selectedMantraIds.contains(
                                            mantra.id,
                                          )) {
                                            selectedMantraIds.add(mantra.id);
                                          }
                                        } else {
                                          selectedMantraIds.remove(mantra.id);
                                        }
                                      });
                                    },
                                  );
                                },
                              ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.pop(pickerContext, selectedMantraIds);
                        },
                        icon: const Icon(Icons.check_rounded),
                        label: Text('Use ${selectedMantraIds.length} Mantras'),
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
  }

  Future<void> showMantraForm(BuildContext context, {Mantra? mantra}) async {
    final formKey = GlobalKey<FormState>();

    final titleController = TextEditingController(text: mantra?.title ?? '');
    final sanskritController = TextEditingController(
      text: mantra?.sanskritText ?? '',
    );
    final romanController = TextEditingController(
      text: mantra?.romanTransliteration ?? '',
    );
    final hindiController = TextEditingController(
      text: mantra?.hindiTranslation ?? '',
    );
    final englishController = TextEditingController(
      text: mantra?.englishTranslation ?? '',
    );
    final explanationController = TextEditingController(
      text: mantra?.explanation ?? '',
    );
    final practiceInstructionController = TextEditingController(
      text: mantra?.practiceInstruction ?? '',
    );
    final categoryController = TextEditingController(
      text: mantra?.category ?? '',
    );
    final sourceController = TextEditingController(text: mantra?.source ?? '');

    bool isFeatured = mantra?.isFeatured ?? false;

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
                        mantra == null ? 'CREATE MANTRA' : 'EDIT MANTRA',
                        style: AppTextStyles.sectionTitle,
                      ),

                      const SizedBox(height: 16),

                      buildTextField(
                        controller: titleController,
                        label: 'Title',
                        hint: 'Gayatri Mantra',
                      ),

                      buildTextField(
                        controller: sanskritController,
                        label: 'Sanskrit Text',
                        hint: 'ॐ भूर्भुवः स्वः...',
                        maxLines: 3,
                      ),

                      buildTextField(
                        controller: romanController,
                        label: 'Roman Transliteration',
                        hint: 'Om bhur bhuva swaha...',
                        maxLines: 3,
                      ),

                      buildTextField(
                        controller: hindiController,
                        label: 'Hindi Translation',
                        hint: 'Hindi meaning',
                        maxLines: 3,
                      ),

                      buildTextField(
                        controller: englishController,
                        label: 'English Translation',
                        hint: 'We meditate on the divine light...',
                        maxLines: 3,
                      ),

                      buildTextField(
                        controller: explanationController,
                        label: 'Explanation',
                        hint: 'Short explanation for learners',
                        maxLines: 3,
                      ),

                      buildTextField(
                        controller: practiceInstructionController,
                        label: 'Practice Instruction',
                        hint: 'Sipping of water three times',
                        maxLines: 2,
                      ),

                      buildTextField(
                        controller: categoryController,
                        label: 'Category',
                        hint: 'Daily',
                      ),

                      buildTextField(
                        controller: sourceController,
                        label: 'Source',
                        hint: 'Rigveda',
                      ),

                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Featured Daily Mantra'),
                        value: isFeatured,
                        onChanged: (bool value) {
                          setModalState(() {
                            isFeatured = value;
                          });
                        },
                      ),

                      const SizedBox(height: 16),

                      FilledButton(
                        onPressed: () async {
                          final bool isValid = formKey.currentState!.validate();

                          if (!isValid) {
                            return;
                          }

                          final String title = titleController.text.trim();

                          // The record can be untitled, so Firestore creates a
                          // safe document id instead of deriving one from title.
                          final String id =
                              mantra?.id ?? MantraService.createMantraId();

                          final Mantra updatedMantra = Mantra(
                            id: id,
                            title: title,
                            sanskritText: sanskritController.text.trim(),
                            romanTransliteration: romanController.text.trim(),
                            hindiTranslation: hindiController.text.trim(),
                            englishTranslation: englishController.text.trim(),
                            explanation: explanationController.text.trim(),
                            practiceInstruction: practiceInstructionController
                                .text
                                .trim(),
                            category: categoryController.text.trim(),
                            source: sourceController.text.trim(),
                            audioUrl: mantra?.audioUrl,
                            durationSeconds: mantra?.durationSeconds ?? 0,
                            tags: mantra?.tags ?? const [],
                            isFeatured: isFeatured,
                          );

                          await MantraService.saveMantra(updatedMantra);

                          if (!context.mounted) return;

                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                mantra == null
                                    ? 'Mantra created'
                                    : 'Mantra updated',
                              ),
                            ),
                          );

                          await Future<void>.delayed(
                            const Duration(milliseconds: 100),
                          );

                          if (!sheetContext.mounted) return;

                          Navigator.pop(sheetContext);
                        },
                        child: Text(
                          mantra == null ? 'Create Mantra' : 'Save Changes',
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
    sanskritController.dispose();
    romanController.dispose();
    hindiController.dispose();
    englishController.dispose();
    explanationController.dispose();
    practiceInstructionController.dispose();
    categoryController.dispose();
    sourceController.dispose();
  }

  // Opens a bottom sheet for creating or editing a mantra group.
  // A mantra group is like a named folder: "Swasti Vachan" can contain many mantra ids.
  Future<void> showMantraGroupForm(
    BuildContext context, {
    MantraGroup? group,
  }) async {
    final formKey = GlobalKey<FormState>();

    final titleController = TextEditingController(text: group?.title ?? '');
    final descriptionController = TextEditingController(
      text: group?.description ?? '',
    );
    final categoryController = TextEditingController(
      text: group?.category ?? '',
    );

    final List<Mantra> availableMantras =
        await MantraService.watchMantras().first;

    if (!context.mounted) {
      titleController.dispose();
      descriptionController.dispose();
      categoryController.dispose();
      return;
    }

    // The saved order is important because Guided Mode will play it in order.
    final Set<String> availableMantraIds = availableMantras
        .map((Mantra mantra) => mantra.id)
        .toSet();
    final List<String> selectedMantraIds = <String>[];
    for (final String mantraId in group?.mantraIds ?? const <String>[]) {
      if (availableMantraIds.contains(mantraId) &&
          !selectedMantraIds.contains(mantraId)) {
        selectedMantraIds.add(mantraId);
      }
    }

    bool isFeatured = group?.isFeatured ?? false;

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
                        group == null ? 'CREATE GROUP' : 'EDIT GROUP',
                        style: AppTextStyles.sectionTitle,
                      ),

                      const SizedBox(height: 16),

                      buildTextField(
                        controller: titleController,
                        label: 'Title',
                        hint: 'Swasti Vachan',
                        isRequired: true,
                      ),

                      buildTextField(
                        controller: descriptionController,
                        label: 'Description',
                        hint: 'A group of mantras recited together',
                        maxLines: 3,
                      ),

                      buildTextField(
                        controller: categoryController,
                        label: 'Category',
                        hint: 'Hawan, Daily, Ceremony',
                      ),

                      OutlinedButton.icon(
                        onPressed: () async {
                          final List<String>? selectedIds =
                              await showMantraPicker(
                                sheetContext,
                                availableMantras: availableMantras,
                                initialMantraIds: selectedMantraIds,
                              );

                          if (selectedIds == null) return;

                          setModalState(() {
                            selectedMantraIds
                              ..clear()
                              ..addAll(selectedIds);
                          });
                        },
                        icon: const Icon(Icons.playlist_add_rounded),
                        label: Text(
                          selectedMantraIds.isEmpty
                              ? 'Choose Existing Mantras'
                              : 'Choose Mantras (${selectedMantraIds.length})',
                        ),
                      ),

                      const SizedBox(height: 12),

                      if (selectedMantraIds.isEmpty)
                        const Text(
                          'Choose the already-saved mantras that belong to this group.',
                        )
                      else
                        Column(
                          children: List<Widget>.generate(
                            selectedMantraIds.length,
                            (int index) {
                              final String mantraId = selectedMantraIds[index];
                              final Mantra? selectedMantra = findMantraById(
                                availableMantras,
                                mantraId,
                              );

                              return Card(
                                elevation: 0,
                                child: ListTile(
                                  leading: CircleAvatar(
                                    child: Text('${index + 1}'),
                                  ),
                                  title: Text(
                                    selectedMantra?.displayTitle ?? mantraId,
                                  ),
                                  subtitle: Text(
                                    selectedMantra?.category
                                                .trim()
                                                .isNotEmpty ==
                                            true
                                        ? selectedMantra!.category
                                        : 'Saved mantra',
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        onPressed: index == 0
                                            ? null
                                            : () {
                                                setModalState(() {
                                                  final String movedId =
                                                      selectedMantraIds
                                                          .removeAt(index);
                                                  selectedMantraIds.insert(
                                                    index - 1,
                                                    movedId,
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
                                            index ==
                                                selectedMantraIds.length - 1
                                            ? null
                                            : () {
                                                setModalState(() {
                                                  final String movedId =
                                                      selectedMantraIds
                                                          .removeAt(index);
                                                  selectedMantraIds.insert(
                                                    index + 1,
                                                    movedId,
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
                                            selectedMantraIds.removeAt(index);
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
                            },
                          ),
                        ),

                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Featured Group'),
                        value: isFeatured,
                        onChanged: (bool value) {
                          setModalState(() {
                            isFeatured = value;
                          });
                        },
                      ),

                      const SizedBox(height: 16),

                      FilledButton(
                        onPressed: () async {
                          final bool isValid = formKey.currentState!.validate();

                          if (!isValid) {
                            return;
                          }

                          if (selectedMantraIds.isEmpty) {
                            ScaffoldMessenger.of(sheetContext).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Choose at least one existing mantra for this group',
                                ),
                              ),
                            );
                            return;
                          }

                          final String title = titleController.text.trim();

                          final String id =
                              group?.id ??
                              MantraGroupService.createMantraGroupId();

                          final MantraGroup updatedGroup = MantraGroup(
                            id: id,
                            title: title,
                            description: descriptionController.text.trim(),
                            category: categoryController.text.trim(),
                            mantraIds: List<String>.from(selectedMantraIds),
                            isFeatured: isFeatured,
                          );

                          await MantraGroupService.saveMantraGroup(
                            updatedGroup,
                          );

                          if (!context.mounted) return;

                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                group == null
                                    ? 'Mantra group created'
                                    : 'Mantra group updated',
                              ),
                            ),
                          );

                          if (!sheetContext.mounted) return;

                          Navigator.pop(sheetContext);
                        },
                        child: Text(
                          group == null ? 'Create Group' : 'Save Changes',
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

  Future<void> confirmDelete(BuildContext context, Mantra mantra) async {
    final bool? shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Delete Mantra?'),
          content: Text(
            'Are you sure you want to delete "${mantra.displayTitle}"?',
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

    await MantraService.deleteMantra(mantra.id);

    if (!context.mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Mantra deleted')));
  }

  // Confirms before deleting a mantra group from Firestore.
  Future<void> confirmDeleteGroup(
    BuildContext context,
    MantraGroup group,
  ) async {
    final bool? shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Delete Group?'),
          content: Text('Are you sure you want to delete "${group.title}"?'),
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

    await MantraGroupService.deleteMantraGroup(group.id);

    if (!context.mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Mantra group deleted')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Mantras')),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          if (showingGroups) {
            showMantraGroupForm(context);
          } else {
            showMantraForm(context);
          }
        },
        icon: const Icon(Icons.add_rounded),
        label: Text(showingGroups ? 'Create Group' : 'Create Mantra'),
      ),

      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('MANAGE MANTRAS', style: AppTextStyles.sectionTitle),

              const SizedBox(height: 16),

              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment<bool>(
                    value: false,
                    label: Text('Mantras'),
                    icon: Icon(Icons.menu_book_rounded),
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

              const SizedBox(height: 16),

              Expanded(
                child: showingGroups
                    // If the admin selected the Groups tab, load mantra groups from Firestore.
                    ? StreamBuilder<List<MantraGroup>>(
                        stream: MantraGroupService.watchMantraGroups(),
                        builder: (context, snapshot) {
                          // While Firebase is still loading, show a spinner.
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }

                          // If Firebase fails, show a readable error message.
                          if (snapshot.hasError) {
                            return const Center(
                              child: Text('Unable to load mantra groups'),
                            );
                          }

                          // snapshot.data contains the list Firebase gave us.
                          // If it is null, use an empty list instead.
                          final List<MantraGroup> groups = snapshot.data ?? [];

                          // If there are no groups yet, tell the admin clearly.
                          if (groups.isEmpty) {
                            return const Center(
                              child: Text('No mantra groups found'),
                            );
                          }

                          // Builds a scrollable list of all mantra groups.
                          return ListView.separated(
                            itemCount: groups.length,
                            separatorBuilder: (context, index) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final MantraGroup group = groups[index];
                              return buildMantraGroupTile(context, group);
                            },
                          );
                        },
                      )
                    // If the admin selected the Mantras tab, load normal mantras from Firestore.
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

                          if (mantras.isEmpty) {
                            return const Center(
                              child: Text('No mantras found'),
                            );
                          }

                          return ListView.separated(
                            itemCount: mantras.length,
                            separatorBuilder: (context, index) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final Mantra mantra = mantras[index];

                              return Card(
                                elevation: 0,
                                child: ListTile(
                                  leading: const Icon(Icons.menu_book_rounded),
                                  title: Text(mantra.displayTitle),
                                  subtitle: Text(mantra.category),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        onPressed: () {
                                          showMantraForm(
                                            context,
                                            mantra: mantra,
                                          );
                                        },
                                        icon: const Icon(Icons.edit_outlined),
                                      ),
                                      IconButton(
                                        onPressed: () {
                                          confirmDelete(context, mantra);
                                        },
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                        ),
                                      ),
                                    ],
                                  ),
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
