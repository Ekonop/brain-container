import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/chat_history.dart';
import '../../core/secure_store.dart';
import '../connect/connect_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String? _url;
  List<dynamic> _plugins = [];
  Map<String, dynamic>? _config;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      _url = await SecureStore.instance.readBackendUrl();
    } catch (_) {
      _url = ApiClient.instance.baseUrl;
    }
    try {
      _config = await ApiClient.instance.config();
      _plugins = await ApiClient.instance.listPlugins();
      _error = null;
    } catch (e) {
      _error = e is DioException
          ? ApiClient.describeDioError(e, ApiClient.instance.baseUrl ?? '')
          : e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _disconnect() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Disconnect from this brain?'),
        content: const Text(
            'The saved URL and API key are removed from this device. '
            'Chat history on this device is kept unless you clear it.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Disconnect')),
        ],
      ),
    );
    if (confirmed != true) return;
    await SecureStore.instance.clear();
    ApiClient.instance.disconnect();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const ConnectScreen()), (_) => false);
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 130,
              child: Text(label,
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ),
            Expanded(child: Text(value)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = _config;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Connection', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (_loading && c == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            _row('Brain URL', _url ?? ApiClient.instance.baseUrl ?? 'Not set'),
            _row('Status', _error != null ? 'Unreachable' : 'Connected'),
            if (c != null) ...[
              _row('Provider', '${c['llm_provider'] ?? 'unknown'}'),
              _row('Model', '${c['model'] ?? 'unknown'}'),
              _row('Auth',
                  c['auth_enabled'] == true ? 'API key required' : 'Off (local demo)'),
              _row('RAG store', '${c['rag_backend'] ?? 'unknown'}'),
              _row('Web search',
                  c['web_search_enabled'] == true ? 'On (SearXNG)' : 'Off'),
              _row('Brain version', '${c['version'] ?? 'unknown'}'),
              if (c['provider_error'] != null)
                _row('Provider error', '${c['provider_error']}'),
            ],
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Card(
              color: theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_error!,
                    style: TextStyle(color: theme.colorScheme.onErrorContainer)),
              ),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton.tonal(
            onPressed: _loading ? null : _load,
            child: Text(_loading ? 'Refreshing…' : 'Refresh'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _disconnect, child: const Text('Disconnect')),
          const SizedBox(height: 28),
          Text('On this device', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            ChatHistory.isAvailable
                ? 'Chat history is saved locally on this device only.'
                : 'Chat history is kept for this session only.',
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              await ChatHistory.clear();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Chat history cleared.')));
            },
            icon: const Icon(Icons.delete_outline),
            label: const Text('Clear chat history'),
          ),
          const SizedBox(height: 28),
          Text('Plugins on your brain', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (_plugins.isEmpty && !_loading)
            Text('No plugin info — is the brain reachable?',
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
          ..._plugins.map((p) {
            final m = Map<String, dynamic>.from(p as Map);
            final enabled = m['enabled'] == true;
            return ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(m['name']?.toString() ?? ''),
              subtitle: Text(m['description']?.toString() ?? ''),
              trailing: Icon(
                enabled ? Icons.check_circle : Icons.cancel_outlined,
                color: enabled
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
            );
          }),
          const SizedBox(height: 28),
          Text('About', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Brain Container 0.2.0 — a client for your self-hosted brain. '
            'No accounts, no analytics, no ads. Your chats and documents go '
            'to your brain and the provider you configured there.',
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
