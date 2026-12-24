import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/pairing.dart';
import '../../core/secure_store.dart';
import '../home/home_shell.dart';
import 'qr_scan_screen.dart';

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _urlCtrl = TextEditingController();
  final _keyCtrl = TextEditingController();
  bool _loading = false;
  bool _showKey = false;
  String? _error;
  String? _status;

  Future<void> _connectWith(String url, String key) async {
    setState(() {
      _loading = true;
      _error = null;
      _status = 'Checking your brain…';
    });
    try {
      final uri = Uri.tryParse(url);
      if (uri == null ||
          !(uri.scheme == 'http' || uri.scheme == 'https') ||
          uri.host.isEmpty) {
        throw const BrainException(
            'Enter the brain URL, e.g. http://192.168.1.10:8000 (LAN) or your tunnel URL.');
      }
      // Probe first: only save a connection that actually works.
      final health = await ApiClient.instance.testConnection(url, key);
      await SecureStore.instance.saveConnection(backendUrl: url, apiKey: key);
      ApiClient.instance.configure(url, key);
      if (!mounted) return;
      final provider = health['llm_provider']?.toString() ?? 'unknown';
      final model = health['model']?.toString() ?? '';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Connected — provider: $provider${model.isEmpty ? '' : ' · $model'}'),
      ));
      Navigator.of(context)
          .pushReplacement(MaterialPageRoute(builder: (_) => const HomeShell()));
    } catch (e) {
      if (mounted) {
        setState(() => _error = e is BrainException ? e.message : e.toString());
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _status = null;
        });
      }
    }
  }

  Future<void> _scanQr() async {
    final payload = await Navigator.of(context).push<PairingPayload>(
      MaterialPageRoute(builder: (_) => const QrScanScreen()),
    );
    if (payload == null || !mounted) return;
    _urlCtrl.text = payload.backendUrl;
    _keyCtrl.text = payload.apiKey;
    await _connectWith(payload.backendUrl, payload.apiKey);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _keyCtrl.dispose();
    super.dispose();
  }

  Widget _step(int n, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 11,
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              child: Text('$n', style: const TextStyle(fontSize: 11)),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(text)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Connect to Brain Container')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('Your brain, your container',
              style: theme.textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(
            'This app is only a client. Chats and documents go to the brain '
            'you run — nothing is collected by the developer.',
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 20),
          _step(1, 'Start the brain: docker compose up --build (mock provider works with no model or key).'),
          _step(2, 'On the same Wi-Fi, use the computer\'s LAN IP. Away from home, use a tunnel URL (e.g. Cloudflare Tunnel). On a phone, localhost is the phone itself.'),
          _step(3, 'Enter the URL and the API_KEY from the brain\'s .env — or scan its pairing QR.'),
          const SizedBox(height: 20),
          TextField(
            controller: _urlCtrl,
            decoration: const InputDecoration(
              labelText: 'Backend URL',
              hintText: 'http://192.168.1.10:8000',
            ),
            keyboardType: TextInputType.url,
            autocorrect: false,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _keyCtrl,
            decoration: InputDecoration(
              labelText: 'API Key (X-API-Key)',
              hintText: 'Leave empty if the brain has no API_KEY set',
              suffixIcon: IconButton(
                icon: Icon(_showKey ? Icons.visibility_off : Icons.visibility),
                tooltip: _showKey ? 'Hide key' : 'Show key',
                onPressed: () => setState(() => _showKey = !_showKey),
              ),
            ),
            obscureText: !_showKey,
            autocorrect: false,
            onSubmitted: (_) =>
                _connectWith(_urlCtrl.text.trim(), _keyCtrl.text.trim()),
          ),
          const SizedBox(height: 16),
          if (_error != null)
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
          if (_error != null) const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _loading
                ? null
                : () => _connectWith(_urlCtrl.text.trim(), _keyCtrl.text.trim()),
            icon: _loading
                ? const SizedBox(
                    width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.link),
            label: Text(_loading ? (_status ?? 'Connecting…') : 'Connect'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _loading ? null : _scanQr,
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Scan QR Code'),
          ),
          const SizedBox(height: 16),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('How do I show the pairing QR?'),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'From a device you already trust, open '
                  'http://<brain>:8000/pairing/qr.svg with your X-API-Key '
                  'header (or curl it and open the SVG). Set '
                  'BRAIN_PUBLIC_URL in the brain\'s .env to the LAN IP or '
                  'tunnel URL your phone should use. The QR contains your '
                  'API key — anyone who scans it can use your brain, so '
                  'don\'t share screenshots of it.',
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
