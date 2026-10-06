import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vedic_dharma/services/vedabot_service.dart';
import 'package:vedic_dharma/services/vedabot_chat_history_service.dart';
import 'package:vedic_dharma/theme/app_colors.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';

// VEDABOT_LOCAL_HISTORY_V1
class VedaBotScreen extends StatefulWidget {
  const VedaBotScreen({super.key});

  @override
  State<VedaBotScreen> createState() => _VedaBotScreenState();
}

class _VedaBotScreenState extends State<VedaBotScreen> {
  final TextEditingController messageController = TextEditingController();
  final ScrollController scrollController = ScrollController();

  String? _currentChatId;
  DateTime _currentChatCreatedAt = DateTime.now();

  final List<VedaBotMessage> messages = <VedaBotMessage>[
    const VedaBotMessage(
      text:
          'Namaste 🙏 I am VedaBot. Ask me about mantras, festivals, prayer sets, sources, meanings, or other verified content in Vedic Dharma.',
      isUser: false,
    ),
  ];

  bool isThinking = false;

  Future<void> _openWebSource(String url) async {
    final Uri? uri = Uri.tryParse(url);

    if (uri == null) {
      return;
    }

    try {
      final bool opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to open this source.')),
        );
      }
    } catch (_) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to open this source.')),
      );
    }
  }

  Future<void> sendMessage() async {
    final String text = messageController.text.trim();

    if (text.isEmpty || isThinking) {
      return;
    }

    setState(() {
      messages.add(VedaBotMessage(text: text, isUser: true));

      isThinking = true;
    });

    messageController.clear();

    _scrollToBottom();
    await _persistCurrentConversation();

    try {
      final VedaBotResponse response = await VedaBotService.sendMessage(text);

      if (!mounted) {
        return;
      }

      setState(() {
        messages.add(
          VedaBotMessage(
            text: response.answer,
            isUser: false,
            response: response,
          ),
        );

        isThinking = false;
      });

      _scrollToBottom();
      await _persistCurrentConversation();
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        messages.add(
          const VedaBotMessage(
            text:
                'I could not reach the VedaBot service right now. Please make sure the local VedaBot server is running and try again.',
            isUser: false,
            isError: true,
          ),
        );

        isThinking = false;
      });

      _scrollToBottom();
      await _persistCurrentConversation();
    }
  }

  Future<void> startNewChat() async {
    await _persistCurrentConversation();
    if (isThinking) {
      return;
    }

    await VedaBotService.resetConversation();

    if (!mounted) {
      return;
    }

    setState(() {
      messages
        ..clear()
        ..add(
          const VedaBotMessage(
            text:
                'Namaste 🙏 New conversation started. What would you like to explore?',
            isUser: false,
          ),
        );
    });

    _currentChatId = null;
    _currentChatCreatedAt = DateTime.now();

    _scrollToBottom();
  }

  void askSuggestedQuestion(String question) {
    if (isThinking) {
      return;
    }

    messageController.text = question;

    sendMessage();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!scrollController.hasClients) {
        return;
      }

      scrollController.animateTo(
        scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Widget buildHeader() {
    final ColorScheme colors = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 12, 14),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: AppColors.saffron.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(15),
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              color: AppColors.saffron,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('VEDABOT', style: AppTextStyles.sectionTitle),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        color: Colors.green,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Verified Vedic knowledge assistant',
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: isThinking ? null : _showChatHistory,
            icon: const Icon(Icons.history_rounded),
            tooltip: 'Chat history',
          ),
          IconButton(
            onPressed: isThinking ? null : startNewChat,
            icon: const Icon(Icons.add_comment_outlined),
            tooltip: 'New conversation',
          ),
        ],
      ),
    );
  }

  Widget buildSuggestions() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          buildSuggestionChip(
            icon: Icons.self_improvement_rounded,
            label: 'Gayatri',
            question: 'What is the Gayatri Mantra?',
          ),
          buildSuggestionChip(
            icon: Icons.menu_book_rounded,
            label: 'Original text',
            question: 'Show me the original text of Gayatri Mantra',
          ),
          buildSuggestionChip(
            icon: Icons.celebration_outlined,
            label: 'Festivals',
            question: 'What festivals are available?',
          ),
          buildSuggestionChip(
            icon: Icons.format_list_numbered_rounded,
            label: 'Prayer sets',
            question: 'What prayer sets are available?',
          ),
          buildSuggestionChip(
            icon: Icons.info_outline_rounded,
            label: 'What can you do?',
            question: 'What can you do?',
          ),
        ],
      ),
    );
  }

  Widget buildSuggestionChip({
    required IconData icon,
    required String label,
    required String question,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ActionChip(
        avatar: Icon(icon, size: 17),
        label: Text(label),
        onPressed: isThinking ? null : () => askSuggestedQuestion(question),
      ),
    );
  }

  Widget _buildVerifiedSourceCard(String source, ColorScheme colors) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.library_books_outlined,
            size: 18,
            color: AppColors.saffron,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Verified Vedic source',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  source,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: colors.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWebSourceCard(VedaBotResponse response, ColorScheme colors) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.blue.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.withValues(alpha: 0.20)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.public_rounded, size: 18, color: Colors.blue),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Web source',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  response.source ?? 'Web source',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: colors.onSurface,
                  ),
                ),
                if (response.sourceDomain != null &&
                    response.sourceDomain!.trim().isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    response.sourceDomain!,
                    style: TextStyle(
                      fontSize: 11,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
                if (response.hasWebSource) ...[
                  const SizedBox(height: 5),
                  TextButton.icon(
                    onPressed: () {
                      _openWebSource(response.sourceUrl!);
                    },
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.open_in_new_rounded, size: 14),
                    label: const Text(
                      'Open source',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget buildMessageBubble(VedaBotMessage message) {
    final ColorScheme colors = Theme.of(context).colorScheme;

    if (message.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 620),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.saffron.withValues(alpha: 0.18),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
              bottomLeft: Radius.circular(20),
              bottomRight: Radius.circular(5),
            ),
            border: Border.all(
              color: AppColors.saffron.withValues(alpha: 0.30),
            ),
          ),
          child: SelectableText(
            message.text,
            style: const TextStyle(height: 1.45),
          ),
        ),
      );
    }

    final VedaBotResponse? response = message.response;

    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: message.isError
                    ? colors.errorContainer
                    : AppColors.saffron.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(
                message.isError
                    ? Icons.error_outline_rounded
                    : Icons.auto_awesome_rounded,
                size: 18,
                color: message.isError
                    ? colors.onErrorContainer
                    : AppColors.saffron,
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: message.isError
                      ? colors.errorContainer.withValues(alpha: 0.45)
                      : colors.surfaceContainerHighest,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(5),
                    topRight: Radius.circular(20),
                    bottomLeft: Radius.circular(20),
                    bottomRight: Radius.circular(20),
                  ),
                  border: Border.all(
                    color: message.isError
                        ? colors.error.withValues(alpha: 0.25)
                        : colors.outlineVariant,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'VedaBot',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: colors.onSurface,
                          ),
                        ),
                        if (response?.grounded == true) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: response?.isWebSource == true
                                  ? Colors.blue.withValues(alpha: 0.10)
                                  : Colors.green.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  response?.isWebSource == true
                                      ? Icons.public_rounded
                                      : Icons.verified_outlined,
                                  size: 13,
                                  color: response?.isWebSource == true
                                      ? Colors.blue
                                      : Colors.green,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  response?.isWebSource == true
                                      ? 'Web'
                                      : 'Verified',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: response?.isWebSource == true
                                        ? Colors.blue
                                        : Colors.green,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    SelectableText(
                      message.text,
                      style: TextStyle(
                        height: 1.55,
                        fontSize: 15,
                        color: colors.onSurface,
                      ),
                    ),
                    if (response?.hasWebSource == true) ...[
                      const SizedBox(height: 14),
                      _buildWebSourceCard(response!, colors),
                    ],

                    if (response?.hasVerifiedSource == true) ...[
                      const SizedBox(height: 14),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (
                            int i = 0;
                            i < response!.verifiedSources.length;
                            i++
                          ) ...[
                            if (i > 0) const SizedBox(height: 8),
                            _buildVerifiedSourceCard(
                              response.verifiedSources[i],
                              colors,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildThinkingBubble() {
    final ColorScheme colors = Theme.of(context).colorScheme;

    return Align(
      alignment: Alignment.centerLeft,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.saffron.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              size: 18,
              color: AppColors.saffron,
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 17,
                  height: 17,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Text(
                  'Searching verified knowledge...',
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget buildInputBar() {
    final ColorScheme colors = Theme.of(context).colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: messageController,
                  textInputAction: TextInputAction.send,
                  keyboardType: TextInputType.text,
                  enabled: !isThinking,
                  minLines: 1,
                  maxLines: 1,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText:
                        'Ask VedaBot anything about your Vedic library...',
                    filled: true,
                    fillColor: colors.surfaceContainerHighest.withValues(
                      alpha: 0.55,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 13,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide(color: colors.outlineVariant),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: const BorderSide(color: AppColors.saffron),
                    ),
                  ),
                  onSubmitted: (_) {
                    sendMessage();
                  },
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 48,
                height: 48,
                child: IconButton.filled(
                  onPressed: isThinking ? null : sendMessage,
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.saffron,
                  ),
                  icon: const Icon(Icons.arrow_upward_rounded),
                  tooltip: 'Send',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            buildHeader(),
            buildSuggestions(),
            const SizedBox(height: 6),
            Expanded(
              child: ListView.separated(
                controller: scrollController,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                itemCount: messages.length + (isThinking ? 1 : 0),
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 14),
                itemBuilder: (context, index) {
                  if (index == messages.length && isThinking) {
                    return buildThinkingBubble();
                  }

                  return buildMessageBubble(messages[index]);
                },
              ),
            ),
            buildInputBar(),
          ],
        ),
      ),
    );
  }

  Future<void> _persistCurrentConversation() async {
    try {
      final bool hasUserMessage = messages.any(
        (VedaBotMessage message) => message.isUser,
      );

      if (!hasUserMessage) {
        return;
      }

      _currentChatId ??= 'chat_${DateTime.now().microsecondsSinceEpoch}';

      final VedaBotMessage firstUserMessage = messages.firstWhere(
        (VedaBotMessage message) => message.isUser,
      );

      await VedaBotChatHistoryService.saveChat(<String, dynamic>{
        'id': _currentChatId,
        'title': _chatTitle(firstUserMessage.text),
        'createdAt': _currentChatCreatedAt.toIso8601String(),
        'updatedAt': DateTime.now().toIso8601String(),
        'preview': messages.last.text,
        'messages': messages.map(_messageToJson).toList(),
      });
    } catch (_) {
      // Chat persistence must never stop VedaBot itself.
    }
  }

  String _chatTitle(String value) {
    String title = value.trim().replaceAll(RegExp(r'\s+'), ' ');

    title = title.replaceFirst(
      RegExp(
        r'^(what\s+is|what\s+are|who\s+is|'
        r'tell\s+me\s+about|explain)\s+(the\s+)?',
        caseSensitive: false,
      ),
      '',
    );

    title = title.replaceAll(RegExp(r'[?!.]+$'), '');

    if (title.isEmpty) {
      title = 'VedaBot conversation';
    }

    if (title.length > 45) {
      title = '${title.substring(0, 42).trim()}...';
    }

    return title[0].toUpperCase() + title.substring(1);
  }

  Map<String, dynamic> _messageToJson(VedaBotMessage message) {
    return <String, dynamic>{
      'text': message.text,
      'isUser': message.isUser,
      'isError': message.isError,
      'response': message.response == null
          ? null
          : _responseToJson(message.response!),
    };
  }

  Map<String, dynamic> _responseToJson(VedaBotResponse response) {
    return <String, dynamic>{
      'answer': response.answer,
      'sessionId': response.sessionId,
      'intent': response.intent,
      'policy': response.policy,
      'language': response.language,
      'source': response.source,
      'sources': response.sources,
      'sourceType': response.sourceType,
      'sourceUrl': response.sourceUrl,
      'sourceDomain': response.sourceDomain,
      'contentType': response.contentType,
      'subject': response.subject,
      'groundingReason': response.groundingReason,
      'grounded': response.grounded,
      'subjectLocked': response.subjectLocked,
      'retrievalScore': response.retrievalScore,
      'intentConfidence': response.intentConfidence,
      'policyConfidence': response.policyConfidence,
    };
  }

  VedaBotMessage _messageFromJson(Map<String, dynamic> json) {
    final String messageText = json['text']?.toString() ?? '';

    VedaBotResponse? response;

    if (json['response'] is Map) {
      response = _responseFromJson(
        Map<String, dynamic>.from(json['response'] as Map),
        messageText,
      );
    }

    return VedaBotMessage(
      text: messageText,
      isUser: json['isUser'] == true,
      isError: json['isError'] == true,
      response: response,
    );
  }

  VedaBotResponse _responseFromJson(
    Map<String, dynamic> json,
    String fallbackAnswer,
  ) {
    String? stringValue(dynamic value) {
      final String result = value?.toString().trim() ?? '';

      return result.isEmpty ? null : result;
    }

    double? doubleValue(dynamic value) {
      return value is num ? value.toDouble() : null;
    }

    final dynamic rawSources = json['sources'];

    final List<String> sourceList = rawSources is List
        ? rawSources
              .map((dynamic item) => item.toString())
              .where((String item) => item.trim().isNotEmpty)
              .toList()
        : <String>[];

    return VedaBotResponse(
      answer: stringValue(json['answer']) ?? fallbackAnswer,
      sessionId: stringValue(json['sessionId']),
      intent: stringValue(json['intent']),
      policy: stringValue(json['policy']),
      language: stringValue(json['language']),
      source: stringValue(json['source']),
      sources: sourceList,
      sourceType: stringValue(json['sourceType']),
      sourceUrl: stringValue(json['sourceUrl']),
      sourceDomain: stringValue(json['sourceDomain']),
      contentType: stringValue(json['contentType']),
      subject: stringValue(json['subject']),
      groundingReason: stringValue(json['groundingReason']),
      grounded: json['grounded'] is bool ? json['grounded'] as bool : null,
      subjectLocked: json['subjectLocked'] is bool
          ? json['subjectLocked'] as bool
          : null,
      retrievalScore: doubleValue(json['retrievalScore']),
      intentConfidence: doubleValue(json['intentConfidence']),
      policyConfidence: doubleValue(json['policyConfidence']),
    );
  }

  Future<void> _openSavedChat(Map<String, dynamic> chat) async {
    final dynamic rawMessages = chat['messages'];

    if (rawMessages is! List) {
      return;
    }

    final List<VedaBotMessage> restored = rawMessages
        .whereType<Map>()
        .map((Map item) => _messageFromJson(Map<String, dynamic>.from(item)))
        .toList();

    if (restored.isEmpty) {
      return;
    }

    _currentChatId = chat['id']?.toString();

    _currentChatCreatedAt =
        DateTime.tryParse(chat['createdAt']?.toString() ?? '') ??
        DateTime.now();

    setState(() {
      messages
        ..clear()
        ..addAll(restored);

      isThinking = true;
    });

    _scrollToBottom();

    try {
      await VedaBotService.resetConversation();

      final List<String> userPrompts = restored
          .where((VedaBotMessage message) => message.isUser)
          .map((VedaBotMessage message) => message.text)
          .toList();

      final int first = userPrompts.length > 8 ? userPrompts.length - 8 : 0;

      for (int i = first; i < userPrompts.length; i++) {
        await VedaBotService.sendMessage(userPrompts[i]);
      }
    } catch (_) {
      // Old chats remain readable even if backend is offline.
    }

    if (!mounted) {
      return;
    }

    setState(() {
      isThinking = false;
    });

    _scrollToBottom();
  }

  Future<void> _showChatHistory() async {
    List<Map<String, dynamic>> chats =
        await VedaBotChatHistoryService.loadChats();

    if (!mounted) {
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter sheetSetState) {
            return FractionallySizedBox(
              heightFactor: 0.78,
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 12, 10),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Chat history',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (chats.isNotEmpty)
                            TextButton.icon(
                              icon: const Icon(Icons.delete_sweep_outlined),
                              label: const Text('Clear all'),
                              onPressed: () async {
                                final bool clear =
                                    await showDialog<bool>(
                                      context: sheetContext,
                                      builder: (BuildContext dialogContext) {
                                        return AlertDialog(
                                          title: const Text('Clear all chats?'),
                                          content: const Text(
                                            'All VedaBot chats stored on this device will be deleted. This cannot be undone.',
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () => Navigator.pop(
                                                dialogContext,
                                                false,
                                              ),
                                              child: const Text('Cancel'),
                                            ),
                                            FilledButton(
                                              onPressed: () => Navigator.pop(
                                                dialogContext,
                                                true,
                                              ),
                                              child: const Text('Clear all'),
                                            ),
                                          ],
                                        );
                                      },
                                    ) ??
                                    false;

                                if (!clear) {
                                  return;
                                }

                                await VedaBotChatHistoryService.clearAll();

                                await VedaBotService.resetConversation();

                                _currentChatId = null;
                                _currentChatCreatedAt = DateTime.now();

                                if (!mounted) {
                                  return;
                                }

                                setState(() {
                                  messages
                                    ..clear()
                                    ..add(
                                      const VedaBotMessage(
                                        text:
                                            'Namaste 🙏 New conversation started. What would you like to explore?',
                                        isUser: false,
                                      ),
                                    );
                                });

                                if (sheetContext.mounted) {
                                  Navigator.pop(sheetContext);
                                }
                              },
                            ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: chats.isEmpty
                          ? const Center(
                              child: Text('No saved conversations yet.'),
                            )
                          : ListView.separated(
                              itemCount: chats.length,
                              separatorBuilder: (context, index) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final Map<String, dynamic> chat = chats[index];

                                final String id = chat['id']?.toString() ?? '';

                                final String title =
                                    chat['title']?.toString() ??
                                    'VedaBot conversation';

                                final String preview =
                                    chat['preview']?.toString() ?? '';

                                return ListTile(
                                  leading: const CircleAvatar(
                                    child: Icon(Icons.chat_bubble_outline),
                                  ),
                                  title: Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: preview.isEmpty
                                      ? null
                                      : Text(
                                          preview,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                  onTap: () async {
                                    Navigator.pop(sheetContext);

                                    await _openSavedChat(chat);
                                  },
                                  trailing: IconButton(
                                    tooltip: 'Delete chat',
                                    icon: const Icon(Icons.delete_outline),
                                    onPressed: () async {
                                      final bool delete =
                                          await showDialog<bool>(
                                            context: sheetContext,
                                            builder: (BuildContext dialogContext) {
                                              return AlertDialog(
                                                title: const Text(
                                                  'Delete chat?',
                                                ),
                                                content: Text(
                                                  'Delete "$title" from this device?',
                                                ),
                                                actions: [
                                                  TextButton(
                                                    onPressed: () =>
                                                        Navigator.pop(
                                                          dialogContext,
                                                          false,
                                                        ),
                                                    child: const Text('Cancel'),
                                                  ),
                                                  FilledButton(
                                                    onPressed: () =>
                                                        Navigator.pop(
                                                          dialogContext,
                                                          true,
                                                        ),
                                                    child: const Text('Delete'),
                                                  ),
                                                ],
                                              );
                                            },
                                          ) ??
                                          false;

                                      if (!delete) {
                                        return;
                                      }

                                      await VedaBotChatHistoryService.deleteChat(
                                        id,
                                      );

                                      if (_currentChatId == id) {
                                        _currentChatId = null;
                                      }

                                      chats =
                                          await VedaBotChatHistoryService.loadChats();

                                      sheetSetState(() {});
                                    },
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    messageController.dispose();
    scrollController.dispose();

    super.dispose();
  }
}

class VedaBotMessage {
  final String text;
  final bool isUser;
  final bool isError;
  final VedaBotResponse? response;

  const VedaBotMessage({
    required this.text,
    required this.isUser,
    this.isError = false,
    this.response,
  });
}
