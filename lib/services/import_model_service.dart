import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:http/http.dart' as http;
import 'package:vedic_dharma/models/mantra_group.dart';

enum ImportReviewDecision { save, replace, useExisting, skip }

// One candidate returned by the server-side import model.
class ImportJobCandidate {
  const ImportJobCandidate({
    required this.id,
    required this.jobId,
    required this.position,
    required this.status,
    required this.rawText,
    required this.detectedType,
    required this.confidence,
    required this.fields,
    required this.collectionPath,
    required this.suggestedDocumentId,
    required this.duplicate,
    required this.sourceEvidence,
    required this.languageProfile,
    required this.groupDraft,
    required this.savedDocumentId,
    required this.correctedType,
    required this.createdMantraGroupId,
    required this.requiresAdminReview,
  });

  final String id;
  final String jobId;
  final int position;
  final String status;
  final String rawText;
  final String detectedType;
  final double confidence;
  final Map<String, dynamic> fields;
  final String collectionPath;
  final String suggestedDocumentId;
  final Map<String, dynamic>? duplicate;

  // Evidence returned by the source-retrieval model.
  final Map<String, dynamic>? sourceEvidence;

  // Summary returned by the language-profile model.
  final Map<String, dynamic>? languageProfile;

  // Present only when the server recognised a titled numbered prayer group.
  // The actual records are still normal Mantras; this metadata links them.
  final Map<String, dynamic>? groupDraft;
  final String? savedDocumentId;
  final String? correctedType;
  final String? createdMantraGroupId;

  // Model-created content must be checked before publishing.
  final bool requiresAdminReview;

  bool get isPending => status == 'pending_review';
  bool get hasDuplicate => duplicate != null;
  bool get isPublished =>
      status == 'saved' || status == 'replaced' || status == 'linked_existing';
  bool get hasExistingDuplicate => duplicateDocumentId != null;
  bool get hasImportDuplicate => duplicateCandidateId != null;
  bool get isExactDuplicate => duplicate?['severity']?.toString() == 'exact';

  String? get groupKey {
    final String value = groupDraft?['key']?.toString().trim() ?? '';
    return value.isEmpty ? null : value;
  }

  String get groupTitle => groupDraft?['title']?.toString().trim() ?? '';

  int get groupOrder => (groupDraft?['order'] as num?)?.toInt() ?? position;

  String? get duplicateDocumentId {
    final String value = duplicate?['documentId']?.toString().trim() ?? '';
    return value.isEmpty ? null : value;
  }

  String? get duplicateCandidateId {
    final String value = duplicate?['candidateId']?.toString().trim() ?? '';
    return value.isEmpty ? null : value;
  }

  String get duplicateReason {
    return duplicate?['reason']?.toString() ?? '';
  }

  String? get suggestedSource {
    final String source =
        sourceEvidence?['suggestedSource']?.toString().trim() ?? '';

    return source.isEmpty ? null : source;
  }

  bool get sourceIsConfirmed {
    return sourceEvidence?['confirmed'] == true;
  }

  double get sourceConfidence {
    return (sourceEvidence?['confidence'] as num?)?.toDouble() ?? 0;
  }

  int get reviewLineCount {
    return (languageProfile?['reviewLineCount'] as num?)?.toInt() ?? 0;
  }

  List<Map<String, dynamic>> get sourceMatches {
    final Object? rawMatches = sourceEvidence?['matches'];

    if (rawMatches is! List) {
      return const <Map<String, dynamic>>[];
    }

    return rawMatches
        .whereType<Map>()
        .map((match) => Map<String, dynamic>.from(match))
        .toList();
  }

  factory ImportJobCandidate.fromFirestore(
    String jobId,
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final Map<String, dynamic> data = document.data();

    final Object? duplicateValue = data['duplicate'];
    final Object? sourceEvidenceValue = data['sourceEvidence'];
    final Object? languageProfileValue = data['languageProfile'];
    final Object? groupDraftValue = data['groupDraft'];

    return ImportJobCandidate(
      id: document.id,
      jobId: jobId,
      position: (data['position'] as num? ?? 0).toInt(),
      status: data['status'] as String? ?? 'pending_review',
      rawText: data['rawText'] as String? ?? '',
      detectedType: data['detectedType'] as String? ?? 'unknown',
      confidence: (data['confidence'] as num? ?? 0).toDouble(),
      fields: Map<String, dynamic>.from(data['fields'] as Map? ?? const {}),
      collectionPath: data['collectionPath'] as String? ?? '',
      suggestedDocumentId: data['suggestedDocumentId'] as String? ?? '',
      duplicate: duplicateValue is Map
          ? Map<String, dynamic>.from(duplicateValue)
          : null,
      sourceEvidence: sourceEvidenceValue is Map
          ? Map<String, dynamic>.from(sourceEvidenceValue)
          : null,
      languageProfile: languageProfileValue is Map
          ? Map<String, dynamic>.from(languageProfileValue)
          : null,
      groupDraft: groupDraftValue is Map
          ? Map<String, dynamic>.from(groupDraftValue)
          : null,
      savedDocumentId: data['savedDocumentId']?.toString(),
      correctedType: data['correctedType']?.toString(),
      createdMantraGroupId: data['createdMantraGroupId']?.toString(),
      requiresAdminReview: data['requiresAdminReview'] as bool? ?? true,
    );
  }
}

