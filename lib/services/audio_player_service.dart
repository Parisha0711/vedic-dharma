
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:vedic_dharma/models/audio_recording.dart';
import 'package:vedic_dharma/services/offline_download_service.dart';

class AudioPlayerService {
  AudioPlayerService._();

  static final AudioPlayer _player = AudioPlayer();

  static Future<void> playFromUrl(
    String url, {
    VoidCallback? onPlaybackRequested,
  }) async {
    final source = url.trim();

    if (source.isEmpty) {
      throw Exception('No audio URL has been assigned to this content.');
    }

    if (!source.startsWith('https://') &&
        !source.startsWith('http://')) {
      throw Exception('Invalid audio URL format.');
    }

    try {
      await _player.stop();
      await _player.setUrl(source);
      final playback = _player.play();
      onPlaybackRequested?.call();
      await playback;
    } catch (_) {
      throw Exception('Unable to play audio recording.');
    }
  }

  static Future<void> playLocalFile(
    String path, {
    VoidCallback? onPlaybackRequested,
  }) async {
    final file = File(path);

    if (!await file.exists()) {
      throw Exception('Local audio file does not exist.');
    }

    try {
      await _player.stop();
      await _player.setFilePath(path);
      final playback = _player.play();
      onPlaybackRequested?.call();
      await playback;
    } catch (_) {
      throw Exception('Unable to play audio recording.');
    }
  }

  static Future<void> playRecording(AudioRecording recording) async {
    final localPath =
    await OfflineDownloadService.getLocalAudioPath(recording);

    if (await File(localPath).exists()) {
      await playLocalFile(localPath);
    } else {
      await playFromUrl(recording.audioUrl);
    }
  }

  static Stream<bool> get isPlayingStream => _player.playingStream;

  static Future<void> stop() async {
    await _player.stop();
  }

  static Stream<void> get completedStream {
    return _player.processingStateStream
        .where((state) => state == ProcessingState.completed)
        .map<void>((_) {});
  }
}
