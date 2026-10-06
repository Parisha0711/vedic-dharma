import 'package:vedic_dharma/models/audio_recording.dart';
import 'package:vedic_dharma/models/bhajan.dart';
import 'package:vedic_dharma/models/mantra.dart';
import 'package:vedic_dharma/models/mantra_group.dart';
import 'package:vedic_dharma/models/prayer_set.dart';
import 'package:vedic_dharma/services/audio_recording_service.dart';
import 'package:vedic_dharma/services/bhajan_service.dart';
import 'package:vedic_dharma/services/mantra_group_service.dart';
import 'package:vedic_dharma/services/mantra_service.dart';

// One ready-to-display prayer step. Guided Mode and Book Mode both receive
// these prepared objects, so moving forward never has to fetch Firebase data.
class ResolvedPrayerStep {
  const ResolvedPrayerStep({
    required this.item,
    this.groupTitle,
    this.beginsGroup = false,
    this.mantra,
    this.bhajan,
    this.primaryRecording,
    this.unavailableMessage,
  });

  final PrayerSetItem item;
  final String? groupTitle;
  final bool beginsGroup;
  final Mantra? mantra;
  final Bhajan? bhajan;
  final AudioRecording? primaryRecording;
  final String? unavailableMessage;

  bool get isInstruction => item.type == PrayerItemResolver.instructionType;
  bool get isMantra => item.type == PrayerItemResolver.mantraType;
  bool get isBhajan => item.type == PrayerItemResolver.bhajanType;

  // Only returns an actual stored title. Book Mode deliberately does not make
  // up a title for an unheaded mantra.
  String get storedTitle {
    if (mantra != null) return mantra!.title.trim();
    if (bhajan != null) return bhajan!.title.trim();
    return '';
  }

  String get guidedTitle {
    if (storedTitle.isNotEmpty) return storedTitle;
    if (mantra != null) return mantra!.displayTitle;
    if (isInstruction) return 'Instruction';
    return isBhajan ? 'Bhajan' : 'Unavailable step';
  }

  String get primaryText {
    if (mantra != null) return mantra!.sanskritText.trim();
    if (bhajan != null) return bhajan!.lyrics.trim();
    return item.instruction.trim();
  }

  String get romanText {
    if (mantra != null) return mantra!.romanTransliteration.trim();
    if (bhajan != null) return bhajan!.romanTransliteration.trim();
    return '';
  }
}

class _ExpandedPrayerItem {
  const _ExpandedPrayerItem({
    required this.item,
    this.groupTitle,
    this.beginsGroup = false,
  });

  final PrayerSetItem item;
  final String? groupTitle;
  final bool beginsGroup;
}

// Converts reusable group references into ordered individual items and loads
// the content once at the start of a prayer session.
class PrayerItemResolver {
  PrayerItemResolver._();

  static const String mantraType = 'mantra';
  static const String bhajanType = 'bhajan';
  static const String instructionType = 'instruction';
  static const String mantraGroupType = 'mantraGroup';

  static Future<List<ResolvedPrayerStep>> resolvePrayerSetItems(
    List<PrayerSetItem> items, {
    required bool preloadAudio,
  }) async {
    final List<_ExpandedPrayerItem> expandedItems = await _expandItems(items);

    final Map<String, Future<Mantra?>> mantraRequests =
        <String, Future<Mantra?>>{};
    final Map<String, Future<Bhajan?>> bhajanRequests =
        <String, Future<Bhajan?>>{};
    final Map<String, Future<List<AudioRecording>>> recordingRequests =
        <String, Future<List<AudioRecording>>>{};

    Future<Mantra?> mantraFor(String id) {
      return mantraRequests.putIfAbsent(
        id,
        () => MantraService.getMantraById(id),
      );
    }

    Future<Bhajan?> bhajanFor(String id) {
      return bhajanRequests.putIfAbsent(
        id,
        () => BhajanService.getBhajanById(id),
      );
    }

    Future<List<AudioRecording>> recordingsFor(PrayerSetItem item) {
      final String key = '${item.type}:${item.id}';
      return recordingRequests.putIfAbsent(
        key,
        () => AudioRecordingService.getRecordingsForContent(
          contentType: item.type,
          contentId: item.id,
        ),
      );
    }

    return Future.wait(
      expandedItems.map((expandedItem) async {
        final PrayerSetItem item = expandedItem.item;

        if (item.type == instructionType) {
          return ResolvedPrayerStep(
            item: item,
            groupTitle: expandedItem.groupTitle,
            beginsGroup: expandedItem.beginsGroup,
          );
        }

        if (item.type == mantraType) {
          final Future<Mantra?> mantraFuture = mantraFor(item.id);
          final Future<List<AudioRecording>>? recordingsFuture = preloadAudio
              ? recordingsFor(item)
              : null;
          final Mantra? mantra = await mantraFuture;
          final List<AudioRecording> recordings = recordingsFuture == null
              ? const <AudioRecording>[]
              : await recordingsFuture;

          return ResolvedPrayerStep(
            item: item,
            groupTitle: expandedItem.groupTitle,
            beginsGroup: expandedItem.beginsGroup,
            mantra: mantra,
            primaryRecording: _choosePrimaryRecording(recordings),
            unavailableMessage: mantra == null
                ? 'This mantra is no longer available.'
                : null,
          );
        }

        if (item.type == bhajanType) {
          final Future<Bhajan?> bhajanFuture = bhajanFor(item.id);
          final Future<List<AudioRecording>>? recordingsFuture = preloadAudio
              ? recordingsFor(item)
              : null;
          final Bhajan? bhajan = await bhajanFuture;
          final List<AudioRecording> recordings = recordingsFuture == null
              ? const <AudioRecording>[]
              : await recordingsFuture;

          return ResolvedPrayerStep(
            item: item,
            groupTitle: expandedItem.groupTitle,
            beginsGroup: expandedItem.beginsGroup,
            bhajan: bhajan,
            primaryRecording: _choosePrimaryRecording(recordings),
            unavailableMessage: bhajan == null
                ? 'This bhajan is no longer available.'
                : null,
          );
        }

        return ResolvedPrayerStep(
          item: item,
          groupTitle: expandedItem.groupTitle,
          beginsGroup: expandedItem.beginsGroup,
          unavailableMessage: 'Unsupported prayer item type: ${item.type}',
        );
      }),
    );
  }