// Connects Flutter to the deployed Python model and its Firestore review queue.
class ImportModelService {
  ImportModelService._();

  static const String _apiUrl =
      'https://vedic-dharma-import-model-198661453366.us-east1.run.app';

  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static final CollectionReference<Map<String, dynamic>> _jobs = _firestore
      .collection('import_jobs');

  static const List<String> reviewTypes = [
    'mantra',
    'bhajan',
    'festival',
    'instruction',
    'prayerset',
    'mantragroup',
  ];

  static const Map<String, String> _collections = {
    'mantra': 'mantras',
    'bhajan': 'bhajans',
    'festival': 'festivals',
    'instruction': 'instructions',
    'prayerset': 'prayer_sets',
    'mantragroup': 'mantra_groups',
  };

  static String typeLabel(String type) {
    return switch (type) {
      'mantra' => 'Mantra',
      'bhajan' => 'Bhajan',
      'festival' => 'Festival',
      'instruction' => 'Instruction',
      'prayerset' => 'Prayer Set',
      'mantragroup' => 'Mantra Group',
      _ => 'Needs Type Choice',
    };
  }

  static Stream<Map<String, dynamic>?> watchJob(String jobId) {
    return _jobs.doc(jobId).snapshots().map((snapshot) => snapshot.data());
  }

  static Stream<List<ImportJobCandidate>> watchCandidates(String jobId) {
    return _jobs
        .doc(jobId)
        .collection('candidates')
        .orderBy('position')
        .snapshots()
        .map((snapshot) {
          return snapshot.docs
              .map(
                (document) => ImportJobCandidate.fromFirestore(jobId, document),
              )
              .toList();
        });
  }

  // Sends pasted text directly to the server-side model.
  static Future<String> analyseText({
    required String text,
    required String sourceLabel,
  }) async {
    return _analyse({'text': text, 'sourceLabel': sourceLabel});
  }

  // Uploads a file privately, then asks the model to extract and analyse it.
  static Future<String> uploadAndAnalyseFile({
    required String fileName,
    required Uint8List bytes,
    required String sourceLabel,
  }) async {
    final User user = _requireUser();
    final String safeName = fileName.replaceAll(
      RegExp(r'[^A-Za-z0-9._-]'),
      '_',
    );

    final String storagePath =
        'admin_imports/${user.uid}/${DateTime.now().microsecondsSinceEpoch}_$safeName';

    await FirebaseStorage.instance
        .ref(storagePath)
        .putData(
          bytes,
          SettableMetadata(contentType: _contentTypeFor(fileName)),
        );

    return analyseStorageFile(
      storagePath: storagePath,
      fileName: fileName,
      sourceLabel: sourceLabel,
    );
  }

  // Analyses an existing PDF resource after it has been stored normally.
  static Future<String> analyseStorageFile({
    required String storagePath,
    required String fileName,
    required String sourceLabel,
  }) async {
    return _analyse({
      'storagePath': storagePath,
      'fileName': fileName,
      'sourceLabel': sourceLabel,
    });
  }

