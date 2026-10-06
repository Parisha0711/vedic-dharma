import 'dart:async';

import 'package:flutter/material.dart';
import 'package:vedic_dharma/models/prayer_set.dart';
import 'package:vedic_dharma/services/audio_player_service.dart';
import 'package:vedic_dharma/services/prayer_item_resolver.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';

// Shows one prepared prayer step at a time. Content and recordings are loaded
// once at the beginning so moving between steps stays immediate.
class PrayerModeScreen extends StatefulWidget {
  const PrayerModeScreen({
    super.key,
    required this.prayerSet,
    this.startAutomatically = false,
  });

  final PrayerSet prayerSet;
  final bool startAutomatically;

  @override
  State<PrayerModeScreen> createState() => _PrayerModeScreenState();
}

class _PrayerModeScreenState extends State<PrayerModeScreen> {
  int _currentIndex = 0;
  int _playbackSession = 0;
  List<ResolvedPrayerStep> _steps = const <ResolvedPrayerStep>[];
  bool _isPreparing = true;
  bool _isAutoPlaying = false;
  int _secondsUntilNext = 0;
  String? _preparationError;
  StreamSubscription<void>? _audioCompletedSubscription;
  Timer? _autoAdvanceTimer;

  @override
  void initState() {
    super.initState();
    _audioCompletedSubscription = AudioPlayerService.completedStream.listen((
      _,
    ) {
      _continueAfterAudioFinished();
    });
    _preparePrayerSession();
  }

