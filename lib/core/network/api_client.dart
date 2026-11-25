import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const Duration _requestTimeout = Duration(seconds: 12);

  Future<Map<String, dynamic>> get(
      String path, {
        String? baseUrl,
        String? token,
        Map<String, String>? query,
      }) async {
    final uri = Uri.parse('${baseUrl ?? AppConfig.apiBaseUrl}$path').replace(
      queryParameters: query == null || query.isEmpty ? null : query,
    );
    try {
      final response = await _client
          .get(uri, headers: _headers(token))
          .timeout(_requestTimeout);
      return _decode(response);
    } on TimeoutException {
      throw ApiException('انتهت مهلة الاتصال بالخادم. تأكد أن السيرفر يعمل على ${AppConfig.apiBaseUrl}');
    } on SocketException {
      throw ApiException('تعذر الوصول إلى الخادم. تأكد من تشغيل السيرفر وأن العنوان ${AppConfig.apiBaseUrl} صحيح.');
    } on http.ClientException {
      throw ApiException('تعذر الاتصال بالخادم. حاول مرة أخرى.');
    } on FormatException {
      throw ApiException('استجابة الخادم غير صالحة.');
    }
  }

  Future<Map<String, dynamic>> post(
      String path, {
        String? baseUrl,
        String? token,
        Map<String, dynamic>? body,
      }) async {
    try {
      final response = await _client
          .post(
        Uri.parse('${baseUrl ?? AppConfig.apiBaseUrl}$path'),
        headers: _headers(token),
        body: jsonEncode(body ?? <String, dynamic>{}),
      )
          .timeout(_requestTimeout);
      return _decode(response);
    } on TimeoutException {
      throw ApiException('انتهت مهلة الاتصال بالخادم. تأكد أن السيرفر يعمل على ${AppConfig.apiBaseUrl}');
    } on SocketException {
      throw ApiException('تعذر الوصول إلى الخادم. تأكد من تشغيل السيرفر وأن العنوان ${AppConfig.apiBaseUrl} صحيح.');
    } on FormatException {
      throw ApiException('استجابة الخادم غير صالحة.');
    }
  }

  Future<Map<String, dynamic>> postWithImage(
      String path, {
        required String? token,
        required Map<String, dynamic> body,
        required File imageFile,
        String imageField = 'image_base64',
        String? baseUrl,
      }) async {
    final bytes = await imageFile.readAsBytes();
    final fullBody = Map<String, dynamic>.from(body)
      ..[imageField] = base64Encode(bytes);
    try {
      final response = await _client
          .post(
        Uri.parse('${baseUrl ?? AppConfig.apiBaseUrl}$path'),
        headers: _headers(token),
        body: jsonEncode(fullBody),
      )
          .timeout(_requestTimeout);
      return _decode(response);
    } on TimeoutException {
      throw ApiException('انتهت مهلة الاتصال بالخادم. تأكد أن السيرفر يعمل على ${AppConfig.apiBaseUrl}');
    } on SocketException {
      throw ApiException('تعذر الوصول إلى الخادم. تأكد من تشغيل السيرفر وأن العنوان ${AppConfig.apiBaseUrl} صحيح.');
    } on FormatException {
      throw ApiException('استجابة الخادم غير صالحة.');
    }
  }

  Map<String, String> _headers(String? token) => {
    'Content-Type': 'application/json',
    if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
  };

  Map<String, dynamic> _decode(http.Response response) {
    if (kDebugMode) {
      debugPrint('[ApiClient] ${response.request?.method} ${response.request?.url} => ${response.statusCode}');
    }
    if (response.body.isEmpty) {
      throw ApiException(
        'استجابة الخادم فارغة (status ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    final Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(response.body) as Map<String, dynamic>;
    } on FormatException {
      throw ApiException(
        'استجابة الخادم غير صالحة (status ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    } on TypeError {
      throw ApiException(
        'استجابة الخادم غير صالحة (status ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    if (response.statusCode >= 400 || decoded['success'] == false) {
      final message = (decoded['message'] ?? 'Request failed.').toString();
      final details = decoded['details'];
      if (details is String && details.trim().isNotEmpty && details.trim() != message.trim()) {
        throw ApiException('$message\n$details', statusCode: response.statusCode);
      }
      throw ApiException(message, statusCode: response.statusCode);
    }
    return decoded;
  }
}
