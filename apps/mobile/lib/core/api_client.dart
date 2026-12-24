import 'package:dio/dio.dart';
import 'secure_store.dart';

/// Talks to the user's self-hosted brain. The brain URL + API key are
/// entered on the connect screen and kept in secure storage.
class ApiClient {
  ApiClient._();
  static final instance = ApiClient._();

  Dio? _dio;
  String? _baseUrl;

  static String normalizeUrl(String url) {
    var u = url.trim();
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    return u;
  }

  Dio _buildDio(String baseUrl, String apiKey) {
    return Dio(BaseOptions(
      baseUrl: baseUrl,
      headers: {if (apiKey.isNotEmpty) 'X-API-Key': apiKey},
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 120),
    ));
  }

  Future<void> configureFromStorage() async {
    final url = await SecureStore.instance.readBackendUrl();
    final key = await SecureStore.instance.readApiKey() ?? '';
    if (url == null || url.isEmpty) {
      _dio = null;
      _baseUrl = null;
      return;
    }
    _baseUrl = normalizeUrl(url);
    _dio = _buildDio(_baseUrl!, key);
  }

  void configure(String baseUrl, String apiKey) {
    _baseUrl = normalizeUrl(baseUrl);
    _dio = _buildDio(_baseUrl!, apiKey);
  }

  bool get isConfigured => _dio != null;
  String? get baseUrl => _baseUrl;

  Dio get dio {
    final d = _dio;
    if (d == null) {
      throw StateError('API client not configured. Connect first.');
    }
    return d;
  }

  /// Probe a brain before saving it: /health must answer like a brain, and
  /// /providers must accept the key (when the brain has auth enabled).
  /// Returns the health payload; throws a user-readable [BrainException].
  Future<Map<String, dynamic>> testConnection(String baseUrl, String apiKey) async {
    final probe = _buildDio(normalizeUrl(baseUrl), apiKey);
    try {
      final health = await probe.get('/health');
      final data = health.data;
      if (data is! Map || data['service'] != 'brain-container-backend') {
        throw const BrainException(
          'That URL answered, but it does not look like a Brain Container brain. '
          'Check the URL and port (default 8000).',
        );
      }
      await probe.get('/providers');
      return Map<String, dynamic>.from(data);
    } on DioException catch (e) {
      throw BrainException(describeDioError(e, baseUrl));
    }
  }

  static String describeDioError(DioException e, String baseUrl) {
    final code = e.response?.statusCode;
    if (code == 401 || code == 403) {
      return 'The brain rejected the API key. It must match API_KEY in the '
          "brain's .env (leave it empty if the brain has no key set).";
    }
    if (code == 502) {
      final detail = e.response?.data is Map ? e.response!.data['detail'] : null;
      return 'Brain reached, but its model provider failed: ${detail ?? e.message}';
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.connectionError) {
      return 'Could not reach $baseUrl. Is the brain running '
          '(docker compose up), and is the phone on the same network? '
          'On a phone, localhost means the phone itself — use the '
          "computer's LAN IP, e.g. http://192.168.1.10:8000.";
    }
    if (code == 400 || code == 413) {
      final detail = e.response?.data is Map ? e.response!.data['detail'] : null;
      return detail?.toString() ?? 'The brain rejected that request (HTTP $code).';
    }
    if (code != null) {
      final detail = e.response?.data is Map ? e.response!.data['detail'] : null;
      return 'Brain returned HTTP $code${detail != null ? ': $detail' : ''}';
    }
    if (e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout) {
      return 'The brain took too long to answer. It may still be working — '
          'check the provider/model in Settings, then retry.';
    }
    return 'Request failed: ${e.message ?? e.type}';
  }

  void disconnect() {
    _dio = null;
    _baseUrl = null;
  }

  Future<Map<String, dynamic>> health() async {
    final res = await dio.get('/health');
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<List<dynamic>> listPlugins() async {
    final res = await dio.get('/plugins');
    return res.data as List<dynamic>;
  }

  /// Server-sourced config for Settings (provider/model/auth/RAG/features).
  Future<Map<String, dynamic>> config() async {
    final res = await dio.get('/config');
    return Map<String, dynamic>.from(res.data as Map);
  }

  /// Upload a document for RAG ingestion with real progress (0.0–1.0).
  Future<Map<String, dynamic>> uploadDocument(
    String path,
    String filename, {
    void Function(double progress)? onProgress,
  }) async {
    final form = FormData.fromMap({
      'file': await MultipartFile.fromFile(path, filename: filename),
    });
    final res = await dio.post(
      '/ingest',
      data: form,
      onSendProgress: (sent, total) {
        if (total > 0) onProgress?.call(sent / total);
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> query(String queryText, {String? collectionId}) async {
    final res = await dio.post('/query', data: {
      'query': queryText,
      if (collectionId != null) 'collection_id': collectionId,
    });
    return Map<String, dynamic>.from(res.data as Map);
  }
}

class BrainException implements Exception {
  const BrainException(this.message);
  final String message;
  @override
  String toString() => message;
}
