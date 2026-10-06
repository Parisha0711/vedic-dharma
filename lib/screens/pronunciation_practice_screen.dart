import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:vedic_dharma/models/audio_recording.dart';
import 'package:vedic_dharma/models/mantra.dart';
import 'package:vedic_dharma/services/audio_player_service.dart';
import 'package:vedic_dharma/services/audio_recording_service.dart';
import 'package:vedic_dharma/services/mantra_service.dart';
import 'package:vedic_dharma/services/practice_recording_service.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';

class PronunciationPracticeScreen extends StatefulWidget {
  const PronunciationPracticeScreen({super.key});

  @override
  State<PronunciationPracticeScreen> createState() =>
      _PronunciationPracticeScreenState();
}

class _PronunciationPracticeScreenState
    extends State<PronunciationPracticeScreen> {
  bool isRecording = false;
  bool isRecordingActionRunning = false;

  String? lastRecordingPath;

  Timer? recordingTimer;
  int recordingSeconds = 0;

  Mantra? selectedMantra;

  void startRecordingTimer() {
    recordingTimer?.cancel();

    setState(() {
      recordingSeconds = 0;
    });

    recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        recordingSeconds++;
      });
    });
  }

  void stopRecordingTimer() {
    recordingTimer?.cancel();
    recordingTimer = null;
  }

  String get formattedRecordingTime {
    final int minutes = recordingSeconds ~/ 60;
    final int seconds = recordingSeconds % 60;

    final String minuteText = minutes.toString().padLeft(2, '0');

    final String secondText = seconds.toString().padLeft(2, '0');

    return '$minuteText:$secondText';
  }

  Future<void> toggleRecording() async {
    if (isRecordingActionRunning) {
      return;
    }

    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    if (selectedMantra == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Choose a mantra before recording.')),
      );

      return;
    }

    setState(() {
      isRecordingActionRunning = true;
    });

    try {
      if (isRecording) {
        final String? recordingPath =
            await PracticeRecordingService.stopRecording();

        stopRecordingTimer();

        if (!mounted) {
          return;
        }

        setState(() {
          isRecording = false;
          lastRecordingPath = recordingPath;
        });

        if (recordingPath == null) {
          messenger.showSnackBar(
            const SnackBar(content: Text('The recording could not be saved.')),
          );

          return;
        }

        messenger.showSnackBar(
          const SnackBar(content: Text('Practice recording saved.')),
        );
      } else {
        await AudioPlayerService.stop();

        await PracticeRecordingService.startRecording();

        if (!mounted) {
          return;
        }

        setState(() {
          isRecording = true;
          lastRecordingPath = null;
        });

        startRecordingTimer();

        messenger.showSnackBar(
          const SnackBar(content: Text('Recording started.')),
        );
      }
    } catch (error) {
      stopRecordingTimer();

      if (!mounted) {
        return;
      }

      setState(() {
        isRecording = false;
      });

      final String errorText = error.toString();

      if (errorText.contains('Microphone permission was not granted')) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Microphone permission is required for pronunciation practice.',
            ),
          ),
        );
      } else {
        messenger.showSnackBar(
          SnackBar(content: Text('Recording failed: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          isRecordingActionRunning = false;
        });
      }
    }
  }

  Future<void> playLastRecording() async {
    final String? path = lastRecordingPath;

    if (path == null || !File(path).existsSync()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No practice recording is available yet.'),
        ),
      );

      return;
    }

    try {
      await AudioPlayerService.playLocalFile(path);
    } catch (error) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to play recording: $error')),
      );
    }
  }

  Future<void> choosePracticeMantra() async {
    final List<Mantra> mantras = await MantraService.watchMantras().first;

    if (!mounted) {
      return;
    }

    if (mantras.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No mantras are available yet.')),
      );

      return;
    }

    final TextEditingController searchController = TextEditingController();

    String searchText = '';

    final Mantra? chosenMantra = await showModalBottomSheet<Mantra>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final List<Mantra> filteredMantras = mantras.where((mantra) {
              final String title = mantra.displayTitle.toLowerCase();

              final String category = mantra.category.toLowerCase();

              return title.contains(searchText) ||
                  category.contains(searchText);
            }).toList();

            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  left: 16,
                  right: 16,
                  top: 8,
                  bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 16,
                ),
                child: SizedBox(
                  height: 520,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Choose Practice Mantra',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 20,
                        ),
                      ),

                      const SizedBox(height: 12),

                      TextField(
                        controller: searchController,
                        decoration: const InputDecoration(
                          hintText: 'Search mantras',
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
                        child: filteredMantras.isEmpty
                            ? const Center(child: Text('No matches found'))
                            : ListView.separated(
                                itemCount: filteredMantras.length,
                                separatorBuilder: (context, index) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (context, index) {
                                  final Mantra mantra = filteredMantras[index];

                                  return Card(
                                    elevation: 0,
                                    child: ListTile(
                                      leading: const Icon(
                                        Icons.self_improvement_rounded,
                                      ),
                                      title: Text(mantra.displayTitle),
                                      subtitle: Text(mantra.category),
                                      onTap: () {
                                        Navigator.pop(sheetContext, mantra);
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

    if (chosenMantra == null || !mounted) {
      return;
    }

    await AudioPlayerService.stop();

    setState(() {
      selectedMantra = chosenMantra;
      lastRecordingPath = null;
      recordingSeconds = 0;
    });
  }

  Future<void> playReferenceRecording() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    if (selectedMantra == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Choose a mantra first.')),
      );

      return;
    }

    try {
      final List<AudioRecording> recordings =
          await AudioRecordingService.getRecordingsForContent(
            contentType: 'mantra',
            contentId: selectedMantra!.id,
          );

      if (!mounted) {
        return;
      }

      if (recordings.isEmpty) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'No reference recording has been uploaded for this mantra yet.',
            ),
          ),
        );

        return;
      }

      AudioRecording selectedRecording = recordings.first;

      for (final AudioRecording recording in recordings) {
        if (recording.isPrimary) {
          selectedRecording = recording;
          break;
        }
      }

      await AudioPlayerService.playRecording(selectedRecording);
    } catch (error) {
      if (!mounted) {
        return;
      }

      messenger.showSnackBar(
        SnackBar(content: Text('Reference audio failed: $error')),
      );
    }
  }

  Widget buildPracticeGuide() {
    final ColorScheme colors = Theme.of(context).colorScheme;

    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'How to Practice',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),

            const SizedBox(height: 14),

            buildGuideStep(
              number: '1',
              title: 'Choose',
              description: 'Select the mantra you want to practise.',
              icon: Icons.search_rounded,
              colors: colors,
            ),

            const SizedBox(height: 12),

            buildGuideStep(
              number: '2',
              title: 'Listen',
              description: 'Listen carefully to the reference pronunciation.',
              icon: Icons.headphones_rounded,
              colors: colors,
            ),

            const SizedBox(height: 12),

            buildGuideStep(
              number: '3',
              title: 'Record & compare',
              description:
                  'Record yourself, replay it, and compare your pronunciation.',
              icon: Icons.mic_rounded,
              colors: colors,
            ),
          ],
        ),
      ),
    );
  }

  Widget buildGuideStep({
    required String number,
    required String title,
    required String description,
    required IconData icon,
    required ColorScheme colors,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            shape: BoxShape.circle,
          ),
          child: Text(
            number,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: colors.onPrimaryContainer,
            ),
          ),
        ),

        const SizedBox(width: 12),

        Icon(icon, size: 20, color: colors.primary),

        const SizedBox(width: 10),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),

              const SizedBox(height: 2),

              Text(
                description,
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget buildSelectedMantraCard() {
    final ColorScheme colors = Theme.of(context).colorScheme;

    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.menu_book_rounded, color: colors.primary),

                const SizedBox(width: 8),

                const Text(
                  'Practice Verse',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),

            const SizedBox(height: 16),

            if (selectedMantra == null) ...[
              Text(
                'Choose a mantra to begin pronunciation practice.',
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
            ] else ...[
              Text(
                selectedMantra!.displayTitle,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),

              const SizedBox(height: 12),

              if (selectedMantra!.sanskritText.trim().isNotEmpty) ...[
                Text(
                  selectedMantra!.sanskritText,
                  style: const TextStyle(fontSize: 18, height: 1.6),
                ),

                const SizedBox(height: 12),
              ],

              if (selectedMantra!.romanTransliteration.trim().isNotEmpty)
                Text(
                  selectedMantra!.romanTransliteration,
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.5,
                    fontStyle: FontStyle.italic,
                    color: colors.onSurfaceVariant,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget buildRecordingStatusCard() {
    final ColorScheme colors = Theme.of(context).colorScheme;

    if (isRecording) {
      return Card(
        elevation: 0,
        child: ListTile(
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: colors.errorContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.mic_rounded, color: colors.onErrorContainer),
          ),
          title: const Text(
            'Recording...',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: const Text(
            'Speak clearly and follow the reference pronunciation.',
          ),
          trailing: Text(
            formattedRecordingTime,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: colors.error,
            ),
          ),
        ),
      );
    }

    if (lastRecordingPath != null) {
      return Card(
        elevation: 0,
        child: ListTile(
          leading: Icon(Icons.check_circle_rounded, color: colors.primary),
          title: const Text(
            'Practice recording ready',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            'Recorded for $formattedRecordingTime. Replay it and compare it with the reference.',
          ),
        ),
      );
    }

    return Card(
      elevation: 0,
      child: ListTile(
        leading: const Icon(Icons.info_outline_rounded),
        title: Text(
          selectedMantra == null ? 'No mantra selected' : 'Ready to practise',
        ),
        subtitle: Text(
          selectedMantra == null
              ? 'Choose a mantra to start.'
              : 'Listen to the reference before recording yourself.',
        ),
      ),
    );
  }

  @override
  void dispose() {
    recordingTimer?.cancel();

    if (isRecording) {
      unawaited(PracticeRecordingService.stopRecording());
    }

    unawaited(AudioPlayerService.stop());

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool hasRecording = lastRecordingPath != null;

    return Scaffold(
      appBar: AppBar(title: const Text('Pronunciation')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Pronunciation Practice', style: AppTextStyles.sectionTitle),

          const SizedBox(height: 6),

          Text(
            'Listen, record yourself, and compare your pronunciation.',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),

          const SizedBox(height: 20),

          buildPracticeGuide(),

          const SizedBox(height: 20),

          buildSelectedMantraCard(),

          const SizedBox(height: 14),

          OutlinedButton.icon(
            onPressed: isRecording ? null : choosePracticeMantra,
            icon: const Icon(Icons.search_rounded),
            label: Text(
              selectedMantra == null ? 'Choose Mantra' : 'Change Mantra',
            ),
          ),

          const SizedBox(height: 20),

          buildRecordingStatusCard(),

          const SizedBox(height: 20),

          FilledButton.icon(
            onPressed: selectedMantra == null || isRecording
                ? null
                : playReferenceRecording,
            icon: const Icon(Icons.headphones_rounded),
            label: const Text('Listen to Reference'),
          ),

          const SizedBox(height: 12),

          FilledButton.icon(
            onPressed: selectedMantra == null || isRecordingActionRunning
                ? null
                : toggleRecording,
            style: FilledButton.styleFrom(
              backgroundColor: isRecording
                  ? Theme.of(context).colorScheme.error
                  : null,
            ),
            icon: isRecordingActionRunning
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(isRecording ? Icons.stop_rounded : Icons.mic_rounded),
            label: Text(
              isRecording
                  ? 'Stop Recording'
                  : hasRecording
                  ? 'Record Again'
                  : 'Start Recording',
            ),
          ),

          if (hasRecording) ...[
            const SizedBox(height: 12),

            OutlinedButton.icon(
              onPressed: isRecording ? null : playLastRecording,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Play My Recording'),
            ),
          ],

          const SizedBox(height: 20),

          Card(
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.tips_and_updates_outlined),
                      SizedBox(width: 8),
                      Text(
                        'Practice Feedback',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),

                  const SizedBox(height: 10),

                  Text(
                    hasRecording
                        ? 'Replay your recording and compare your rhythm, pronunciation, and clarity with the reference audio. Record again whenever you want another attempt.'
                        : 'After choosing a mantra, listen to the reference recording first. Then record yourself and replay your attempt.',
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
