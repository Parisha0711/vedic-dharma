import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

class VedaBotChatHistoryService {
  static const String _fileName = 'vedabot_chat_history.json';

  static Future<File> _file() async {
    final Directory directory = await getApplicationDocumentsDirectory();

    return File('${directory.path}/$_fileName');
  }

  // Loads device-local chats and treats unreadable history as empty.
  static Future<List<Map<String, dynamic>>> loadChats() async {
    try {
      final File file = await _file();

      if (!await file.exists()) {
        return <Map<String, dynamic>>[];
      }

      final String contents = await file.readAsString();

      if (contents.trim().isEmpty) {
        return <Map<String, dynamic>>[];
      }

      final dynamic decoded = jsonDecode(contents);

      if (decoded is! List) {
        return <Map<String, dynamic>>[];
      }

      final List<Map<String, dynamic>> chats = decoded
          .whereType<Map>()
          .map((Map item) => Map<String, dynamic>.from(item))
          .toList();

      chats.sort((a, b) {
        final DateTime aTime =
            DateTime.tryParse(a['updatedAt']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0);

        final DateTime bTime =
            DateTime.tryParse(b['updatedAt']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0);

        return bTime.compareTo(aTime);
      });

      return chats;
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  static Future<void> saveChat(Map<String, dynamic> chat) async {
    final List<Map<String, dynamic>> chats = await loadChats();

    final String id = chat['id']?.toString() ?? '';

    if (id.isEmpty) {
      return;
    }

    final int index = chats.indexWhere(
      (Map<String, dynamic> item) => item['id']?.toString() == id,
    );

    if (index >= 0) {
      chats[index] = chat;
    } else {
      chats.add(chat);
    }

    final File file = await _file();

    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(chats),
      flush: true,
    );
  }

  static Future<void> deleteChat(String id) async {
    final List<Map<String, dynamic>> chats = await loadChats();

    chats.removeWhere(
      (Map<String, dynamic> chat) => chat['id']?.toString() == id,
    );

    final File file = await _file();

    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(chats),
      flush: true,
    );
  }

  static Future<void> clearAll() async {
    final File file = await _file();

    if (await file.exists()) {
      await file.delete();
    }
  }
}
