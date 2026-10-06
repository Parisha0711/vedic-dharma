import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';
import 'package:file_picker/file_picker.dart';
import 'package:vedic_dharma/services/audio_recording_service.dart';
import 'package:vedic_dharma/models/bhajan.dart';
import 'package:vedic_dharma/models/mantra.dart';
import 'package:vedic_dharma/services/bhajan_service.dart';
import 'package:vedic_dharma/services/mantra_service.dart';
import 'package:vedic_dharma/models/audio_recording.dart';
import 'package:vedic_dharma/services/audio_player_service.dart';

class AudioRecordingsScreen extends StatefulWidget {
  const AudioRecordingsScreen({super.key});

  @override
  State<AudioRecordingsScreen> createState() => _AudioRecordingsScreenState();
}

class _AudioRecordingsScreenState extends State<AudioRecordingsScreen> {
  // Shows every uploaded recording so admin can test or delete audio.
  Widget buildUploadedRecordingsList() {
    return StreamBuilder<List<AudioRecording>>(
      stream: AudioRecordingService.watchAudioRecordings(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return const Text('Unable to load uploaded recordings');
        }

        final List<AudioRecording> recordings = snapshot.data ?? [];

        if (recordings.isEmpty) {
          return const Card(
            elevation: 0,
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No audio recordings uploaded yet'),
            ),
          );
        }

        return Column(
          children: recordings.map((recording) {
            return Card(
              elevation: 0,
              child: ListTile(
                leading: Icon(
                  recording.contentType == 'bhajan'
                      ? Icons.music_note_rounded
                      : recording.contentType == 'instruction'
                      ? Icons.record_voice_over_rounded
                      : Icons.self_improvement_rounded,
                ),
                title: Text(recording.title),
                subtitle: Text(
                  '${recording.contentType} • ${recording.contentId}\n'
                  '${recording.speakerName} • ${recording.language}',
                ),
                isThreeLine: true,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      onPressed: () async {
                        await AudioPlayerService.playRecording(recording);
                      },
                      icon: const Icon(Icons.play_arrow_rounded),
                      tooltip: 'Play recording',
                    ),
                    IconButton(
                      onPressed: () async {
                        final bool? shouldDelete = await showDialog<bool>(
                          context: context,
                          builder: (dialogContext) {
                            return AlertDialog(
                              title: const Text('Delete Recording?'),
                              content: Text(
                                'This will permanently delete "${recording.title}".',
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

                        await AudioRecordingService.deleteAudioRecording(
                          recording,
                        );

                        if (!context.mounted) return;

                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Audio recording deleted'),
                          ),
                        );
                      },
                      icon: const Icon(Icons.delete_outline_rounded),
                      tooltip: 'Delete recording',
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Future<void> chooseContentForRecording({
    required TextEditingController contentIdController,
    required String contentType,
  }) async {
    if (contentType == 'instruction') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Instruction audio uses a typed instruction id'),
        ),
      );
      return;
    }

    final List<Map<String, String>> options = [];

    if (contentType == 'mantra') {
      final List<Mantra> mantras = await MantraService.watchMantras().first;

      options.addAll(
        mantras.map((mantra) {
          return {
            'id': mantra.id,
            'title': mantra.displayTitle,
            'category': mantra.category,
          };
        }),
      );
    }

    if (contentType == 'bhajan') {
      final List<Bhajan> bhajans = await BhajanService.watchBhajans().first;

      options.addAll(
        bhajans.map((bhajan) {
          return {
            'id': bhajan.id,
            'title': bhajan.title,
            'category': bhajan.category,
          };
        }),
      );
    }

    if (!mounted) return;

    if (options.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No content found to attach audio to')),
      );
      return;
    }

    final TextEditingController searchController = TextEditingController();
    String searchText = '';

    final String? selectedId = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final List<Map<String, String>> filteredOptions = options.where((
              option,
            ) {
              final String title = option['title']?.toLowerCase() ?? '';
              final String category = option['category']?.toLowerCase() ?? '';

              return title.contains(searchText) ||
                  category.contains(searchText);
            }).toList();

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  height: 520,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        contentType == 'mantra'
                            ? 'Choose Mantra'
                            : 'Choose Bhajan',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 20,
                        ),
                      ),

                      const SizedBox(height: 12),

                      TextField(
                        controller: searchController,
                        decoration: const InputDecoration(
                          hintText: 'Search by title or category',
                          prefixIcon: Icon(Icons.search_rounded),
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (String value) {
                          setSheetState(() {
                            searchText = value.trim().toLowerCase();
                          });
                        },
                      ),

                      const SizedBox(height: 12),

                      Expanded(
                        child: filteredOptions.isEmpty
                            ? const Center(child: Text('No matches found'))
                            : ListView.separated(
                                itemCount: filteredOptions.length,
                                separatorBuilder: (context, index) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (context, index) {
                                  final Map<String, String> option =
                                      filteredOptions[index];

                                  return Card(
                                    elevation: 0,
                                    child: ListTile(
                                      title: Text(option['title'] ?? ''),
                                      subtitle: Text(option['category'] ?? ''),
                                      onTap: () {
                                        Navigator.pop(
                                          sheetContext,
                                          option['id'],
                                        );
                                      },
                                    ),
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

    searchController.dispose();

    if (selectedId != null) {
      contentIdController.text = selectedId;
    }
  }

  Future<AudioRecordingFormResult?> showAudioDetailsDialog({
    required String initialTitle,
    required String initialContentType,
  }) async {
    final TextEditingController contentIdController = TextEditingController();
    final TextEditingController titleController = TextEditingController(
      text: initialTitle,
    );
    final TextEditingController speakerController = TextEditingController(
      text: 'Grandpa',
    );
    final TextEditingController languageController = TextEditingController(
      text: 'Sanskrit',
    );
    final TextEditingController durationController = TextEditingController(
      text: '0',
    );

    String contentType = initialContentType;
    bool isPrimary = true;

    final AudioRecordingFormResult?
    result = await showDialog<AudioRecordingFormResult>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: const Text('Audio Recording Details'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: contentType,
                      decoration: const InputDecoration(
                        labelText: 'Content Type',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'mantra',
                          child: Text('Mantra'),
                        ),
                        DropdownMenuItem(
                          value: 'bhajan',
                          child: Text('Bhajan'),
                        ),
                        DropdownMenuItem(
                          value: 'instruction',
                          child: Text('Instruction'),
                        ),
                      ],
                      onChanged: (String? value) {
                        if (value == null) return;

                        setDialogState(() {
                          contentType = value;
                          contentIdController.clear();
                        });
                      },
                    ),

                    const SizedBox(height: 12),

                    TextField(
                      controller: contentIdController,
                      decoration: const InputDecoration(
                        labelText: 'Content ID',
                        hintText: 'Example: gayatri_mantra',
                        border: OutlineInputBorder(),
                      ),
                    ),

                    const SizedBox(height: 8),

                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: contentType == 'instruction'
                            ? null
                            : () async {
                                await chooseContentForRecording(
                                  contentIdController: contentIdController,
                                  contentType: contentType,
                                );

                                setDialogState(() {});
                              },
                        icon: const Icon(Icons.search_rounded),
                        label: Text(
                          contentType == 'instruction'
                              ? 'Instruction uses typed ID'
                              : contentType == 'mantra'
                              ? 'Choose Mantra'
                              : 'Choose Bhajan',
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    TextField(
                      controller: titleController,
                      decoration: const InputDecoration(
                        labelText: 'Recording Title',
                        border: OutlineInputBorder(),
                      ),
                    ),

                    const SizedBox(height: 12),

                    TextField(
                      controller: speakerController,
                      decoration: const InputDecoration(
                        labelText: 'Speaker Name',
                        border: OutlineInputBorder(),
                      ),
                    ),

                    const SizedBox(height: 12),

                    TextField(
                      controller: languageController,
                      decoration: const InputDecoration(
                        labelText: 'Language',
                        border: OutlineInputBorder(),
                      ),
                    ),

                    const SizedBox(height: 12),

                    TextField(
                      controller: durationController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Duration Seconds',
                        border: OutlineInputBorder(),
                      ),
                    ),

                    const SizedBox(height: 12),

                    SwitchListTile(
                      value: isPrimary,
                      onChanged: (bool value) {
                        setDialogState(() {
                          isPrimary = value;
                        });
                      },
                      title: const Text('Primary recording'),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                  },
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final String contentId = contentIdController.text.trim();
                    final String title = titleController.text.trim();

                    if (contentId.isEmpty || title.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Content ID and title are required'),
                        ),
                      );
                      return;
                    }

                    Navigator.pop(
                      dialogContext,
                      AudioRecordingFormResult(
                        contentType: contentType,
                        contentId: contentId,
                        title: title,
                        speakerName: speakerController.text.trim(),
                        language: languageController.text.trim(),
                        durationSeconds:
                            int.tryParse(durationController.text.trim()) ?? 0,
                        isPrimary: isPrimary,
                      ),
                    );
                  },
                  child: const Text('Continue'),
                ),
              ],
            );
          },
        );
      },
    );

    contentIdController.dispose();
    titleController.dispose();
    speakerController.dispose();
    languageController.dispose();
    durationController.dispose();

    return result;
  }

  Future<void> pickAndUploadAudio({required String initialContentType}) async {
    final FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['mp3', 'm4a', 'wav', 'aac'],
      withData: true,
    );

    if (result == null || result.files.isEmpty) {
      return;
    }
    if (!mounted) return;

    final PlatformFile file = result.files.single;
    final List<int>? bytes = file.bytes;

    if (bytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to read selected audio file')),
      );
      return;
    }

    final String initialTitle = file.name.split('.').first;

    final AudioRecordingFormResult? formResult = await showAudioDetailsDialog(
      initialTitle: initialTitle,
      initialContentType: initialContentType,
    );

    if (formResult == null) {
      return;
    }

    final String id =
        '${formResult.contentType}_${formResult.contentId}_${DateTime.now().millisecondsSinceEpoch}';

    try {
      await AudioRecordingService.uploadAudioRecording(
        id: id,
        contentType: formResult.contentType,
        contentId: formResult.contentId,
        title: formResult.title,
        fileName: file.name,
        bytes: Uint8List.fromList(bytes),
        speakerName: formResult.speakerName,
        language: formResult.language,
        durationSeconds: formResult.durationSeconds,
        isPrimary: formResult.isPrimary,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Audio recording uploaded')));
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Audio upload failed: $error')));
    }
  }

  Widget buildRecordingTile({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    required String buttonText,
    required VoidCallback onPressed,
  }) {
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 8),

            Text(subtitle),

            const SizedBox(height: 12),

            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: onPressed,
                child: Text(buttonText),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Audio Recordings')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text('AUDIO RECORDINGS', style: AppTextStyles.sectionTitle),

            const SizedBox(height: 8),

            const Text('Manage pronunciation, mantra, and bhajan recordings.'),

            const SizedBox(height: 20),

            buildRecordingTile(
              context: context,
              icon: Icons.self_improvement_rounded,
              title: 'Mantra Recordings',
              subtitle: 'Upload or replace audio for mantra pronunciation.',
              buttonText: 'Upload Mantra Audio',
              onPressed: () {
                pickAndUploadAudio(initialContentType: 'mantra');
              },
            ),

            buildRecordingTile(
              context: context,
              icon: Icons.music_note_rounded,
              title: 'Bhajan Recordings',
              subtitle: 'Upload or replace audio for bhajan singing.',
              buttonText: 'Upload Bhajan Audio',
              onPressed: () {
                pickAndUploadAudio(initialContentType: 'bhajan');
              },
            ),

            buildRecordingTile(
              context: context,
              icon: Icons.record_voice_over_rounded,
              title: 'Instruction Voiceovers',
              subtitle:
                  'Prepare Hindi or English spoken guidance for prayer mode.',
              buttonText: 'Upload Instruction Audio',
              onPressed: () {
                pickAndUploadAudio(initialContentType: 'instruction');
              },
            ),
            const SizedBox(height: 24),

            const Text(
              'Uploaded Recordings',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
            ),

            const SizedBox(height: 12),

            buildUploadedRecordingsList(),
          ],
        ),
      ),
    );
  }
}

class AudioRecordingFormResult {
  final String contentType;
  final String contentId;
  final String title;
  final String speakerName;
  final String language;
  final int durationSeconds;
  final bool isPrimary;

  const AudioRecordingFormResult({
    required this.contentType,
    required this.contentId,
    required this.title,
    required this.speakerName,
    required this.language,
    required this.durationSeconds,
    required this.isPrimary,
  });
}
