import 'dart:convert';
import 'customer_demo.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api_endpoint_manager.dart';
import 'strings.dart';

class ApiException implements Exception {
  const ApiException(
    this.message, {
    this.fields = const {},
    this.statusCode,
    this.code,
  });
  final String message;
  final Map<String, dynamic> fields;
  final int? statusCode;
  final String? code;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({
    Dio? dio,
    FlutterSecureStorage? storage,
    String? baseUrl,
    ApiEndpointManager? endpointManager,
    this.onPricingData,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _endpointManager =
           endpointManager ?? ApiEndpointManager(configuredEndpoint: baseUrl),
       _dio =
           dio ??
           Dio(
             BaseOptions(
               followRedirects: false,
               connectTimeout: const Duration(seconds: 6),
               receiveTimeout: const Duration(seconds: 20),
               headers: {'Accept': 'application/json'},
             ),
           ) {
    if (dio == null) _dio.options.baseUrl = _endpointManager.endpoint;
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          options.headers['X-Darmalton-Channel'] = 'mobile';
          // The owned Cart is the fulfillment authority. Its GET discovers a
          // changed branch instead of being rejected by our previous scope.
          final cartBootstrap =
              options.method == 'GET' && options.path == '/cart/';
          if (cartBootstrap || pricingBranchId == null) {
            options.headers.remove('X-Darmalton-Branch');
          } else {
            options.headers['X-Darmalton-Branch'] = pricingBranchId;
          }
          options.extra.putIfAbsent('_authGeneration', () => _authGeneration);
          String? token;
          try {
            if (shouldAttachAuthorization(options)) {
              token = await _storage.read(key: 'access_token');
              // A signed-out installation has no session for Django to restore.
              // Preserve refresh-only sessions so Django can authorize rotation.
              if (options.method == 'GET' &&
                  options.path == '/auth/me/' &&
                  token == null &&
                  await _storage.read(key: 'refresh_token') == null) {
                if (!handler.isCompleted) {
                  handler.reject(
                    DioException.badResponse(
                      statusCode: 401,
                      requestOptions: options,
                      response: Response<void>(
                        requestOptions: options,
                        statusCode: 401,
                      ),
                    ),
                  );
                }
                return;
              }
            }
            // A release endpoint is fixed. The request itself establishes reachability.
            options.baseUrl = _endpointManager.developmentMode
                ? await _endpointManager.ensureResolved()
                : _endpointManager.endpoint;
          } catch (error, stack) {
            if (!handler.isCompleted) {
              handler.reject(
                DioException(
                  requestOptions: options,
                  error: error,
                  stackTrace: stack,
                ),
              );
            }
            return;
          }
          if (handler.isCompleted) return;
          if (options.extra['_authGeneration'] != _authGeneration) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.cancel,
              ),
            );
            return;
          }
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          if (error.response?.statusCode == 401 &&
              shouldAttachAuthorization(error.requestOptions) &&
              !error.requestOptions.extra.containsKey('retried')) {
            if (error.requestOptions.extra['_authGeneration'] ==
                _authGeneration) {
              try {
                final token = await _refreshAccessToken(
                  _authGeneration,
                  error.requestOptions.headers['Authorization'] as String?,
                );
                if (token != null) {
                  final request = error.requestOptions;
                  request.extra['retried'] = true;
                  request.headers['Authorization'] = 'Bearer $token';
                  return handler.resolve(await _dio.fetch(request));
                }
              } on DioException catch (refreshError) {
                return handler.next(refreshError);
              }
            }
          }
          if (error.type == DioExceptionType.connectionError ||
              error.type == DioExceptionType.receiveTimeout ||
              error.type == DioExceptionType.connectionTimeout) {
            _endpointManager.markRequestFailure();
          }
          handler.next(error);
        },
        onResponse: (response, handler) {
          _endpointManager.markRequestSuccess();
          if (response.requestOptions.extra['_authGeneration'] ==
              _authGeneration) {
            onPricingData?.call(response.data);
          }
          handler.next(response);
        },
      ),
    );
  }

  final Dio _dio;
  final void Function(Object?)? onPricingData;
  String? pricingBranchId;
  final FlutterSecureStorage _storage;
  final ApiEndpointManager _endpointManager;
  int _authGeneration = 0, _refreshGeneration = -1;
  Future<String?>? _refreshingTokens;
  Future<void> _tokenWrites = Future<void>.value();

  Future<void> _serializeTokenWrite(Future<void> Function() write) {
    final task = _tokenWrites.then((_) => write());
    _tokenWrites = task.catchError((Object _) {});
    return task;
  }

  Future<String?> _refreshAccessToken(int generation, String? rejected) {
    final current = _refreshingTokens;
    if (current != null && _refreshGeneration == generation) return current;
    late final Future<String?> task;
    task = _performTokenRefresh(generation, rejected).whenComplete(() {
      if (identical(_refreshingTokens, task)) _refreshingTokens = null;
    });
    _refreshGeneration = generation;
    return _refreshingTokens = task;
  }

  Future<String?> _performTokenRefresh(int generation, String? rejected) async {
    final refresh = await _storage.read(key: 'refresh_token');
    if (generation != _authGeneration || refresh == null) return null;
    final access = await _storage.read(key: 'access_token');
    // A late 401 may belong to a token that another request already rotated.
    if (access != null && rejected != null && rejected != 'Bearer $access') {
      return access;
    }
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/auth/refresh/',
        data: {'refresh': refresh},
        options: Options(
          extra: {
            'retried': true,
            'skipAuthorization': true,
            '_authGeneration': generation,
          },
        ),
      );
      // Logout or account switching must win over a delayed refresh response.
      if (generation != _authGeneration) return null;
      await _writeTokens(response.data!);
      if (generation != _authGeneration) return null;
      return response.data!['access'] as String;
    } on DioException catch (error) {
      if (generation == _authGeneration &&
          {401, 403}.contains(error.response?.statusCode)) {
        await clearTokens();
      }
      rethrow;
    }
  }

  static String normalizeApiBaseUrl(String value) {
    return ApiEndpointManager.normalizeApiBaseUrl(value);
  }

  static bool shouldAttachAuthorization(RequestOptions options) {
    return options.extra['skipAuthorization'] != true;
  }

  // Only concurrent public reads can share a response. Invalidate the scope
  // on auth/branch/endpoint changes. Never reuse an earlier successful quote.
  final _pendingReads = <String, Future<Response<dynamic>>>{};

  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    bool skipAuthorization = false,
  }) {
    if (!skipAuthorization ||
        !(path.startsWith('/medicines/') ||
            path == '/categories/' ||
            path == '/manufacturers/' ||
            path.startsWith('/cms/') ||
            path == '/health/')) {
      return _get<T>(path, query, skipAuthorization);
    }
    final fields = query?.keys.toList() ?? <String>[];
    fields.sort();
    final key = jsonEncode([
      _endpointManager.endpoint,
      pricingBranchId,
      _authGeneration,
      T.toString(),
      path,
      for (final k in fields) [k, query![k]],
    ]);
    final pending = _pendingReads[key];
    if (pending is Future<Response<T>>) return pending;
    final future = _get<T>(path, query, true).whenComplete(() {
      _pendingReads.remove(key);
    });
    _pendingReads[key] = future;
    return future;
  }

  Future<Response<T>> _get<T>(
    String path,
    Map<String, dynamic>? query,
    bool public,
  ) async {
    try {
      return await _dio.get<T>(
        path,
        queryParameters: query,
        options: Options(
          receiveTimeout: path == '/health/'
              ? const Duration(seconds: 4)
              : public || path == '/auth/me/'
              ? const Duration(seconds: 10)
              : null,
          extra: {if (public) 'skipAuthorization': true},
        ),
      );
    } on DioException catch (error) {
      throw _mapError(error);
    }
  }

  Future<Response<T>> post<T>(String path, {Object? data}) async {
    try {
      final publicAuthentication = {
        '/auth/login/',
        '/auth/register/',
        '/auth/google/',
        '/auth/google/challenge/',
        '/auth/email/request/',
        '/auth/email/confirm/',
      }.contains(path);
      return await _dio.post<T>(
        path,
        data: data,
        options: publicAuthentication
            ? Options(extra: {'skipAuthorization': true, 'retried': true})
            : null,
      );
    } on DioException catch (error) {
      throw _mapError(error);
    }
  }

  Future<Response<T>> postFile<T>(
    String path, {
    required String filePath,
    required String filename,
    required Map<String, String> fields,
    ProgressCallback? onSendProgress,
  }) async {
    final extension = filename.toLowerCase().split('.').last;
    final contentType = switch (extension) {
      'jpg' || 'jpeg' => DioMediaType('image', 'jpeg'),
      'png' => DioMediaType('image', 'png'),
      'pdf' => DioMediaType('application', 'pdf'),
      _ => DioMediaType('application', 'octet-stream'),
    };
    try {
      final form = FormData.fromMap({
        ...fields,
        'document': await MultipartFile.fromFile(
          filePath,
          filename: filename,
          contentType: contentType,
        ),
      });
      return await _dio.post<T>(
        path,
        data: form,
        onSendProgress: onSendProgress,
      );
    } on DioException catch (error) {
      throw _mapError(error);
    }
  }

  /// Authenticated user-selected attachment; never accept an API-provided URL.
  Future<List<int>> privateDocument(String path) async {
    if (!RegExp(
      r'^/(auth/me/avatar|prescriptions/[a-fA-F0-9-]{36}/file|support/conversations/[a-fA-F0-9-]{36}/attachments/[a-fA-F0-9-]{36})/$',
    ).hasMatch(path)) {
      throw ArgumentError('Invalid document path');
    }
    final generation = _authGeneration;
    try {
      final response = await _dio.get<List<int>>(
        path,
        options: Options(
          responseType: ResponseType.bytes,
          followRedirects: false,
        ),
      );
      if (generation != _authGeneration) throw StateError('Session changed');
      return response.data!;
    } on DioException catch (error) {
      throw _mapError(error);
    }
  }

  Future<List<int>> syntheticPrescription(
    String id, {
    required bool approve,
  }) async {
    if (!customerDemo) {
      throw StateError('Synthetic prescription requires the local demo.');
    }
    final decision = approve ? 'approve' : 'reject';
    try {
      final response = await _dio.get<List<int>>(
        '/demo/sample/$decision/$id/',
        options: Options(responseType: ResponseType.bytes),
      );
      return response.data!;
    } on DioException catch (error) {
      throw _mapError(error);
    }
  }

  Future<Set<String>> syncFavoriteIds(
    String owner, {
    Set<String> add = const {},
    Set<String> remove = const {},
  }) async {
    const path = '/accounts/favorites/';
    final options = Options(headers: {'X-Favorites-Owner': owner});
    try {
      final response = add.isEmpty && remove.isEmpty
          ? await _dio.get<Map<String, dynamic>>(path, options: options)
          : await _dio.patch<Map<String, dynamic>>(
              path,
              data: {'add': add.toList(), 'remove': remove.toList()},
              options: options,
            );
      return (response.data!['medicine_ids'] as List).cast<String>().toSet();
    } on DioException catch (error) {
      throw _mapError(error);
    }
  }

  Future<Response<T>> patch<T>(String path, {Object? data}) async {
    try {
      return await _dio.patch<T>(path, data: data);
    } on DioException catch (error) {
      throw _mapError(error);
    }
  }

  Future<void> delete(String path) async {
    try {
      await _dio.delete<void>(path);
    } on DioException catch (error) {
      throw _mapError(error);
    }
  }

  Future<void> saveTokens(Map<String, dynamic> payload) async {
    _authGeneration++;
    await _writeTokens(payload);
  }

  Future<void> _writeTokens(Map<String, dynamic> payload) =>
      _serializeTokenWrite(() async {
        await _storage.write(
          key: 'access_token',
          value: payload['access'] as String,
        );
        final refresh = payload['refresh'] as String?;
        if (refresh != null) {
          await _storage.write(key: 'refresh_token', value: refresh);
        }
      });

  // Local erasure is always performed by the caller, including when offline.
  Future<void> revokeRefreshToken() async {
    try {
      final token = await _storage.read(key: 'refresh_token');
      if (token == null) return;
      await post<void>(
        '/auth/logout/',
        data: {'refresh': token},
      ).timeout(const Duration(seconds: 3));
    } catch (_) {
      // Revocation will also happen at token expiry.
    }
  }

  Future<void> clearTokens() async {
    _authGeneration++;
    await _serializeTokenWrite(() async {
      await _storage.delete(key: 'access_token');
      await _storage.delete(key: 'refresh_token');
    });
  }

  ApiException _mapError(DioException error) {
    final data = error.response?.data;
    if (error.response?.statusCode == 429) {
      return ApiException(
        DariStrings.rateLimit(),
        statusCode: 429,
        code: 'throttled',
      );
    }
    if (data is Map<String, dynamic> && data['error'] is Map<String, dynamic>) {
      final details = data['error'] as Map<String, dynamic>;
      return ApiException(
        details['message'] as String? ??
            DariStrings.t(
              'درخواست انجام نشد. دوباره کوشش کنید.',
              'The request could not be completed. Try again.',
            ),
        fields: details['fields'] as Map<String, dynamic>? ?? const {},
        statusCode: error.response?.statusCode,
        code: details['code'] as String?,
      );
    }
    if (error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.connectionTimeout) {
      return ApiException(
        DariStrings.t(
          'ارتباط با داروخانه برقرار نشد. اینترنت خود را بررسی و دوباره کوشش کنید.',
          'Could not reach the pharmacy. Check your internet connection and try again.',
        ),
      );
    }
    return ApiException(
      DariStrings.t(
        'مشکلی رخ داد. دوباره کوشش کنید.',
        'Something went wrong. Try again.',
      ),
      statusCode: error.response?.statusCode,
    );
  }
}
