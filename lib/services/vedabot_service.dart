import 'dart:convert';

import 'package:http/http.dart' as http;

class VedaBotService {
  // macOS/local development backend.
  //
  // Later, when testing on Android or deploying the API,
  // this can be changed using:
  //
  // --dart-define=VEDABOT_BASE_URL=http://...
  static const String _baseUrl = String.fromEnvironment(
    'VEDABOT_BASE_URL',
    defaultValue: 'https://vedic-dharma-vedabot-7xzx6xd2ia-ue.a.run.app',
  );

  // Keeps the Python VedaBot conversation memory alive
  // while the Flutter app is running.
  static String? _sessionId;

  /// Sends one message to the VedaBot backend and keeps
  /// all useful response metadata for the chat interface.
  static Future<VedaBotResponse> sendMessage(String question) async {
    final String cleanQuestion = question.trim();

    if (cleanQuestion.isEmpty) {
      return const VedaBotResponse(
        answer: 'Please enter a question.',
        intent: 'empty',
        policy: 'empty',
      );
    }

    final Uri url = Uri.parse('$_baseUrl/vedabot/chat');

    final Map<String, dynamic> body = <String, dynamic>{
      'message': cleanQuestion,
    };

    if (_sessionId != null && _sessionId!.trim().isNotEmpty) {
      body['session_id'] = _sessionId;
    }

    try {
      final http.Response response = await http
          .post(
            url,
            headers: const <String, String>{'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 120));

      if (response.statusCode != 200) {
        throw Exception(
          'VedaBot API returned '
          '${response.statusCode}: '
          '${response.body}',
        );
      }

      final dynamic decoded = jsonDecode(response.body);

      if (decoded is! Map<String, dynamic>) {
        throw Exception('Unexpected VedaBot response.');
      }

      final String? sessionId = _stringValue(decoded['session_id']);

      if (sessionId != null && sessionId.isNotEmpty) {
        _sessionId = sessionId;
      }

      final String? answer = _stringValue(decoded['answer']);

      if (answer == null || answer.isEmpty) {
        throw Exception('VedaBot returned an empty answer.');
      }

      return VedaBotResponse(
        answer: answer,
        sessionId: sessionId,
        intent: _stringValue(decoded['intent']),
        policy: _stringValue(decoded['policy']),
        language: _stringValue(decoded['language']),
        source: _stringValue(decoded['source']),
        sources: _stringList(decoded['sources']),
        sourceType: _stringValue(decoded['source_type']),
        sourceUrl: _stringValue(decoded['source_url']),
        sourceDomain: _stringValue(decoded['source_domain']),
        contentType: _stringValue(decoded['content_type']),
        subject: _stringValue(decoded['subject']),
        groundingReason: _stringValue(decoded['grounding_reason']),
        grounded: _boolValue(decoded['grounded']),
        subjectLocked: _boolValue(decoded['subject_locked']),
        retrievalScore: _doubleValue(decoded['retrieval_score']),
        intentConfidence: _doubleValue(decoded['intent_confidence']),
        policyConfidence: _doubleValue(decoded['policy_confidence']),
      );
    } catch (error) {
      throw Exception('Unable to contact VedaBot: $error');
    }
  }

  /// Backwards-compatible helper.
  ///
  /// Existing code that expects only a String answer can
  /// continue using this while newer screens use sendMessage().
  static Future<String> answerQuestion(String question) async {
    final VedaBotResponse response = await sendMessage(question);
    return response.answer;
  }

  /// Starts a fresh conversational context.
  static Future<void> resetConversation() async {
    final String? currentSession = _sessionId;

    _sessionId = null;

    if (currentSession == null || currentSession.trim().isEmpty) {
      return;
    }

    try {
      await http
          .post(
            Uri.parse('$_baseUrl/vedabot/reset'),
            headers: const <String, String>{'Content-Type': 'application/json'},
            body: jsonEncode(<String, dynamic>{'session_id': currentSession}),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // Local conversation state has already been cleared.
      // A server reset failure should not prevent a new chat.
    }
  }

  static String? _stringValue(dynamic value) {
    if (value == null) {
      return null;
    }

    final String text = value.toString().trim();

    if (text.isEmpty || text.toLowerCase() == 'null') {
      return null;
    }

    return text;
  }

  static List<String> _stringList(dynamic value) {
    if (value is! List) {
      return const <String>[];
    }

    final List<String> result = <String>[];

    for (final dynamic item in value) {
      final String? text = _stringValue(item);

      if (text != null && text.isNotEmpty && !result.contains(text)) {
        result.add(text);
      }
    }

    return result;
  }

  static bool? _boolValue(dynamic value) {
    if (value is bool) {
      return value;
    }

    if (value is String) {
      if (value.toLowerCase() == 'true') {
        return true;
      }

      if (value.toLowerCase() == 'false') {
        return false;
      }
    }

    return null;
  }

  static double? _doubleValue(dynamic value) {
    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(value?.toString() ?? '');
  }

  static String? get sessionId => _sessionId;
}

/// Complete response returned by the custom VedaBot backend.
///
/// The UI can use this metadata to display things such as
/// verified-source labels without exposing internal model scores.
class VedaBotResponse {
  final String answer;

  final String? sessionId;
  final String? intent;
  final String? policy;
  final String? language;
  final String? source;
  final List<String> sources;
  final String? sourceType;
  final String? sourceUrl;
  final String? sourceDomain;
  final String? contentType;
  final String? subject;
  final String? groundingReason;

  final bool? grounded;
  final bool? subjectLocked;

  final double? retrievalScore;
  final double? intentConfidence;
  final double? policyConfidence;

  const VedaBotResponse({
    required this.answer,
    this.sessionId,
    this.intent,
    this.policy,
    this.language,
    this.source,
    this.sources = const <String>[],
    this.sourceType,
    this.sourceUrl,
    this.sourceDomain,
    this.contentType,
    this.subject,
    this.groundingReason,
    this.grounded,
    this.subjectLocked,
    this.retrievalScore,
    this.intentConfidence,
    this.policyConfidence,
  });

  bool get isWebSource {
    return sourceType == 'web';
  }

  bool get hasWebSource {
    return grounded == true &&
        isWebSource &&
        source != null &&
        source!.trim().isNotEmpty &&
        sourceUrl != null &&
        sourceUrl!.trim().isNotEmpty;
  }

  bool get hasVerifiedSource {
    return grounded == true &&
        !isWebSource &&
        (sources.isNotEmpty || (source != null && source!.trim().isNotEmpty));
  }

  List<String> get verifiedSources {
    if (isWebSource) {
      return const <String>[];
    }

    if (sources.isNotEmpty) {
      return sources;
    }

    final String? fallback = source?.trim();

    if (fallback == null || fallback.isEmpty) {
      return const <String>[];
    }

    return <String>[fallback];
  }
}
