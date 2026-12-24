import 'package:brain_container_mobile/core/api_client.dart';
import 'package:brain_container_mobile/core/pairing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses a valid pairing payload', () {
    final p = PairingPayload.parse(
        '{"type":"brain-container-pairing","version":1,'
        '"backend_url":"http://192.168.1.10:8000/","api_key":"abc"}');
    expect(p.backendUrl, 'http://192.168.1.10:8000');
    expect(p.apiKey, 'abc');
  });

  test('empty api_key is allowed (auth-off brain)', () {
    final p = PairingPayload.parse(
        '{"type":"brain-container-pairing","version":1,'
        '"backend_url":"https://brain.example.com","api_key":""}');
    expect(p.apiKey, '');
  });

  test('rejects non-pairing QR codes', () {
    expect(() => PairingPayload.parse('https://example.com'),
        throwsA(isA<BrainException>()));
    expect(() => PairingPayload.parse('{"type":"other"}'),
        throwsA(isA<BrainException>()));
  });

  test('rejects invalid brain URL in payload', () {
    expect(
        () => PairingPayload.parse(
            '{"type":"brain-container-pairing","backend_url":"ftp://x","api_key":""}'),
        throwsA(isA<BrainException>()));
  });
}
