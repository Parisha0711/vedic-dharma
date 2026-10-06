import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vedic_dharma/screens/admin/audio_recordings_screen.dart';
import 'package:vedic_dharma/screens/admin/bulk_upload_screen.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';

class ManageResourcesScreen extends StatelessWidget {
  const ManageResourcesScreen({super.key});

  Future<void> openPdf(BuildContext context, String pdfUrl) async {
    if (pdfUrl.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This resource does not have a PDF URL.')),
      );
      return;
    }

    try {
      final Uri uri = Uri.parse(pdfUrl);

      final bool opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!opened && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to open this PDF.')),
        );
      }
    } catch (error) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Unable to open PDF: $error')));
    }
  }

  Future<void> editResource(
    BuildContext context,
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) async {
    final Map<String, dynamic> data = document.data();

    final TextEditingController titleController = TextEditingController(
      text: data['title'] as String? ?? '',
    );

    final TextEditingController descriptionController = TextEditingController(
      text: data['description'] as String? ?? '',
    );

    final TextEditingController categoryController = TextEditingController(
      text: data['category'] as String? ?? '',
    );

    final TextEditingController sourceController = TextEditingController(
      text: data['source'] as String? ?? '',
    );

    bool isDownloadable = data['isDownloadable'] as bool? ?? true;

    bool isFeatured = data['isFeatured'] as bool? ?? false;

    final bool? shouldSave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: const Text('Edit PDF Resource'),
              content: SizedBox(
                width: 460,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: titleController,
                        decoration: const InputDecoration(
                          labelText: 'Title',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: descriptionController,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Description',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: categoryController,
                        decoration: const InputDecoration(
                          labelText: 'Category',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: sourceController,
                        decoration: const InputDecoration(
                          labelText: 'Source',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Allow offline download'),
                        value: isDownloadable,
                        onChanged: (bool value) {
                          setDialogState(() {
                            isDownloadable = value;
                          });
                        },
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Featured resource'),
                        value: isFeatured,
                        onChanged: (bool value) {
                          setDialogState(() {
                            isFeatured = value;
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext, false);
                  },
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    Navigator.pop(dialogContext, true);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    if (shouldSave != true) {
      titleController.dispose();
      descriptionController.dispose();
      categoryController.dispose();
      sourceController.dispose();
      return;
    }

    final String title = titleController.text.trim();
    final String description = descriptionController.text.trim();
    final String category = categoryController.text.trim();
    final String source = sourceController.text.trim();

    titleController.dispose();
    descriptionController.dispose();
    categoryController.dispose();
    sourceController.dispose();

    if (title.isEmpty) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Resource title cannot be empty.')),
      );
      return;
    }

    try {
      await document.reference.update({
        'title': title,
        'description': description,
        'category': category,
        'source': source,
        'isDownloadable': isDownloadable,
        'isFeatured': isFeatured,
      });

      if (!context.mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('PDF resource updated')));
    } catch (error) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to update resource: $error')),
      );
    }
  }

  Future<void> deleteResource(
    BuildContext context,
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) async {
    final Map<String, dynamic> data = document.data();
    final String title = data['title'] as String? ?? 'this resource';

    final bool? shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete PDF Resource?'),
          content: Text(
            'Delete "$title"? This removes the published resource.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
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

    try {
      final String pdfUrl = data['pdfUrl'] as String? ?? '';

      if (pdfUrl.isNotEmpty) {
        try {
          await FirebaseStorage.instance.refFromURL(pdfUrl).delete();
        } catch (_) {
          // The file may already be missing. The Firestore record
          // should still be removable by the administrator.
        }
      }

      await document.reference.delete();

      if (!context.mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('PDF resource deleted')));
    } catch (error) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to delete resource: $error')),
      );
    }
  }

  Widget buildToolCard({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 0,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Theme.of(
            context,
          ).colorScheme.primary.withValues(alpha: 0.12),
          child: Icon(icon),
        ),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Resources')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text('MANAGE RESOURCES', style: AppTextStyles.sectionTitle),
            const SizedBox(height: 8),
            const Text(
              'Manage uploaded documents, audio and bulk content imports.',
            ),
            const SizedBox(height: 20),

            buildToolCard(
              context: context,
              icon: Icons.upload_file_rounded,
              title: 'Import Center',
              subtitle: 'Upload new PDFs or analyse supported source files.',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const BulkUploadScreen(),
                  ),
                );
              },
            ),

            buildToolCard(
              context: context,
              icon: Icons.mic_rounded,
              title: 'Audio Recordings',
              subtitle:
                  'Upload and manage mantra, bhajan and instruction audio.',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const AudioRecordingsScreen(),
                  ),
                );
              },
            ),

            const SizedBox(height: 28),

            Text('PDF RESOURCES', style: AppTextStyles.smallTitle),

            const SizedBox(height: 12),

            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('pdf_resources')
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: CircularProgressIndicator(),
                    ),
                  );
                }

                if (snapshot.hasError) {
                  return const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('Unable to load PDF resources.'),
                    ),
                  );
                }

                final List<QueryDocumentSnapshot<Map<String, dynamic>>>
                documents = [...?snapshot.data?.docs];

                documents.sort((a, b) {
                  final String aTitle = a.data()['title'] as String? ?? '';
                  final String bTitle = b.data()['title'] as String? ?? '';

                  return aTitle.toLowerCase().compareTo(bTitle.toLowerCase());
                });

                if (documents.isEmpty) {
                  return const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('No PDF resources have been uploaded yet.'),
                    ),
                  );
                }

                return Column(
                  children: documents.map((document) {
                    final Map<String, dynamic> data = document.data();

                    final String title =
                        data['title'] as String? ?? 'Untitled Resource';

                    final String category =
                        data['category'] as String? ?? 'General';

                    final String source = data['source'] as String? ?? '';

                    final bool isDownloadable =
                        data['isDownloadable'] as bool? ?? true;

                    final bool isFeatured =
                        data['isFeatured'] as bool? ?? false;

                    final String details = [
                      category,
                      if (source.trim().isNotEmpty) source,
                      if (isFeatured) 'Featured',
                      if (isDownloadable) 'Offline enabled',
                    ].join(' • ');

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Card(
                        elevation: 0,
                        child: ListTile(
                          leading: const Icon(Icons.picture_as_pdf_rounded),
                          title: Text(title),
                          subtitle: Text(details),
                          onTap: () {
                            openPdf(context, data['pdfUrl'] as String? ?? '');
                          },
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Open PDF',
                                onPressed: () {
                                  openPdf(
                                    context,
                                    data['pdfUrl'] as String? ?? '',
                                  );
                                },
                                icon: const Icon(Icons.open_in_new_rounded),
                              ),
                              IconButton(
                                tooltip: 'Edit metadata',
                                onPressed: () {
                                  editResource(context, document);
                                },
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'Delete resource',
                                onPressed: () {
                                  deleteResource(context, document);
                                },
                                icon: const Icon(Icons.delete_outline_rounded),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
