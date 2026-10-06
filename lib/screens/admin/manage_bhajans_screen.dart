import 'package:flutter/material.dart';
import 'package:vedic_dharma/models/bhajan.dart';
import 'package:vedic_dharma/services/bhajan_service.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';

class ManageBhajansScreen extends StatelessWidget {
  const ManageBhajansScreen({super.key});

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

  Future<void> showBhajanForm(BuildContext context, {Bhajan? bhajan}) async {
    final formKey = GlobalKey<FormState>();

    final titleController = TextEditingController(text: bhajan?.title ?? '');
    final lyricsController = TextEditingController(text: bhajan?.lyrics ?? '');
    final romanController = TextEditingController(
      text: bhajan?.romanTransliteration ?? '',
    );
    final hindiController = TextEditingController(
      text: bhajan?.hindiMeaning ?? '',
    );
    final meaningController = TextEditingController(
      text: bhajan?.meaning ?? '',
    );
    final categoryController = TextEditingController(
      text: bhajan?.category ?? '',
    );
    final sourceController = TextEditingController(text: bhajan?.source ?? '');

    bool isFeatured = bhajan?.isFeatured ?? false;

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
                        bhajan == null ? 'CREATE BHAJAN' : 'EDIT BHAJAN',
                        style: AppTextStyles.sectionTitle,
                      ),

                      const SizedBox(height: 16),

                      buildTextField(
                        controller: titleController,
                        label: 'Title',
                        hint: 'Vande Mataram',
                      ),

                      buildTextField(
                        controller: lyricsController,
                        label: 'Lyrics',
                        hint: 'Write bhajan lyrics here',
                        maxLines: 5,
                      ),

                      buildTextField(
                        controller: romanController,
                        label: 'Roman Transliteration',
                        hint: 'Write bhajan in Roman letters',
                        maxLines: 4,
                      ),

                      buildTextField(
                        controller: hindiController,
                        label: 'Hindi Meaning',
                        hint: 'Write Hindi meaning here',
                        maxLines: 3,
                      ),

                      buildTextField(
                        controller: meaningController,
                        label: 'Meaning',
                        hint: 'Write meaning here',
                        maxLines: 3,
                      ),

                      buildTextField(
                        controller: categoryController,
                        label: 'Category',
                        hint: 'Morning Bhajan',
                      ),

                      buildTextField(
                        controller: sourceController,
                        label: 'Source',
                        hint: 'Arya Samaj Bhajan Book',
                      ),

                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Featured Bhajan'),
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

                          final String id =
                              bhajan?.id ??
                              title
                                  .toLowerCase()
                                  .replaceAll(' ', '_')
                                  .replaceAll(RegExp(r'[^a-z0-9_]'), '');

                          final Bhajan updatedBhajan = Bhajan(
                            id: id,
                            title: title,
                            lyrics: lyricsController.text.trim(),
                            romanTransliteration: romanController.text.trim(),
                            hindiMeaning: hindiController.text.trim(),
                            meaning: meaningController.text.trim(),
                            category: categoryController.text.trim(),
                            source: sourceController.text.trim(),
                            audioUrl: bhajan?.audioUrl,
                            durationSeconds: bhajan?.durationSeconds ?? 0,
                            tags: bhajan?.tags ?? const [],
                            isFeatured: isFeatured,
                          );

                          await BhajanService.saveBhajan(updatedBhajan);

                          if (!context.mounted) return;

                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                bhajan == null
                                    ? 'Bhajan created'
                                    : 'Bhajan updated',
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
                          bhajan == null ? 'Create Bhajan' : 'Save Changes',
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
    lyricsController.dispose();
    romanController.dispose();
    hindiController.dispose();
    meaningController.dispose();
    categoryController.dispose();
    sourceController.dispose();
  }

  Future<void> confirmDelete(BuildContext context, Bhajan bhajan) async {
    final bool? shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Delete Bhajan?'),
          content: Text('Are you sure you want to delete "${bhajan.title}"?'),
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

    await BhajanService.deleteBhajan(bhajan.id);

    if (!context.mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Bhajan deleted')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Bhajans')),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          showBhajanForm(context);
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Create'),
      ),

      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('MANAGE BHAJANS', style: AppTextStyles.sectionTitle),

              const SizedBox(height: 16),

              Expanded(
                child: StreamBuilder<List<Bhajan>>(
                  stream: BhajanService.watchBhajans(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    if (snapshot.hasError) {
                      return const Center(
                        child: Text('Unable to load bhajans'),
                      );
                    }

                    final List<Bhajan> bhajans = snapshot.data ?? [];

                    if (bhajans.isEmpty) {
                      return const Center(child: Text('No bhajans found'));
                    }

                    return ListView.separated(
                      itemCount: bhajans.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final Bhajan bhajan = bhajans[index];

                        return Card(
                          elevation: 0,
                          child: ListTile(
                            leading: const Icon(Icons.music_note_rounded),
                            title: Text(bhajan.title),
                            subtitle: Text(bhajan.category),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  onPressed: () {
                                    showBhajanForm(context, bhajan: bhajan);
                                  },
                                  icon: const Icon(Icons.edit_outlined),
                                ),
                                IconButton(
                                  onPressed: () {
                                    confirmDelete(context, bhajan);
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