  // Publishes only a reviewed candidate and stores that correction for training.
  static Future<void> reviewCandidate({
    required ImportJobCandidate candidate,
    required ImportReviewDecision decision,
    required String correctedType,
    required Map<String, dynamic> editedFields,
    required String sourceLabel,
  }) async {
    final User user = _requireUser();
    final DocumentReference<Map<String, dynamic>> candidateReference = _jobs
        .doc(candidate.jobId)
        .collection('candidates')
        .doc(candidate.id);

    if (decision == ImportReviewDecision.skip) {
      await candidateReference.update({
        'status': 'skipped',
        'reviewedBy': user.uid,
        'reviewedAt': FieldValue.serverTimestamp(),
      });
      return;
    }

    final String? collectionPath = _collections[correctedType];

    if (collectionPath == null) {
      throw Exception('Choose a valid content type before saving');
    }

    // A group is a sequence of existing Mantra ids, not a second copy of their
    // text. Import individual mantras first, then build the group using the
    // visible-name picker in Manage Mantras.
    if (correctedType == 'mantragroup') {
      throw Exception(
        'Save the individual mantras first, then create the group in Manage Mantras > Groups',
      );
    }

    final Map<String, dynamic> fields = _normaliseFields(editedFields);
    final String title = fields['title']?.toString().trim() ?? '';

    // Prayer books sometimes contain an unheaded verse. A title is required
    // for containers such as groups and prayer sets, but a Mantra may be saved
    // with an empty title and shown from its verse text in library lists.
    if (title.isEmpty && correctedType != 'mantra') {
      throw Exception('Every saved item except a mantra needs a title');
    }

    if (decision == ImportReviewDecision.useExisting) {
      final String? linkedDocumentId = await _resolveDuplicateDocumentId(
        candidate,
      );

      if (linkedDocumentId == null) {
        throw Exception(
          'Save the earlier matching row first, then link this duplicate to it.',
        );
      }

      final WriteBatch batch = _firestore.batch();
      batch.set(_firestore.collection('import_training_examples').doc(), {
        'rawText': candidate.rawText,
        'predictedType': candidate.detectedType,
        'correctedType': correctedType,
        'correctedData': fields,
        'source': sourceLabel,
        'rowAction': decision.name,
        'duplicateDocumentId': linkedDocumentId,
        'createdAt': FieldValue.serverTimestamp(),
      });
      batch.update(candidateReference, {
        'status': 'linked_existing',
        'fields': fields,
        'reviewedBy': user.uid,
        'reviewedAt': FieldValue.serverTimestamp(),
        'savedDocumentId': linkedDocumentId,
        'correctedType': correctedType,
      });
      await batch.commit();
      return;
    }

    final CollectionReference<Map<String, dynamic>> targetCollection =
        _firestore.collection(collectionPath);
    late final DocumentReference<Map<String, dynamic>> targetReference;

    if (decision == ImportReviewDecision.replace) {
      final String documentId = candidate.duplicateDocumentId ?? '';

      if (documentId.isEmpty) {
        throw Exception('Only an existing saved record can be replaced');
      }

      targetReference = targetCollection.doc(documentId);
    } else if (candidate.hasDuplicate) {
      // A possible duplicate must never overwrite the matching record merely
      // because both records would otherwise receive the same generated slug.
      targetReference = targetCollection.doc();
    } else {
      targetReference = targetCollection.doc(candidate.suggestedDocumentId);
    }

    final WriteBatch batch = _firestore.batch();

    batch.set(targetReference, fields);

    batch.set(_firestore.collection('import_training_examples').doc(), {
      'rawText': candidate.rawText,
      'predictedType': candidate.detectedType,
      'correctedType': correctedType,
      'correctedData': fields,
      'source': sourceLabel,
      'rowAction': decision.name,
      'duplicateDocumentId': candidate.duplicateDocumentId,
      'createdAt': FieldValue.serverTimestamp(),
    });

    batch.update(candidateReference, {
      'status': decision == ImportReviewDecision.replace ? 'replaced' : 'saved',
      'fields': fields,
      'reviewedBy': user.uid,
      'reviewedAt': FieldValue.serverTimestamp(),
      'savedDocumentId': targetReference.id,
      'correctedType': correctedType,
    });

    await batch.commit();
  }

