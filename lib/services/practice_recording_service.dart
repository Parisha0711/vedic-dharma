import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

class PracticeRecordingService {
  PracticeRecordingService._();

  static final AudioRecorder _recorder = AudioRecorder();

  // Checks whether the app is currently recording the user's voice.
  static Future<bool> isRecording() {
    return _recorder.isRecording();
  }

  // Starts recording pronunciation practice audio into the app's local folder.
  static Future<void> startRecording() async {
    final bool hasPermission = await _recorder.hasPermission();

    if (!hasPermission) {
      throw Exception('Microphone permission was not granted');
    }

    final directory = await getApplicationDocumentsDirectory();

    final String filePath =
        '${directory.path}/practice_recording_${DateTime.now().millisecondsSinceEpoch}.m4a';

    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc),
      path: filePath,
    );
  }

  // Stops recording and returns the local file path.
  static Future<String?> stopRecording() async {
    return _recorder.stop();
  }

  // Releases recorder resources when the app no longer needs them.
  static Future<void> dispose() async {
    await _recorder.dispose();
  }
}
