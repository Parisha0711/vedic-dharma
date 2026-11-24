import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vedic_dharma/models/audio_recording.dart';
import 'package:vedic_dharma/screens/mantra_library_screen.dart';
import 'package:vedic_dharma/services/audio_player_service.dart';

AudioRecording recording(String id, {bool primary = false, String? url}) =>
    AudioRecording(
      id: id,
      contentType: 'mantra',
      contentId: 'mantra',
      title: id,
      audioUrl: url ?? 'https://example.test/$id.mp3',
      fileName: '$id.mp3',
      speakerName: '',
      language: 'English',
      durationSeconds: 1,
      isPrimary: primary,
    );

class FakeLibraryAudio {
  List<AudioRecording> recordings = [];
  final localFiles = <String>{};
  final brokenLocalFiles = <String>{};
  final brokenUrls = <String>{};
  final attempts = <String>[];
  bool queryFails = false;
  bool pathFails = false;
  bool active = true;
  int queries = 0;
  Completer<List<AudioRecording>>? pendingQuery;
  Future<void> Function(String, VoidCallback)? playback;

  late final player = MantraLibraryAudioPlayback(
    loadRecordings: (_) async {
      queries++;
      if (queryFails) throw Exception('query failed');
      return pendingQuery == null ? recordings : await pendingQuery!.future;
    },
    localPathFor: (recording) async {
      if (pathFails) throw Exception('path unavailable');
      return recording.id;
    },
    localFileExists: (path) async => localFiles.contains(path),
    playLocal: (path, ready) async {
      attempts.add('local:$path');
      if (brokenLocalFiles.contains(path)) throw Exception('decoder failed');
      if (playback != null) return playback!(path, ready);
      ready();
    },
    playUrl: (url, ready) async {
      attempts.add(url);
      if (brokenUrls.contains(url)) throw Exception('source unavailable');
      if (playback != null) return playback!(url, ready);
      ready();
    },
    isCurrent: () => active,
  );
}

