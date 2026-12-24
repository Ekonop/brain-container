import 'dart:convert';

import 'api_client.dart';

/// A scanned QR pairing payload served by the brain's authenticated
/// `GET /pairing` / `GET /pairing/qr.svg` endpoints.
/// Shape: {"type":"brain-container-pairing","version":1,
///         "backend_url":"http://192.168.1.10:8000","api_key":"..."}
class PairingPayload {
  const PairingPayload({required this.backendUrl, required this.apiKey});

  final String backendUrl;
  final String apiKey;

  /// Parse + validate a scanned string. Throws [BrainException] with a
  /// user-readable reason for anything that is not a pairing code.
  static PairingPayload parse(String raw) {
    Object? decoded;
    try {
      decoded = jsonDecode(raw.trim());
    } catch (_) {
      throw const BrainException(
        'That QR code is not a Brain Container pairing code. '
        'Show the QR from your brain (GET /pairing/qr.svg) and scan that.',
      );
    }
    if (decoded is! Map || decoded['type'] != 'brain-container-pairing') {
      throw const BrainException(
        'That QR code is not a Brain Container pairing code. '
        'Show the QR from your brain (GET /pairing/qr.svg) and scan that.',
      );
    }
    final url = decoded['backend_url']?.toString().trim() ?? '';
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      throw const BrainException(
        'The pairing code has an invalid brain URL. Set BRAIN_PUBLIC_URL '
        'on the brain to its LAN IP or tunnel URL and generate a new QR.',
      );
    }
    return PairingPayload(
      backendUrl: ApiClient.normalizeUrl(url),
      apiKey: decoded['api_key']?.toString() ?? '',
    );
  }
}