  Future<void> _preparePrayerSession() async {
    try {
      final List<ResolvedPrayerStep> steps =
          await PrayerItemResolver.resolvePrayerSetItems(
            widget.prayerSet.items,
            preloadAudio: true,
          );

      if (!mounted) return;
      setState(() {
        _steps = steps;
        _isPreparing = false;
      });

      if (widget.startAutomatically && steps.isNotEmpty) {
        await _playCurrentStep(autoPlay: true);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _preparationError = error.toString();
        _isPreparing = false;
      });
    }
  }

  @override
  void dispose() {
    _playbackSession++;
    _autoAdvanceTimer?.cancel();
    _audioCompletedSubscription?.cancel();
    AudioPlayerService.stop();
    super.dispose();
  }

  Future<void> _goNext() async {
    if (_currentIndex >= _steps.length - 1) return;
    _playbackSession++;
    _autoAdvanceTimer?.cancel();
    await AudioPlayerService.stop();
    if (!mounted) return;
    setState(() {
      _isAutoPlaying = false;
      _secondsUntilNext = 0;
      _currentIndex++;
    });
  }

  Future<void> _goPrevious() async {
    if (_currentIndex == 0) return;
    _playbackSession++;
    _autoAdvanceTimer?.cancel();
    await AudioPlayerService.stop();
    if (!mounted) return;
    setState(() {
      _isAutoPlaying = false;
      _secondsUntilNext = 0;
      _currentIndex--;
    });
  }

  Future<void> _playCurrentStep({required bool autoPlay}) async {
    if (_steps.isEmpty || _currentIndex >= _steps.length) return;

    final int session = ++_playbackSession;
    final ResolvedPrayerStep step = _steps[_currentIndex];

    _autoAdvanceTimer?.cancel();

    if (autoPlay) {
      setState(() {
        _isAutoPlaying = true;
        _secondsUntilNext = 0;
      });
    } else {
      setState(() {
        _isAutoPlaying = false;
        _secondsUntilNext = 0;
      });
    }

    // Text-only steps still take part in Auto Guided Mode. The administrator's
    // reading-time setting gives the learner time to follow the displayed text.
    if (step.isInstruction || step.primaryRecording == null) {
      if (autoPlay) {
        _startAutoCountdown(
          session: session,
          seconds: widget.prayerSet.textStepDurationSeconds,
        );
      }
      return;
    }

    try {
      await AudioPlayerService.playRecording(step.primaryRecording!);
    } catch (error) {
      if (!mounted || session != _playbackSession) return;
      if (autoPlay) {
        _startAutoCountdown(
          session: session,
          seconds: widget.prayerSet.textStepDurationSeconds,
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not play this recording: $error')),
        );
      }
    }
  }

  // Counts down a text-only step, then advances without needing an audio file.
  void _startAutoCountdown({required int session, required int seconds}) {
    _autoAdvanceTimer?.cancel();

    if (!mounted || !_isAutoPlaying || session != _playbackSession) return;

    if (_currentIndex >= _steps.length - 1) {
      setState(() {
        _isAutoPlaying = false;
        _secondsUntilNext = 0;
      });
      return;
    }

    setState(() {
      _secondsUntilNext = seconds;
    });

    _autoAdvanceTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || !_isAutoPlaying || session != _playbackSession) {
        timer.cancel();
        return;
      }

      if (_secondsUntilNext <= 1) {
        timer.cancel();
        _advanceToNextAutoStep(session);
        return;
      }

      setState(() {
        _secondsUntilNext--;
      });
    });
  }

  Future<void> _advanceToNextAutoStep(int session) async {
    if (!mounted || !_isAutoPlaying || session != _playbackSession) return;

    if (_currentIndex >= _steps.length - 1) {
      setState(() {
        _isAutoPlaying = false;
        _secondsUntilNext = 0;
      });
      return;
    }

    setState(() {
      _currentIndex++;
      _secondsUntilNext = 0;
    });
    await _playCurrentStep(autoPlay: true);
  }

  Future<void> _continueAfterAudioFinished() async {
    if (!mounted || !_isAutoPlaying) return;

    final int completedSession = _playbackSession;
    _startAutoCountdown(
      session: completedSession,
      seconds: widget.prayerSet.transitionDelaySeconds,
    );
  }

  Future<void> _pauseAutoGuidedMode() async {
    _playbackSession++;
    _autoAdvanceTimer?.cancel();
    setState(() {
      _isAutoPlaying = false;
      _secondsUntilNext = 0;
    });
    await AudioPlayerService.stop();
  }

  IconData _iconFor(ResolvedPrayerStep step) {
    if (step.isMantra) return Icons.self_improvement_rounded;
    if (step.isBhajan) return Icons.music_note_rounded;
    return Icons.info_outline_rounded;
  }

  Widget _buildAudioControls(ResolvedPrayerStep step) {
    final bool hasAudio = step.primaryRecording != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasAudio)
          FilledButton.icon(
            onPressed: () => _playCurrentStep(autoPlay: false),
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(
              step.primaryRecording!.title.trim().isEmpty
                  ? 'Play recording'
                  : 'Play ${step.primaryRecording!.title}',
            ),
          ),
        if (hasAudio) const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _isAutoPlaying
              ? _pauseAutoGuidedMode
              : () => _playCurrentStep(autoPlay: true),
          icon: Icon(
            _isAutoPlaying
                ? Icons.pause_circle_outline_rounded
                : Icons.queue_music_rounded,
          ),
          label: Text(
            _isAutoPlaying
                ? 'Pause Auto Guided Mode'
                : 'Start Auto Guided Mode',
          ),
        ),
        if (_isAutoPlaying && _secondsUntilNext > 0)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              children: [
                const Icon(Icons.schedule_rounded, size: 18),
                const SizedBox(width: 8),
                Text('Next step in $_secondsUntilNext seconds'),
              ],
            ),
          ),
        StreamBuilder<bool>(
          stream: AudioPlayerService.isPlayingStream,
          builder: (context, snapshot) {
            if (_isAutoPlaying || !(snapshot.data ?? false)) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton.icon(
                onPressed: _pauseAutoGuidedMode,
                icon: const Icon(Icons.stop_rounded),
                label: const Text('Stop audio'),
              ),
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isPreparing) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.prayerSet.title)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_preparationError != null) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.prayerSet.title)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Unable to prepare this prayer set: $_preparationError',
            ),
          ),
        ),
      );
    }

    if (_steps.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.prayerSet.title)),
        body: const Center(child: Text('No items in this prayer set')),
      );
    }

    final ResolvedPrayerStep step = _steps[_currentIndex];
    final bool isFirst = _currentIndex == 0;
    final bool isLast = _currentIndex == _steps.length - 1;

    return Scaffold(
      appBar: AppBar(title: Text(widget.prayerSet.title)),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${_currentIndex + 1} of ${_steps.length}'),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: (_currentIndex + 1) / _steps.length,
              ),
              const SizedBox(height: 24),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (step.beginsGroup && step.groupTitle != null) ...[
                        Text(
                          step.groupTitle!,
                          style: AppTextStyles.sectionTitle,
                        ),
                        const SizedBox(height: 16),
                      ],
                      Row(
                        children: [
                          CircleAvatar(child: Icon(_iconFor(step))),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              step.isInstruction
                                  ? 'INSTRUCTION'
                                  : step.item.type.toUpperCase(),
                              style: AppTextStyles.smallTitle,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Card(
                        elevation: 0,
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (!step.isInstruction &&
                                  step.guidedTitle.isNotEmpty)
                                Text(
                                  step.guidedTitle,
                                  style: AppTextStyles.sectionTitle,
                                ),
                              if (!step.isInstruction &&
                                  step.item.instruction.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Text(step.item.instruction),
                              ],
                              if (step.primaryText.isNotEmpty) ...[
                                if (!step.isInstruction)
                                  const SizedBox(height: 16),
                                Text(step.primaryText),
                              ],
                              if (step.romanText.isNotEmpty) ...[
                                const SizedBox(height: 16),
                                Text(
                                  step.romanText,
                                  style: const TextStyle(
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ],
                              if (step.unavailableMessage != null) ...[
                                const SizedBox(height: 16),
                                Text(
                                  step.unavailableMessage!,
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      _buildAudioControls(step),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: isFirst ? null : _goPrevious,
                      icon: const Icon(Icons.arrow_back_rounded),
                      label: const Text('Previous'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: isLast ? null : _goNext,
                      icon: const Icon(Icons.arrow_forward_rounded),
                      label: Text(isLast ? 'Last step' : 'Next'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