void main() {
  test(
    'prefers a primary recording over an earlier secondary recording',
    () async {
      final fake = FakeLibraryAudio()
        ..recordings = [
          recording('secondary'),
          recording('primary', primary: true),
        ];
      expect(await fake.player.play('mantra'), MantraAudioResult.played);
      expect(fake.attempts, ['https://example.test/primary.mp3']);
    },
  );

  test('uses the first available recording when no primary exists', () async {
    final fake = FakeLibraryAudio()
      ..recordings = [recording('first'), recording('second')];
    expect(await fake.player.play('mantra'), MantraAudioResult.played);
    expect(fake.attempts, ['https://example.test/first.mp3']);
  });

  test('plays a downloaded primary with an empty remote URL', () async {
    final fake = FakeLibraryAudio()
      ..recordings = [recording('download', primary: true, url: '')]
      ..localFiles.add('download');
    expect(await fake.player.play('mantra'), MantraAudioResult.played);
    expect(fake.attempts, ['local:download']);
  });

  test('falls back to a legacy URL after a Firestore query failure', () async {
    final fake = FakeLibraryAudio()..queryFails = true;
    expect(
      await fake.player.play(
        'mantra',
        legacyUrl: ' https://example.test/legacy ',
      ),
      MantraAudioResult.played,
    );
    expect(fake.attempts, ['https://example.test/legacy']);
  });

  test('skips an invalid primary URL for a valid alternative', () async {
    final fake = FakeLibraryAudio()
      ..recordings = [
        recording('bad', primary: true, url: 'not-a-url'),
        recording('alternative'),
      ];
    expect(await fake.player.play('mantra'), MantraAudioResult.played);
    expect(fake.attempts, ['https://example.test/alternative.mp3']);
  });

  test(
    'tries an alternative before the legacy URL after playback fails',
    () async {
      final fake = FakeLibraryAudio()
        ..recordings = [
          recording('bad', primary: true),
          recording('alternative'),
        ]
        ..brokenUrls.add('https://example.test/bad.mp3');
      expect(
        await fake.player.play(
          'mantra',
          legacyUrl: 'https://example.test/legacy',
        ),
        MantraAudioResult.played,
      );
      expect(fake.attempts, [
        'https://example.test/bad.mp3',
        'https://example.test/alternative.mp3',
      ]);
    },
  );

  test('uses the legacy URL only after every linked recording fails', () async {
    final fake = FakeLibraryAudio()
      ..recordings = [recording('one'), recording('two')]
      ..brokenUrls.addAll([
        'https://example.test/one.mp3',
        'https://example.test/two.mp3',
      ]);
    expect(
      await fake.player.play(
        'mantra',
        legacyUrl: 'https://example.test/legacy',
      ),
      MantraAudioResult.played,
    );
    expect(fake.attempts.last, 'https://example.test/legacy');
    expect(fake.attempts, hasLength(3));
  });

  test('uses the recording URL when its local file is missing', () async {
    final fake = FakeLibraryAudio()..recordings = [recording('missing')];
    expect(await fake.player.play('mantra'), MantraAudioResult.played);
    expect(fake.attempts, ['https://example.test/missing.mp3']);
  });

  test(
    'recovers from a corrupt local file using the same recording URL',
    () async {
      final fake = FakeLibraryAudio()
        ..recordings = [recording('corrupt')]
        ..localFiles.add('corrupt')
        ..brokenLocalFiles.add('corrupt');
      expect(await fake.player.play('mantra'), MantraAudioResult.played);
      expect(fake.attempts, [
        'local:corrupt',
        'https://example.test/corrupt.mp3',
      ]);
    },
  );

  test('tries another recording if corrupt local audio has no URL', () async {
    final fake = FakeLibraryAudio()
      ..recordings = [
        recording('corrupt', primary: true, url: ''),
        recording('alternative'),
      ]
      ..localFiles.add('corrupt')
      ..brokenLocalFiles.add('corrupt');
    expect(await fake.player.play('mantra'), MantraAudioResult.played);
    expect(fake.attempts, [
      'local:corrupt',
      'https://example.test/alternative.mp3',
    ]);
  });

  test('still tries remote audio if resolving the local path fails', () async {
    final fake = FakeLibraryAudio()
      ..recordings = [recording('remote')]
      ..pathFails = true;
    expect(await fake.player.play('mantra'), MantraAudioResult.played);
    expect(fake.attempts, ['https://example.test/remote.mp3']);
  });

  test('ignores rapid taps while the recording query is pending', () async {
    final fake = FakeLibraryAudio()
      ..pendingQuery = Completer<List<AudioRecording>>();
    final first = fake.player.play('first');
    expect(await fake.player.play('second'), MantraAudioResult.ignored);
    expect(fake.queries, 1);
    fake.pendingQuery!.complete([recording('one')]);
    expect(await first, MantraAudioResult.played);
    expect(fake.attempts, hasLength(1));
  });

  test(
    'ignores rapid taps while the selected source is still loading',
    () async {
      final loaded = Completer<void>();
      final entered = Completer<void>();
      final fake = FakeLibraryAudio()..recordings = [recording('one')];
      fake.playback = (_, ready) async {
        entered.complete();
        await loaded.future;
        ready();
      };
      final first = fake.player.play('first');
      await entered.future;
      expect(await fake.player.play('second'), MantraAudioResult.ignored);
      loaded.complete();
      expect(await first, MantraAudioResult.played);
    },
  );

  test(
    'allows a new track after loading and suppresses stale error fallback',
    () async {
      final playing = Completer<void>();
      final started = Completer<void>();
      final fake = FakeLibraryAudio()..recordings = [recording('one')];
      fake.playback = (url, ready) async {
        ready();
        if (url.endsWith('/one.mp3')) {
          started.complete();
          await playing.future;
        }
      };
      final first = fake.player.play(
        'first',
        legacyUrl: 'https://example.test/old',
      );
      await started.future;
      fake.recordings = [recording('two')];
      expect(await fake.player.play('second'), MantraAudioResult.played);
      playing.completeError(Exception('old playback interrupted'));
      expect(await first, MantraAudioResult.ignored);
      expect(fake.attempts, [
        'https://example.test/one.mp3',
        'https://example.test/two.mp3',
      ]);
    },
  );

  test(
    'reports unavailable when neither recordings nor a legacy URL exist',
    () async {
      final fake = FakeLibraryAudio();
      expect(await fake.player.play('mantra'), MantraAudioResult.unavailable);
      expect(fake.attempts, isEmpty);
    },
  );

  test(
    'reports failure when every playable source fails and permits a retry',
    () async {
      final fake = FakeLibraryAudio()
        ..recordings = [recording('broken')]
        ..brokenUrls.add('https://example.test/broken.mp3');
      expect(await fake.player.play('mantra'), MantraAudioResult.failed);
      fake.brokenUrls.clear();
      expect(await fake.player.play('mantra'), MantraAudioResult.played);
    },
  );

  test('does not start playback after navigation during the query', () async {
    final fake = FakeLibraryAudio()
      ..pendingQuery = Completer<List<AudioRecording>>();
    final request = fake.player.play('mantra');
    fake.active = false;
    fake.pendingQuery!.complete([recording('one')]);
    expect(await request, MantraAudioResult.ignored);
    expect(fake.attempts, isEmpty);
  });

  test('an interrupted request cannot unlock a newer pending query', () async {
    final ended = Completer<void>();
    final started = Completer<void>();
    final fake = FakeLibraryAudio()..recordings = [recording('one')];
    fake.playback = (_, ready) async {
      ready();
      started.complete();
      await ended.future;
    };
    final first = fake.player.play('first');
    await started.future;
    fake.pendingQuery = Completer<List<AudioRecording>>();
    final second = fake.player.play('second');
    ended.completeError(Exception('interrupted'));
    expect(await first, MantraAudioResult.ignored);
    expect(await fake.player.play('third'), MantraAudioResult.ignored);
    fake.pendingQuery!.complete([]);
    expect(await second, MantraAudioResult.unavailable);
    expect(fake.queries, 2);
  });

  test('missing local-file errors do not expose the requested path', () async {
    const path = '/nonexistent-vedic-audio-test/private-recording.m4a';
    var requested = false;
    await expectLater(
      AudioPlayerService.playLocalFile(
        path,
        onPlaybackRequested: () => requested = true,
      ),
      throwsA(predicate((Object error) => !error.toString().contains(path))),
    );
    expect(requested, isFalse);
  });

  test('invalid URL errors do not expose the supplied resource', () async {
    const url = 'gs://private-test-resource/recording';
    var requested = false;
    await expectLater(
      AudioPlayerService.playFromUrl(
        url,
        onPlaybackRequested: () => requested = true,
      ),
      throwsA(predicate((Object error) => !error.toString().contains(url))),
    );
    expect(requested, isFalse);
  });
}