  // Creates one group only after every linked row has been reviewed and saved
  // as a normal Mantra. The group stores their ids in the printed order.
  static Future<String> createMantraGroupFromReviewedCandidates({
    required String jobId,
    required String groupKey,
    required List<ImportJobCandidate> candidates,
    required String title,
    required String description,
    required String category,
    required String sourceLabel,
    required bool isFeatured,
  }) async {
    final User user = _requireUser();
    final String cleanedTitle = title.trim();

    if (cleanedTitle.isEmpty) {
      throw Exception('Give this detected prayer group a title first');
    }

    final List<ImportJobCandidate> members =
        candidates.where((candidate) => candidate.groupKey == groupKey).toList()
          ..sort(
            (first, second) => first.groupOrder.compareTo(second.groupOrder),
          );

    if (members.isEmpty) {
      throw Exception('This detected prayer group no longer has any members');
    }

    if (members.any(
      (candidate) => candidate.createdMantraGroupId?.trim().isNotEmpty == true,
    )) {
      throw Exception('This group has already been created from these mantras');
    }

    final List<ImportJobCandidate> incompleteMembers = members.where((
      candidate,
    ) {
      return !candidate.isPublished ||
          candidate.correctedType != 'mantra' ||
          candidate.savedDocumentId?.trim().isEmpty != false;
    }).toList();

    if (incompleteMembers.isNotEmpty) {
      throw Exception(
        'Review and save all ${members.length} detected mantras before creating the group.',
      );
    }

    final List<String> mantraIds = members
        .map((candidate) => candidate.savedDocumentId!.trim())
        .toList();
    final DocumentReference<Map<String, dynamic>> groupReference = _firestore
        .collection('mantra_groups')
        .doc();
    final MantraGroup group = MantraGroup(
      id: groupReference.id,
      title: cleanedTitle,
      description: description.trim(),
      category: category.trim(),
      mantraIds: mantraIds,
      isFeatured: isFeatured,
    );

    final WriteBatch batch = _firestore.batch();
    batch.set(groupReference, group.toMap());
    batch.set(_firestore.collection('import_training_examples').doc(), {
      'rawText': members.map((member) => member.rawText).join('\n\n'),
      'predictedType': 'mantraGroupStructure',
      'correctedType': 'mantragroup',
      'correctedData': group.toMap(),
      'source': sourceLabel,
      'rowAction': 'create_group_from_reviewed_mantras',
      'importJobId': jobId,
      'createdAt': FieldValue.serverTimestamp(),
      'reviewedBy': user.uid,
    });

    for (final ImportJobCandidate member in members) {
      batch.update(_jobs.doc(jobId).collection('candidates').doc(member.id), {
        'createdMantraGroupId': group.id,
        'groupCreatedAt': FieldValue.serverTimestamp(),
      });
    }

    await batch.commit();
    return group.id;
  }

  static Future<String> _analyse(Map<String, dynamic> body) async {
    final String token = await _requireToken();

    final http.Response response = await http.post(
      Uri.parse('$_apiUrl/v1/imports/analyse'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(body),
    );

    final Object? decoded = response.body.isEmpty
        ? null
        : jsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final String message = decoded is Map
          ? decoded['detail']?.toString() ?? response.body
          : response.body;
      throw Exception(message);
    }

    if (decoded is! Map || decoded['jobId'] == null) {
      throw Exception('The model did not return an import job');
    }

    return decoded['jobId'].toString();
  }

  static User _requireUser() {
    final User? user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('Sign in before using the Import Center');
    }

    return user;
  }

  static Future<String> _requireToken() async {
    final String? token = await _requireUser().getIdToken();

    if (token == null || token.isEmpty) {
      throw Exception('Could not create a Firebase sign-in token');
    }

    return token;
  }

  // A matching record may already exist in Firestore, or it may be an earlier
  // candidate from this same file that has just been reviewed and saved.
  static Future<String?> _resolveDuplicateDocumentId(
    ImportJobCandidate candidate,
  ) async {
    if (candidate.duplicateDocumentId != null) {
      return candidate.duplicateDocumentId;
    }

    final String? earlierCandidateId = candidate.duplicateCandidateId;
    if (earlierCandidateId == null) return null;

    final DocumentSnapshot<Map<String, dynamic>> earlierSnapshot = await _jobs
        .doc(candidate.jobId)
        .collection('candidates')
        .doc(earlierCandidateId)
        .get();
    final String savedDocumentId =
        earlierSnapshot.data()?['savedDocumentId']?.toString().trim() ?? '';

    return savedDocumentId.isEmpty ? null : savedDocumentId;
  }

  static Map<String, dynamic> _normaliseFields(Map<String, dynamic> original) {
    final Map<String, dynamic> fields = Map<String, dynamic>.from(original);

    final Object? tags = fields['tags'];
    if (tags is String) {
      fields['tags'] = tags
          .split(',')
          .map((tag) => tag.trim())
          .where((tag) => tag.isNotEmpty)
          .toList();
    }

    for (final String key in ['durationSeconds', 'order']) {
      if (fields[key] is String) {
        fields[key] = int.tryParse(fields[key] as String) ?? 0;
      }
    }

    if (fields['isFeatured'] is String) {
      fields['isFeatured'] =
          (fields['isFeatured'] as String).toLowerCase() == 'true';
    }

    if (fields['audioUrl']?.toString().trim().isEmpty ?? false) {
      fields['audioUrl'] = null;
    }

    return fields;
  }

  static String _contentTypeFor(String fileName) {
    final String extension = fileName.split('.').last.toLowerCase();

    return switch (extension) {
      'pdf' => 'application/pdf',
      'docx' =>
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'txt' || 'md' => 'text/plain',
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      'webp' => 'image/webp',
      _ => 'application/octet-stream',
    };
  }
}
