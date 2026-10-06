import 'package:flutter/material.dart';
import 'package:vedic_dharma/models/festival.dart';
import 'package:vedic_dharma/services/festival_service.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';

class ManageFestivalsScreen extends StatelessWidget {
  const ManageFestivalsScreen({super.key});

  // Small helper so all text fields on this screen look and validate the same way.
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

  // Turns a DateTime into simple readable text for the admin list and form.
  String formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }

  // Creates a safe Firestore id from title and date.
  String createFestivalId(String title, DateTime date) {
    final String cleanTitle = title
        .toLowerCase()
        .replaceAll(' ', '_')
        .replaceAll(RegExp(r'[^a-z0-9_]'), '');

    return '${date.year}_${date.month}_${date.day}_$cleanTitle';
  }

  // Opens the create/edit form from the bottom of the screen.
  Future<void> showFestivalForm(
    BuildContext context, {
    Festival? festival,
  }) async {
    final formKey = GlobalKey<FormState>();

    final titleController = TextEditingController(text: festival?.title ?? '');
    final descriptionController = TextEditingController(
      text: festival?.description ?? '',
    );
    final preparationController = TextEditingController(
      text: festival?.preparationNotes ?? '',
    );
    final categoryController = TextEditingController(
      text: festival?.category ?? 'festival',
    );

    DateTime selectedDate = festival?.date ?? DateTime.now();
    bool isFeatured = festival?.isFeatured ?? false;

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
                        festival == null ? 'CREATE FESTIVAL' : 'EDIT FESTIVAL',
                        style: AppTextStyles.sectionTitle,
                      ),

                      const SizedBox(height: 16),

                      buildTextField(
                        controller: titleController,
                        label: 'Title',
                        hint: 'Guru Purnima',
                        isRequired: true,
                      ),

                      buildTextField(
                        controller: descriptionController,
                        label: 'Description',
                        hint: 'Explain what this festival is about',
                        maxLines: 3,
                      ),

                      buildTextField(
                        controller: preparationController,
                        label: 'Preparation Notes',
                        hint: 'What should the user prepare or remember?',
                        maxLines: 3,
                      ),

                      buildTextField(
                        controller: categoryController,
                        label: 'Category',
                        hint: 'Festival, Vrat, Reminder, Arya Samaj',
                      ),

                      OutlinedButton.icon(
                        onPressed: () async {
                          final DateTime? pickedDate = await showDatePicker(
                            context: sheetContext,
                            initialDate: selectedDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2100),
                          );

                          if (pickedDate == null) {
                            return;
                          }

                          setModalState(() {
                            selectedDate = pickedDate;
                          });
                        },
                        icon: const Icon(Icons.calendar_month_rounded),
                        label: Text('Date: ${formatDate(selectedDate)}'),
                      ),

                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Featured Festival'),
                        value: isFeatured,
                        onChanged: (bool value) {
                          setModalState(() {
                            isFeatured = value;
                          });
                        },
                      ),

                      const SizedBox(height: 16),

                      FilledButton.icon(
                        onPressed: () async {
                          final bool isValid = formKey.currentState!.validate();

                          if (!isValid) {
                            return;
                          }

                          final String title = titleController.text.trim();

                          final String id =
                              festival?.id ??
                              createFestivalId(title, selectedDate);

                          final Festival updatedFestival = Festival(
                            id: id,
                            title: title,
                            description: descriptionController.text.trim(),
                            preparationNotes: preparationController.text.trim(),
                            date: selectedDate,
                            category: categoryController.text.trim(),
                            isFeatured: isFeatured,
                          );

                          await FestivalService.saveFestival(updatedFestival);

                          final String message = festival == null
                              ? 'Festival created'
                              : 'Festival updated';

                          if (!sheetContext.mounted) return;

                          Navigator.pop(sheetContext);

                          if (!context.mounted) return;

                          ScaffoldMessenger.of(
                            context,
                          ).showSnackBar(SnackBar(content: Text(message)));

                          Navigator.pop(sheetContext);
                        },
                        icon: const Icon(Icons.save_rounded),
                        label: Text(
                          festival == null ? 'Create Festival' : 'Save Changes',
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
    preparationController.dispose();
    categoryController.dispose();
  }

  // Asks before deleting so admins do not remove a festival by accident.
  Future<void> confirmDelete(BuildContext context, Festival festival) async {
    final bool? shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Delete Festival?'),
          content: Text('Are you sure you want to delete "${festival.title}"?'),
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

    await FestivalService.deleteFestival(festival.id);

    if (!context.mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Festival deleted')));
  }

  // Builds one row/card in the admin festival list.
  Widget buildFestivalTile(BuildContext context, Festival festival) {
    return Card(
      elevation: 0,
      child: ListTile(
        leading: const Icon(Icons.event_rounded),
        title: Text(festival.title),
        subtitle: Text('${formatDate(festival.date)} • ${festival.category}'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              onPressed: () {
                showFestivalForm(context, festival: festival);
              },
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              onPressed: () {
                confirmDelete(context, festival);
              },
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Festivals')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          showFestivalForm(context);
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Festival'),
      ),
      body: SafeArea(
        child: StreamBuilder<List<Festival>>(
          stream: FestivalService.watchFestivals(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (snapshot.hasError) {
              return const Center(child: Text('Unable to load festivals'));
            }

            final List<Festival> festivals = snapshot.data ?? [];

            if (festivals.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.event_busy_rounded, size: 48),
                      const SizedBox(height: 16),
                      const Text(
                        'No festivals yet',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Add festival dates so the calendar can show real Firebase data.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: () {
                          showFestivalForm(context);
                        },
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Add First Festival'),
                      ),
                    ],
                  ),
                ),
              );
            }

            return ListView.separated(
              padding: const EdgeInsets.all(24),
              itemCount: festivals.length + 2,
              separatorBuilder: (context, index) {
                return const SizedBox(height: 12);
              },
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Text(
                    'MANAGE FESTIVALS',
                    style: AppTextStyles.sectionTitle,
                  );
                }

                if (index == 1) {
                  return const Text(
                    'Create, edit, and delete festival calendar dates.',
                  );
                }

                final Festival festival = festivals[index - 2];

                return buildFestivalTile(context, festival);
              },
            );
          },
        ),
      ),
    );
  }
}
