import 'package:flutter/material.dart';
import 'package:vedic_dharma/models/bhajan.dart';
import 'package:vedic_dharma/models/mantra.dart';
import 'package:vedic_dharma/models/mantra_group.dart';
import 'package:vedic_dharma/models/prayer_set.dart';
import 'package:vedic_dharma/services/bhajan_service.dart';
import 'package:vedic_dharma/services/mantra_group_service.dart';
import 'package:vedic_dharma/services/mantra_service.dart';
import 'package:vedic_dharma/services/prayer_item_resolver.dart';
import 'package:vedic_dharma/services/prayer_set_service.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';

// Lets an admin build an ordered prayer sequence from existing content.
class ManagePrayerSetsScreen extends StatelessWidget {
  const ManagePrayerSetsScreen({super.key});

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

  // Reusable searchable sheet for picking one already-saved object by name.
  Future<T?> showSingleItemPicker<T>({
    required BuildContext context,
    required String heading,
    required List<T> items,
    required IconData icon,
    required String Function(T item) titleFor,
    required String Function(T item) subtitleFor,
  }) async {
    String searchText = '';

    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (pickerContext) {
        return StatefulBuilder(
          builder: (pickerContext, setPickerState) {
            final String query = searchText.trim().toLowerCase();
            final List<T> visibleItems = items.where((T item) {
              final String searchable = '${titleFor(item)} ${subtitleFor(item)}'
                  .toLowerCase();
              return query.isEmpty || searchable.contains(query);
            }).toList();

            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(pickerContext).size.height * 0.72,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(heading, style: AppTextStyles.sectionTitle),
                      const SizedBox(height: 12),
                      TextField(
                        onChanged: (String value) {
                          setPickerState(() {
                            searchText = value;
                          });
                        },
                        decoration: const InputDecoration(
                          hintText: 'Search saved content',
                          prefixIcon: Icon(Icons.search_rounded),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: visibleItems.isEmpty
                            ? const Center(
                                child: Text(
                                  'No saved content matches this search',
                                ),
                              )
                            : ListView.separated(
                                itemCount: visibleItems.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 4),
                                itemBuilder: (context, index) {
                                  final T item = visibleItems[index];
                                  final String subtitle = subtitleFor(item);

                                  return ListTile(
                                    leading: Icon(icon),
                                    title: Text(titleFor(item)),
                                    subtitle: subtitle.isEmpty
                                        ? null
                                        : Text(subtitle),
                                    trailing: const Icon(
                                      Icons.chevron_right_rounded,
                                    ),
                                    onTap: () {
                                      Navigator.pop(pickerContext, item);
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
      },
    );
  }

  Mantra? findMantra(List<Mantra> mantras, String id) {
    for (final Mantra mantra in mantras) {
      if (mantra.id == id) return mantra;
    }
    return null;
  }

  Bhajan? findBhajan(List<Bhajan> bhajans, String id) {
    for (final Bhajan bhajan in bhajans) {
      if (bhajan.id == id) return bhajan;
    }
    return null;
  }

  MantraGroup? findMantraGroup(List<MantraGroup> groups, String id) {
    for (final MantraGroup group in groups) {
      if (group.id == id) return group;
    }
    return null;
  }

  String titleForPrayerItem(
    PrayerSetItem item, {
    required List<Mantra> mantras,
    required List<Bhajan> bhajans,
    required List<MantraGroup> groups,
  }) {
    if (item.type == PrayerItemResolver.mantraType) {
      return findMantra(mantras, item.id)?.displayTitle ?? item.id;
    }

    if (item.type == PrayerItemResolver.bhajanType) {
      return findBhajan(bhajans, item.id)?.title ?? item.id;
    }

    if (item.type == PrayerItemResolver.mantraGroupType) {
      return findMantraGroup(groups, item.id)?.title ?? item.id;
    }

    return 'Instruction';
  }

  IconData iconForPrayerItem(String type) {
    switch (type) {
      case PrayerItemResolver.mantraType:
        return Icons.self_improvement_rounded;
      case PrayerItemResolver.bhajanType:
        return Icons.music_note_rounded;
      case PrayerItemResolver.mantraGroupType:
        return Icons.folder_copy_rounded;
      default:
        return Icons.info_outline_rounded;
    }
  }

  Future<String?> showItemGuidanceEditor(
    BuildContext context,
    PrayerSetItem item,
  ) async {
    final TextEditingController controller = TextEditingController(
      text: item.instruction,
    );
    final bool isInstruction = item.type == PrayerItemResolver.instructionType;

    final String? result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(isInstruction ? 'Edit Instruction' : 'Step Guidance'),
          content: TextField(
            controller: controller,
            minLines: 2,
            maxLines: 5,
            decoration: InputDecoration(
              labelText: isInstruction
                  ? 'Instruction text'
                  : 'Optional guidance before this step',
              border: const OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext, controller.text.trim());
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );

    controller.dispose();
    return result;
  }

  Future<void> showPrayerSetForm(
    BuildContext context, {
    PrayerSet? prayerSet,
  }) async {
    final GlobalKey<FormState> formKey = GlobalKey<FormState>();
    final TextEditingController titleController = TextEditingController(
      text: prayerSet?.title ?? '',
    );
    final TextEditingController descriptionController = TextEditingController(
      text: prayerSet?.description ?? '',
    );
    final TextEditingController categoryController = TextEditingController(
      text: prayerSet?.category ?? '',
    );
    final List<PrayerSetItem> selectedItems = List<PrayerSetItem>.from(
      prayerSet?.items ?? const <PrayerSetItem>[],
    );

    final List<Mantra> availableMantras =
        await MantraService.watchMantras().first;
    final List<Bhajan> availableBhajans =
        await BhajanService.watchBhajans().first;
    final List<MantraGroup> availableGroups =
        await MantraGroupService.watchMantraGroups().first;

    if (!context.mounted) {
      titleController.dispose();
      descriptionController.dispose();
      categoryController.dispose();
      return;
    }

    bool isFeatured = prayerSet?.isFeatured ?? false;
    int transitionDelaySeconds = prayerSet?.transitionDelaySeconds ?? 1;
    int textStepDurationSeconds = prayerSet?.textStepDurationSeconds ?? 20;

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
                            ? 'CREATE PRAYER SET'
                            : 'EDIT PRAYER SET',
                        style: AppTextStyles.sectionTitle,
                      ),
                      const SizedBox(height: 16),
                      buildTextField(
                        controller: titleController,
                        label: 'Title',
                        hint: 'Morning Prayer',
                        isRequired: true,
                      ),
                      buildTextField(
                        controller: descriptionController,
                        label: 'Description',
                        hint: 'Daily morning prayer sequence',
                        maxLines: 2,
                      ),
                      buildTextField(
                        controller: categoryController,
                        label: 'Category',
                        hint: 'Daily',
                      ),
                      const SizedBox(height: 4),
                      DropdownButtonFormField<int>(
                        initialValue: transitionDelaySeconds,
                        decoration: const InputDecoration(
                          labelText: 'Pause Between Recorded Steps',
                          helperText:
                              'Used by Auto Guided Mode after each recording finishes.',
                          border: OutlineInputBorder(),
                        ),
                        items: <int>[0, 1, 2, 3, 5, 10, 15, 30].map((
                          int seconds,
                        ) {
                          final String label = seconds == 0
                              ? 'No pause'
                              : '$seconds second${seconds == 1 ? '' : 's'}';
                          return DropdownMenuItem<int>(
                            value: seconds,
                            child: Text(label),
                          );
                        }).toList(),
                        onChanged: (int? value) {
                          if (value == null) return;
                          setModalState(() {
                            transitionDelaySeconds = value;
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        initialValue: textStepDurationSeconds,
                        decoration: const InputDecoration(
                          labelText: 'Text-Only Step Reading Time',
                          helperText:
                              'Used when Auto Guided Mode reaches a step without audio.',
                          border: OutlineInputBorder(),
                        ),
                        items: <int>[5, 10, 15, 20, 30, 45, 60, 90, 120].map((
                          int seconds,
                        ) {
                          return DropdownMenuItem<int>(
                            value: seconds,
                            child: Text('$seconds seconds'),
                          );
                        }).toList(),
                        onChanged: (int? value) {
                          if (value == null) return;
                          setModalState(() {
                            textStepDurationSeconds = value;
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      Text('Prayer Items', style: AppTextStyles.smallTitle),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () async {
                              final Mantra? mantra =
                                  await showSingleItemPicker<Mantra>(
                                    context: sheetContext,
                                    heading: 'Choose a Mantra',
                                    items: availableMantras,
                                    icon: Icons.self_improvement_rounded,
                                    titleFor: (Mantra item) =>
                                        item.displayTitle,
                                    subtitleFor: (Mantra item) => item.category,
                                  );
                              if (mantra == null) return;
                              setModalState(() {
                                selectedItems.add(
                                  PrayerSetItem(
                                    type: PrayerItemResolver.mantraType,
                                    id: mantra.id,
                                    instruction: '',
                                  ),
                                );
                              });
                            },
                            icon: const Icon(Icons.self_improvement_rounded),
                            label: const Text('Mantra'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () async {
                              final Bhajan? bhajan =
                                  await showSingleItemPicker<Bhajan>(
                                    context: sheetContext,
                                    heading: 'Choose a Bhajan',
                                    items: availableBhajans,
                                    icon: Icons.music_note_rounded,
                                    titleFor: (Bhajan item) => item.title,
                                    subtitleFor: (Bhajan item) => item.category,
                                  );
                              if (bhajan == null) return;
                              setModalState(() {
                                selectedItems.add(
                                  PrayerSetItem(
                                    type: PrayerItemResolver.bhajanType,
                                    id: bhajan.id,
                                    instruction: '',
                                  ),
                                );
                              });
                            },
                            icon: const Icon(Icons.music_note_rounded),
                            label: const Text('Bhajan'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () async {
                              final MantraGroup?
                              group = await showSingleItemPicker<MantraGroup>(
                                context: sheetContext,
                                heading: 'Choose a Mantra Group',
                                items: availableGroups,
                                icon: Icons.folder_copy_rounded,
                                titleFor: (MantraGroup item) => item.title,
                                subtitleFor: (MantraGroup item) =>
                                    '${item.mantraIds.length} saved mantras',
                              );
                              if (group == null) return;
                              setModalState(() {
                                selectedItems.add(
                                  PrayerSetItem(
                                    type: PrayerItemResolver.mantraGroupType,
                                    id: group.id,
                                    instruction: '',
                                  ),
                                );
                              });
                            },
                            icon: const Icon(Icons.folder_copy_rounded),
                            label: const Text('Group'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () {
                              setModalState(() {
                                selectedItems.add(
                                  const PrayerSetItem(
                                    type: PrayerItemResolver.instructionType,
                                    id: '',
                                    instruction: 'New instruction',
                                  ),
                                );
                              });
                            },
                            icon: const Icon(Icons.info_outline_rounded),
                            label: const Text('Instruction'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (selectedItems.isEmpty)
                        const Card(
                          elevation: 0,
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: Text(
                              'Add the first item to this prayer set.',
                            ),
                          ),
                        )
                      else
                        Column(
                          children: List<Widget>.generate(
                            selectedItems.length,
                            (int index) {
                              final PrayerSetItem item = selectedItems[index];
                              final String title = titleForPrayerItem(
                                item,
                                mantras: availableMantras,
                                bhajans: availableBhajans,
                                groups: availableGroups,
                              );
                              final String kind =
                                  item.type ==
                                      PrayerItemResolver.mantraGroupType
                                  ? 'GROUP'
                                  : item.type.toUpperCase();

                              return Card(
                                elevation: 0,
                                child: ListTile(
                                  leading: Icon(iconForPrayerItem(item.type)),
                                  title: Text('${index + 1}. $title'),
                                  subtitle: Text(
                                    item.instruction.isEmpty
                                        ? kind
                                        : '$kind\n${item.instruction}',
                                  ),
                                  onTap: () async {
                                    final String? updatedInstruction =
                                        await showItemGuidanceEditor(
                                          sheetContext,
                                          item,
                                        );
                                    if (updatedInstruction == null) return;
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
                                                  final PrayerSetItem moved =
                                                      selectedItems.removeAt(
                                                        index,
                                                      );
                                                  selectedItems.insert(
                                                    index - 1,
                                                    moved,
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
                                                  final PrayerSetItem moved =
                                                      selectedItems.removeAt(
                                                        index,
                                                      );
                                                  selectedItems.insert(
                                                    index + 1,
                                                    moved,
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
                            },
                          ),
                        ),
                      const SizedBox(height: 16),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Featured'),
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
                          if (!formKey.currentState!.validate()) return;

                          final PrayerSet updatedPrayerSet = PrayerSet(
                            id:
                                prayerSet?.id ??
                                PrayerSetService.createPrayerSetId(),
                            title: titleController.text.trim(),
                            description: descriptionController.text.trim(),
                            category: categoryController.text.trim(),
                            items: List<PrayerSetItem>.from(selectedItems),
                            isFeatured: isFeatured,
                            transitionDelaySeconds: transitionDelaySeconds,
                            textStepDurationSeconds: textStepDurationSeconds,
                          );

                          await PrayerSetService.savePrayerSet(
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

  Future<void> confirmDelete(BuildContext context, PrayerSet prayerSet) async {
    final bool? shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete Prayer Set?'),
          content: Text(
            'Are you sure you want to delete "${prayerSet.title}"?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (shouldDelete != true) return;

    await PrayerSetService.deletePrayerSet(prayerSet.id);
    if (!context.mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Prayer set deleted')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Prayer Sets')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showPrayerSetForm(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Create'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('MANAGE PRAYER SETS', style: AppTextStyles.sectionTitle),
              const SizedBox(height: 16),
              Expanded(
                child: StreamBuilder<List<PrayerSet>>(
                  stream: PrayerSetService.watchPrayerSets(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return const Center(
                        child: Text('Unable to load prayer sets'),
                      );
                    }

                    final List<PrayerSet> prayerSets =
                        snapshot.data ?? const <PrayerSet>[];
                    if (prayerSets.isEmpty) {
                      return const Center(child: Text('No prayer sets found'));
                    }

                    return ListView.separated(
                      itemCount: prayerSets.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final PrayerSet prayerSet = prayerSets[index];
                        final String subtitle =
                            prayerSet.category.trim().isEmpty
                            ? '${prayerSet.items.length} items'
                            : '${prayerSet.category} • ${prayerSet.items.length} items';

                        return Card(
                          elevation: 0,
                          child: ListTile(
                            leading: const Icon(Icons.auto_stories_rounded),
                            title: Text(prayerSet.title),
                            subtitle: Text(subtitle),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  onPressed: () {
                                    showPrayerSetForm(
                                      context,
                                      prayerSet: prayerSet,
                                    );
                                  },
                                  icon: const Icon(Icons.edit_outlined),
                                  tooltip: 'Edit',
                                ),
                                IconButton(
                                  onPressed: () {
                                    confirmDelete(context, prayerSet);
                                  },
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                  ),
                                  tooltip: 'Delete',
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
