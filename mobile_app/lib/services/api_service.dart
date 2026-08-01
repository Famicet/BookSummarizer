import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;

class ConnectionTestResult {
  final bool isConnected;
  final String workingUrl;
  final String errorMessage;

  ConnectionTestResult({
    required this.isConnected,
    required this.workingUrl,
    this.errorMessage = '',
  });
}

class ApiService {
  final String baseUrl;

  ApiService({required this.baseUrl});

  /// Normalize URL: add scheme if missing, strip trailing slashes.
  static String normalizeUrl(String url) {
    var trimmed = url.trim();
    if (trimmed.isEmpty) return trimmed;
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'http://$trimmed';
    }
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  // ── Connection test ──────────────────────────────────────────────────────────

  static Future<ConnectionTestResult> testConnectionDetailed(
      String rawBaseUrl) async {
    final baseUrl = normalizeUrl(rawBaseUrl);
    if (baseUrl.isEmpty) {
      return ConnectionTestResult(
          isConnected: false, workingUrl: rawBaseUrl, errorMessage: 'URL is empty');
    }

    final candidates = <String>[baseUrl];
    if (!baseUrl.contains(':8000') && !baseUrl.split('://').last.contains(':')) {
      candidates.add('$baseUrl:8000');
    }
    if (!baseUrl.contains('10.0.2.2')) {
      candidates.add('http://10.0.2.2:8000');
    }

    String lastError = 'Unable to reach backend';
    for (final host in candidates) {
      for (final endpoint in ['$host/api/', '$host/api', '$host/']) {
        try {
          final response = await http
              .get(Uri.parse(endpoint))
              .timeout(const Duration(seconds: 5));
          if (response.statusCode == 200) {
            return ConnectionTestResult(isConnected: true, workingUrl: host);
          }
          lastError = 'HTTP ${response.statusCode} from $endpoint';
        } catch (e) {
          lastError = '$e';
        }
      }
    }
    return ConnectionTestResult(
        isConnected: false, workingUrl: baseUrl, errorMessage: lastError);
  }

  static Future<bool> testConnection(String rawBaseUrl) async {
    final result = await testConnectionDetailed(rawBaseUrl);
    return result.isConnected;
  }

  // ── Models ───────────────────────────────────────────────────────────────────

  static Future<List<dynamic>> getModels(String rawBaseUrl) async {
    final baseUrl = normalizeUrl(rawBaseUrl);
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/api/settings/models'))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        return data['models'] as List<dynamic>? ?? [];
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  // ── Series ───────────────────────────────────────────────────────────────────

  static Future<List<dynamic>> getSeries(String rawBaseUrl) async {
    final baseUrl = normalizeUrl(rawBaseUrl);
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/api/series'))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        return json.decode(response.body) as List<dynamic>;
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  static Future<dynamic> createSeries(
      String rawBaseUrl, String name) async {
    final baseUrl = normalizeUrl(rawBaseUrl);
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/api/series'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode({'name': name}),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200 || response.statusCode == 201) {
        return json.decode(response.body);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  // ── Books ────────────────────────────────────────────────────────────────────

  static Future<List<dynamic>> getSeriesBooks(
      String rawBaseUrl, int seriesId) async {
    final baseUrl = normalizeUrl(rawBaseUrl);
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/api/series/$seriesId/books'))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        return json.decode(response.body) as List<dynamic>;
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  static Future<dynamic> getBookDetails(
      String rawBaseUrl, int bookId) async {
    final baseUrl = normalizeUrl(rawBaseUrl);
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/api/books/$bookId'))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        return json.decode(response.body);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> processBook(String rawBaseUrl, int bookId) async {
    final baseUrl = normalizeUrl(rawBaseUrl);
    try {
      final response = await http
          .post(Uri.parse('$baseUrl/api/books/$bookId/process'))
          .timeout(const Duration(seconds: 15));
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  static Future<dynamic> uploadBook(
      String rawBaseUrl, int seriesId, int bookNumber, Uint8List fileBytes,
      {String filename = 'book.epub'}) async {
    final baseUrl = normalizeUrl(rawBaseUrl);
    try {
      final request =
          http.MultipartRequest('POST', Uri.parse('$baseUrl/api/books/upload'));
      request.fields['series_id'] = seriesId.toString();
      request.fields['book_number'] = bookNumber.toString();
      request.files.add(http.MultipartFile.fromBytes('file', fileBytes,
          filename: filename));

      final streamed = await request.send().timeout(const Duration(seconds: 60));
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return json.decode(response.body);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  // ── Recap ────────────────────────────────────────────────────────────────────

  /// Returns the recap_text string, or null on failure.
  static Future<String?> getRecap(
      String rawBaseUrl, int seriesId, int upToBookNumber) async {
    final baseUrl = normalizeUrl(rawBaseUrl);
    try {
      final uri = Uri.parse('$baseUrl/api/recap').replace(queryParameters: {
        'series_id': '$seriesId',
        'up_to_book_number': '$upToBookNumber',
      });
      final response = await http
          .get(uri)
          .timeout(const Duration(seconds: 300));
      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        return data['recap_text'] as String?;
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}