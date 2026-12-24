import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';

/// One chat message. Persisted on-device only (Hive); never sent anywhere
/// except the question text itself, which goes to the user's own brain.
class ChatMessage {
  ChatMessage({
    required this.role,
    required this.content,
    this.toolsUsed = const [],
    this.sources = const [],
    this.isError = false,
    DateTime? at,
  }) : at = at ?? DateTime.now();

  final String role; // 'user' | 'assistant'
  final String content;
  final List<String> toolsUsed;
  final List<String> sources;
  final bool isError;
  final DateTime at;

  Map<String, dynamic> toJson() => {
        'role': role,
        'content': content,
        'tools_used': toolsUsed,
        'sources': sources,
        'is_error': isError,
        'at': at.toIso8601String(),
      };

  static ChatMessage fromJson(Map<String, dynamic> j) => ChatMessage(
        role: j['role']?.toString() ?? 'assistant',
        content: j['content']?.toString() ?? '',
        toolsUsed: (j['tools_used'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        sources: (j['sources'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        isError: j['is_error'] == true,
        at: DateTime.tryParse(j['at']?.toString() ?? '') ?? DateTime.now(),
      );

  String encode() => jsonEncode(toJson());
  static ChatMessage decode(String s) =>
      fromJson(Map<String, dynamic>.from(jsonDecode(s) as Map));
}

/// Local chat history in a Hive box. All operations are no-ops returning
/// empty when the box is not open (e.g. widget tests), so the UI never
/// crashes and never pretends history was saved when it was not:
/// [isAvailable] tells the UI which mode it is in.
class ChatHistory {
  static const boxName = 'chat_history';
  static const _key = 'messages_v1';
  static const maxMessages = 500;

  static bool get isAvailable => Hive.isBoxOpen(boxName);

  static List<ChatMessage> load() {
    if (!isAvailable) return [];
    try {
      final raw = Hive.box(boxName).get(_key);
      if (raw is! List) return [];
      return raw.map((e) => ChatMessage.decode(e.toString())).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(List<ChatMessage> messages) async {
    if (!isAvailable) return;
    final trimmed = messages.length > maxMessages
        ? messages.sublist(messages.length - maxMessages)
        : messages;
    await Hive.box(boxName).put(_key, trimmed.map((m) => m.encode()).toList());
  }

  static Future<void> clear() async {
    if (!isAvailable) return;
    await Hive.box(boxName).delete(_key);
  }
}
