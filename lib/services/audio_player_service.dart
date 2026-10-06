import 'dart:io';

import 'package:just_audio/just_audio.dart';
import 'package:vedic_dharma/models/audio_recording.dart';
import 'package:vedic_dharma/services/offline_download_service.dart';

class AudioPlayerService {
  AudioPlayerService._();

  static final AudioPlayer _player = AudioPlayer();

  // Plays audio file from a network URL.
  static Future<void> playFromUrl(String url) async {
    await _player.setUrl(url);
    await _player.play();
  }

  // Plays an audio file saved on this device.
  static Future<void> playLocalFile(String path) async {
    await _player.setFilePath(path);
    await _player.play();
  }

  // Plays an audio recording from the device if it exists locally.
  // If it is not downloaded, it falls back to the Firebase Storage URL.
  static Future<void> playRecording(AudioRecording recording) async {
    final String localPath = await OfflineDownloadService.getLocalAudioPath(
      recording,
    );

    final File localFile = File(localPath);

    if (await localFile.exists()) {
      await _player.setFilePath(localPath);
    } else {
      await _player.setUrl(recording.audioUrl);
    }

    await _player.play();
  }

  // Tells the UI whether audio is currently playing.
  static Stream<bool> get isPlayingStream {
    return _player.playingStream;
  }

  // Stops any audio currently playing.
  static Future<void> stop() async {
    await _player.stop();
  }

  // Fires when the current audio file finishes playing.
  static Stream<void> get completedStream {
    return _player.processingStateStream
        .where((state) => state == ProcessingState.completed)
        .map<void>((_) {});
  }
}
