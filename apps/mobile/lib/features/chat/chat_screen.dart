import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../../core/api_client.dart';
import '../../core/chat_history.dart';

export '../../core/chat_history.dart' show ChatMessage;

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();
  final _scrollCtrl = ScrollController();
  List<ChatMessage> _messages = [];
  bool _sending = false;
  bool? _brainOnline; // null = not checked yet
  String? _lastFailedQuestion;

  static const _suggestions = [
    'What can you do?',
    'Summarize my uploaded documents',
    'calculate 6*7',
  ];

  @override
  void initState() {
    super.initState();
    _messages = ChatHistory.load();
    _checkBrain();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom(jump: true));
  }

  Future<void> _checkBrain() async {
    if (!ApiClient.instance.isConfigured) {
      if (mounted) setState(() => _brainOnline = false);
      return;
    }
    try {
      await ApiClient.instance.health();
      if (mounted) setState(() => _brainOnline = true);
    } catch (_) {
      if (mounted) setState(() => _brainOnline = false);
    }
  }

  Future<void> _persist() => ChatHistory.save(_messages);

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _controller.text).trim();
    if (text.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _lastFailedQuestion = null;
      _messages = [..._messages, ChatMessage(role: 'user', content: text)];
      _controller.clear();
    });
    await _persist();
    _scrollToBottom();
    try {
      final res = await ApiClient.instance.query(text);
      final answer = res['answer']?.toString() ?? '';
      final tools =
          (res['tools_used'] as List?)?.map((e) => e.toString()).toList() ?? <String>[];
      final sources =
          (res['sources'] as List?)?.map((e) => e.toString()).toList() ?? <String>[];
      if (!mounted) return;
      setState(() {
        _brainOnline = true;
        _messages = [
          ..._messages,
          ChatMessage(role: 'assistant', content: answer, toolsUsed: tools, sources: sources),
        ];
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _brainOnline = false;
        _lastFailedQuestion = text;
        _messages = [
          ..._messages,
          ChatMessage(
            role: 'assistant',
            isError: true,
            content: e is DioException
                ? ApiClient.describeDioError(e, ApiClient.instance.baseUrl ?? '')
                : 'Error: $e',
          ),
        ];
      });
    } finally {
      await _persist();
      if (mounted) setState(() => _sending = false);
      _scrollToBottom();
    }
  }

  Future<void> _clearHistory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear chat history?'),
        content: const Text(
            'History is stored only on this device. Clearing it cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Clear')),
        ],
      ),
    );
    if (confirmed != true) return;
    await ChatHistory.clear();
    if (mounted) setState(() => _messages = []);
  }

  void _scrollToBottom({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      final target = _scrollCtrl.position.maxScrollExtent;
      if (jump) {
        _scrollCtrl.jumpTo(target);
      } else {
        _scrollCtrl.animateTo(target,
            duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Widget _emptyState(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.psychology_outlined, size: 44,
                color: theme.colorScheme.primary),
            const SizedBox(height: 14),
            Text('Ask your brain',
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(
              ChatHistory.isAvailable
                  ? 'History is saved on this device only.'
                  : 'History is kept for this session only.',
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: _suggestions
                  .map((s) => ActionChip(
                        label: Text(s),
                        onPressed: _sending ? null : () => _send(s),
                      ))
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bubble(BuildContext context, ChatMessage m) {
    final theme = Theme.of(context);
    final isUser = m.role == 'user';
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(12),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
        decoration: BoxDecoration(
          color: m.isError
              ? theme.colorScheme.errorContainer
              : isUser
                  ? theme.colorScheme.primaryContainer
                  : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (m.toolsUsed.isNotEmpty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: m.toolsUsed
                    .map((t) => Chip(
                          label: Text(t, style: const TextStyle(fontSize: 11)),
                          visualDensity: VisualDensity.compact,
                          avatar: const Icon(Icons.build, size: 14),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 6),
            ],
            isUser || m.isError ? Text(m.content) : MarkdownBody(data: m.content),
            if (m.sources.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Sources: ${m.sources.join(", ")}',
                  style: TextStyle(
                      fontSize: 11, color: theme.colorScheme.onSurfaceVariant)),
            ],
            if (m.isError && _lastFailedQuestion != null) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _sending ? null : () => _send(_lastFailedQuestion),
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Retry'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chat'),
        actions: [
          if (_messages.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Clear history',
              onPressed: _clearHistory,
            ),
        ],
      ),
      body: Column(
        children: [
          if (_brainOnline == false)
            MaterialBanner(
              leading: const Icon(Icons.cloud_off_outlined),
              content: Text(
                'Brain unreachable at ${ApiClient.instance.baseUrl ?? '—'}. '
                'Is it running (docker compose up) and on the same network?',
              ),
              actions: [
                TextButton(onPressed: _checkBrain, child: const Text('Retry')),
              ],
            ),
          Expanded(
            child: _messages.isEmpty && !_sending
                ? _emptyState(context)
                : ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.all(12),
                    itemCount: _messages.length + (_sending ? 1 : 0),
                    itemBuilder: (context, i) {
                      if (i == _messages.length) {
                        return Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(
                                  width: 16, height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                                const SizedBox(width: 10),
                                Text('Brain is thinking…',
                                    style: TextStyle(
                                        color: theme.colorScheme.onSurfaceVariant)),
                              ],
                            ),
                          ),
                        );
                      }
                      return _bubble(context, _messages[i]);
                    },
                  ),
          ),
          const Divider(height: 1),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      decoration: const InputDecoration(hintText: 'Ask something...'),
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : () => _send(),
                    icon: const Icon(Icons.send),
                    tooltip: 'Send',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