  // Kept for screens that only need ids, such as existing download code.
  static Future<List<PrayerSetItem>> expandMantraGroups(
    List<PrayerSetItem> items,
  ) async {
    final List<_ExpandedPrayerItem> expandedItems = await _expandItems(items);
    return expandedItems.map((item) => item.item).toList();
  }

  static Future<List<_ExpandedPrayerItem>> _expandItems(
    List<PrayerSetItem> items,
  ) async {
    final List<List<_ExpandedPrayerItem>> pieces = await Future.wait(
      items.map(_expandOneItem),
    );

    return pieces.expand((piece) => piece).toList();
  }

  static Future<List<_ExpandedPrayerItem>> _expandOneItem(
    PrayerSetItem item,
  ) async {
    if (item.type != mantraGroupType) {
      return <_ExpandedPrayerItem>[_ExpandedPrayerItem(item: item)];
    }

    final MantraGroup? group = await MantraGroupService.getMantraGroupById(
      item.id,
    );

    if (group == null) {
      return <_ExpandedPrayerItem>[
        _ExpandedPrayerItem(
          item: const PrayerSetItem(
            type: instructionType,
            id: '',
            instruction: 'This mantra group is no longer available.',
          ),
        ),
      ];
    }

    final List<String> mantraIds = group.mantraIds
        .map((String mantraId) => mantraId.trim())
        .where((String mantraId) => mantraId.isNotEmpty)
        .toList();

    if (mantraIds.isEmpty) {
      return <_ExpandedPrayerItem>[
        _ExpandedPrayerItem(
          item: PrayerSetItem(
            type: instructionType,
            id: '',
            instruction: '${group.title} does not have any mantras yet.',
          ),
        ),
      ];
    }

    return List<_ExpandedPrayerItem>.generate(mantraIds.length, (int index) {
      return _ExpandedPrayerItem(
        item: PrayerSetItem(
          type: mantraType,
          id: mantraIds[index],
          // Guidance attached to a group is shown only before its first member.
          instruction: index == 0 ? item.instruction : '',
        ),
        groupTitle: group.title.trim().isEmpty ? null : group.title.trim(),
        beginsGroup: index == 0,
      );
    });
  }

  static AudioRecording? _choosePrimaryRecording(
    List<AudioRecording> recordings,
  ) {
    for (final AudioRecording recording in recordings) {
      if (recording.isPrimary) return recording;
    }

    return recordings.isEmpty ? null : recordings.first;
  }

  // Finds all recordings used by the set, including recordings inside groups.
  static Future<List<AudioRecording>> loadAudioRecordings(
    List<PrayerSetItem> items,
  ) async {
    final List<PrayerSetItem> expandedItems = await expandMantraGroups(items);
    final Map<String, PrayerSetItem> uniqueItems = <String, PrayerSetItem>{};

    for (final PrayerSetItem item in expandedItems) {
      if ((item.type == mantraType || item.type == bhajanType) &&
          item.id.isNotEmpty) {
        uniqueItems['${item.type}:${item.id}'] = item;
      }
    }

    final List<List<AudioRecording>> batches = await Future.wait(
      uniqueItems.values.map(
        (item) => AudioRecordingService.getRecordingsForContent(
          contentType: item.type,
          contentId: item.id,
        ),
      ),
    );

    final Set<String> addedIds = <String>{};
    return batches
        .expand((recordings) => recordings)
        .where((recording) => addedIds.add(recording.id))
        .toList();
  }
}
