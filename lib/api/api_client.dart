import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../app_config.dart';

class ApiClient {
  ApiClient() {
    dio = Dio(
      BaseOptions(
        baseUrl: AppConfig.phpAppBaseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
        sendTimeout: const Duration(seconds: 15),
        headers: const {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
        followRedirects: true,
      ),
    );

    if (kIsWeb) {
      dio.options.extra['withCredentials'] = true;
    } else {
      _cookieJar = CookieJar();
      dio.interceptors.add(CookieManager(_cookieJar!));
    }
  }

  late final Dio dio;
  CookieJar? _cookieJar;

  Future<void> clearCookies() async {
    final jar = _cookieJar;
    if (jar == null) return;
    await jar.deleteAll();
  }

  Future<Map<String, dynamic>> postJson(
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final response = await dio.post(
      path,
      data: body ?? const <String, dynamic>{},
    );
    return _asJsonMap(response);
  }

  Future<Map<String, dynamic>> putJson(
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final response = await dio.put(
      path,
      data: body ?? const <String, dynamic>{},
    );
    return _asJsonMap(response);
  }

  Future<Map<String, dynamic>> deleteJson(
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final response = await dio.delete(
      path,
      data: body ?? const <String, dynamic>{},
    );
    return _asJsonMap(response);
  }

  Future<List<dynamic>> getJsonList(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    final response = await dio.get(path, queryParameters: query);
    final data = response.data;
    if (data is String && _looksLikeHtml(data)) {
      throw ApiAuthRequiredException('Authentication required');
    }
    if (data is List) return data;
    throw ApiException('Expected list JSON from $path');
  }

  Future<Map<String, dynamic>> getJsonMap(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    final response = await dio.get(path, queryParameters: query);
    return _asJsonMap(response);
  }

  Map<String, dynamic> _asJsonMap(Response response) {
    final data = response.data;
    if (data is String && _looksLikeHtml(data)) {
      throw ApiAuthRequiredException('Authentication required');
    }
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return data.cast<String, dynamic>();
    throw ApiException('Expected object JSON but got ${data.runtimeType}');
  }

  bool _looksLikeHtml(String s) {
    final t = s.trimLeft();
    final lower = t.length > 200
        ? t.substring(0, 200).toLowerCase()
        : t.toLowerCase();
    return lower.startsWith('<!doctype html') ||
        lower.startsWith('<html') ||
        lower.contains('<head') ||
        lower.contains('<body');
  }
}

class ApiException implements Exception {
  ApiException(this.message);
  final String message;

  @override
  String toString() => 'ApiException: $message';
}

class ApiAuthRequiredException extends ApiException {
  ApiAuthRequiredException(super.message);
}
