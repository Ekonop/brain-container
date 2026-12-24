import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../core/api_client.dart';

class CollectionsScreen extends StatefulWidget {
  const CollectionsScreen({super.key});

  @override
  State<CollectionsScreen> createState() => _CollectionsScreenState();
}

class _CollectionsScreenState extends State<CollectionsScreen> {
  static const boxName = 'offline_upload_queue';

  bool _uploading = false;
  double? _progress;
  String? _uploadingName;
  String? _error;
  String? _lastResult;

  Box? get _box => Hive.isBoxOpen(boxName) ? Hive.box(boxName) : null;

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _pickAndUpload() async {
    if (_uploading) return;
    final files = await FilePicker.pickFiles();
    if (files.isEmpty) return;
    final file = files.single;
    final path = file.path;
    if (path == null) {
      _snack('Could not read that file (no local path). Try another file.');
      return;
    }
    setState(() {
      _uploading = true;
      _progress = 0;
      _uploadingName = file.name;
      _error = null;
      _lastResult = null;
    });
    try {
      final res = await ApiClient.instance.uploadDocument(
        path,
        file.name,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (!mounted) return;
      setState(() => _lastResult =
          'Ingested ${file.name} — ${res['chunks'] ?? 0} chunk(s) indexed. '
          'Ask about it in Chat; answers cite the source.');
    } catch (e) {
      final message = e is DioException
          ? ApiClient.describeDioError(e, ApiClient.instance.baseUrl ?? '')
          : e.toString();
      // Queue for retry only when it looks like connectivity, not rejection:
      // a 4xx (empty/oversized/wrong key) will fail again identically.
      final code = e is DioException ? e.response?.statusCode : null;
      final queueable = code == null || code >= 500;
      if (queueable && _box != null) {
        await _box!.add({
          'path': path,
          'name': file.name,
          'ts': DateTime.now().toIso8601String(),
        });
      }
      if (!mounted) return;
      setState(() => _error = queueable
          ? '$message\nQueued locally — tap "Sync offline queue" when the brain is back.'
          : message);
    } finally {
      if (mounted) {
        setState(() {
          _uploading = false;
          _progress = null;
          _uploadingName = null;
        });
      }
    }
  }

  Future<void> _syncQueue() async {
    final box = _box;
    if (box == null || box.isEmpty) {
      _snack('Queue empty.');
      return;
    }
    if (_uploading) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    var synced = 0;
    var dropped = 0;
    String? lastError;
    for (final k in box.keys.toList()) {
      final item = Map<String, dynamic>.from(box.get(k) as Map);
      final path = item['path'] as String?;
      if (path == null || !File(path).existsSync()) {
        await box.delete(k);
        dropped++;
        continue;
      }
      try {
        await ApiClient.instance
            .uploadDocument(path, item['name']?.toString() ?? 'file');
        await box.delete(k);
        synced++;
      } catch (e) {
        lastError = e is DioException
            ? ApiClient.describeDioError(e, ApiClient.instance.baseUrl ?? '')
            : e.toString();
      }
    }
    if (!mounted) return;
    setState(() {
      _uploading = false;
      _lastResult = 'Synced $synced item(s)'
          '${dropped > 0 ? ', dropped $dropped missing file(s)' : ''}.';
      _error = lastError;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final box = _box;
    return Scaffold(
      appBar: AppBar(title: const Text('Collections')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Upload documents (text/markdown/code) to your brain. They are '
              'indexed there for cited answers — they never go to the developer.',
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _uploading ? null : _pickAndUpload,
              icon: const Icon(Icons.upload_file),
              label: Text(_uploading ? 'Uploading…' : 'Pick & upload file'),
            ),
            if (_uploading && _progress != null) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(value: _progress),
              const SizedBox(height: 6),
              Text(
                '${_uploadingName ?? 'File'} — ${(_progress! * 100).toStringAsFixed(0)}%',
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _uploading ? null : _syncQueue,
              icon: const Icon(Icons.sync),
              label: const Text('Sync offline queue'),
            ),
            if (_lastResult != null) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    Icon(Icons.check_circle_outline,
                        color: theme.colorScheme.primary, size: 20),
                    const SizedBox(width: 10),
                    Expanded(child: Text(_lastResult!)),
                  ]),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Card(
                color: theme.colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.error_outline,
                          color: theme.colorScheme.onErrorContainer, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(_error!,
                            style: TextStyle(
                                color: theme.colorScheme.onErrorContainer)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),
            Text('Offline queue', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Expanded(
              child: box == null
                  ? const Text('Local queue unavailable in this session.')
                  : ValueListenableBuilder(
                      valueListenable: box.listenable(),
                      builder: (context, Box b, _) {
                        if (b.isEmpty) {
                          return Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.inbox_outlined, size: 36,
                                    color: theme.colorScheme.onSurfaceVariant),
                                const SizedBox(height: 8),
                                Text('No queued uploads.',
                                    style: TextStyle(
                                        color: theme.colorScheme.onSurfaceVariant)),
                              ],
                            ),
                          );
                        }
                        return ListView.builder(
                          itemCount: b.length,
                          itemBuilder: (context, i) {
                            final item =
                                Map<String, dynamic>.from(b.getAt(i) as Map);
                            return ListTile(
                              dense: true,
                              leading: const Icon(Icons.description_outlined),
                              title: Text(item['name']?.toString() ?? 'file'),
                              subtitle: Text(item['ts']?.toString() ?? ''),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline),
                                tooltip: 'Remove from queue',
                                onPressed: () => b.deleteAt(i),
                              ),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
