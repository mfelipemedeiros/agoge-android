import 'dart:convert';

import 'package:http/http.dart' as http;

class CatalogException implements Exception {
  CatalogException(this.message);
  final String message;
  @override
  String toString() => 'CatalogException: $message';
}

/// Cliente paginado da API wger (`/exerciseinfo/`), com retry em 429/5xx.
class WgerClient {
  WgerClient({
    http.Client? client,
    this.baseUrl = 'https://wger.de/api/v2/exerciseinfo/',
    this.pageSize = 100,
    this.maxRetries = 3,
    this.retryDelay = const Duration(seconds: 2),
    this.pageDelay = const Duration(milliseconds: 300),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final String baseUrl;
  final int pageSize;
  final int maxRetries;
  final Duration retryDelay;

  /// Pausa entre páginas para respeitar o rate limit.
  final Duration pageDelay;

  /// Emite cada página (lista de itens JSON) seguindo o campo `next`.
  Stream<List<Map<String, dynamic>>> fetchPages() async* {
    Uri? next = Uri.parse('$baseUrl?limit=$pageSize&format=json');
    while (next != null) {
      final data = await _getJson(next);
      yield (data['results'] as List).cast<Map<String, dynamic>>();
      final n = data['next'] as String?;
      next = n == null ? null : Uri.parse(n);
      if (next != null && pageDelay > Duration.zero) {
        await Future<void>.delayed(pageDelay);
      }
    }
  }

  Future<Map<String, dynamic>> _getJson(Uri url) async {
    for (var attempt = 0;; attempt++) {
      http.Response res;
      try {
        res = await _client.get(url);
      } catch (e) {
        if (attempt >= maxRetries) throw CatalogException('Falha de rede: $e');
        await Future<void>.delayed(retryDelay * (attempt + 1));
        continue;
      }
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      }
      final retryable = res.statusCode == 429 || res.statusCode >= 500;
      if (!retryable || attempt >= maxRetries) {
        throw CatalogException('HTTP ${res.statusCode} em $url');
      }
      await Future<void>.delayed(retryDelay * (attempt + 1));
    }
  }
}
