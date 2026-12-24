import 'package:brain_container_mobile/core/chat_history.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ChatMessage round-trips through JSON', () {
    final m = ChatMessage(
      role: 'assistant',
      content: 'hello **world**',
      toolsUsed: const ['rag_retrieval'],
      sources: const ['notes.txt'],
    );
    final back = ChatMessage.decode(m.encode());
    expect(back.role, 'assistant');
    expect(back.content, 'hello **world**');
    expect(back.toolsUsed, ['rag_retrieval']);
    expect(back.sources, ['notes.txt']);
    expect(back.isError, isFalse);
  });

  test('history is unavailable (not fake) when box is closed', () {
    expect(ChatHistory.isAvailable, isFalse);
    expect(ChatHistory.load(), isEmpty);
  });
}
