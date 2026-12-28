import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/profile_model.dart';
import 'request_timeout.dart';

class ApiException implements Exception {
  final int statusCode;
  final String message;

  const ApiException(this.statusCode, this.message);

  @override
  String toString() => message;
}

class ApiClient extends ChangeNotifier {
  ApiClient._();

  static final ApiClient instance = ApiClient._();

  static const _tokenKey = 'washcare_jwt_token';
  static const _refreshKey = 'washcare_refresh_token';
  static const _userKey = 'washcare_current_user';
  static const _envUrl = String.fromEnvironment('API_URL');

  String? _token;
  String? _refreshToken;
  ProfileModel? _user;
  bool _initialized = false;
  Future<bool>? _refreshing;

  String? get token => _token;
  ProfileModel? get currentUser => _user;
  bool get isLoggedIn => _token != null && _token!.isNotEmpty && _user != null;
  bool get initialized => _initialized;

  static String get baseUrl {
    if (_envUrl.isNotEmpty) return _envUrl;
    if (!kIsWeb && Platform.isAndroid) return 'http://10.0.2.2:5080/api';
    return 'http://localhost:5080/api';
  }

  static String get hostUrl => baseUrl.replaceFirst(RegExp(r'/api/?$'), '');

  /// Bản release chỉ được nói chuyện với máy chủ HTTPS. dart:io không áp dụng chính sách
  /// "cleartext" của Android, nên phải tự chặn ở đây để mật khẩu / token không đi qua HTTP.
  static bool get insecureInRelease =>
      kReleaseMode && !baseUrl.startsWith('https://');

  Future<void> init() async {
    if (_initialized) return;
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString(_tokenKey);
    _refreshToken = prefs.getString(_refreshKey);
    final rawUser = prefs.getString(_userKey);
    if (rawUser != null && _token != null && _token!.isNotEmpty) {
      try {
        _user = ProfileModel.fromJson(
          jsonDecode(rawUser) as Map<String, dynamic>,
        );
      } catch (_) {
        _token = null;
        _refreshToken = null;
        _user = null;
      }
    }
    _initialized = true;
    notifyListeners();
  }

  Future<void> _saveSession(
    String token,
    Map<String, dynamic> userJson, {
    String? refreshToken,
  }) async {
    _token = token;
    if (refreshToken != null && refreshToken.isNotEmpty) {
      _refreshToken = refreshToken;
    }
    _user = ProfileModel.fromJson(userJson);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
    if (_refreshToken != null && _refreshToken!.isNotEmpty) {
      await prefs.setString(_refreshKey, _refreshToken!);
    }
    await prefs.setString(_userKey, jsonEncode(userJson));
    notifyListeners();
  }

  Future<void> updateLocalUser(ProfileModel user) async {
    _user = user;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_userKey, jsonEncode(user.toJson()));
    notifyListeners();
  }

  /// Chạy trước khi xóa phiên (gỡ đăng ký push của máy khỏi tài khoản).
  Future<void> Function()? beforeSignOut;

  Future<void> signOut() async {
    final hook = beforeSignOut;
    if (hook != null && _token != null) await hook();
    if (_token != null && !insecureInRelease) {
      try {
        await http
            .post(Uri.parse('$baseUrl/auth/logout'), headers: _headers())
            .timeout(const Duration(seconds: 4));
      } catch (_) {}
    }
    _token = null;
    _refreshToken = null;
    _user = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_refreshKey);
    await prefs.remove(_userKey);
    notifyListeners();
  }

  /// API tài khoản cần đăng nhập thì được gia hạn phiên; đăng nhập/đăng ký/đăng xuất thì không.
  static bool _canRefresh(String path) =>
      !path.startsWith('/auth/') ||
      const {'/auth/me', '/auth/loyalty', '/auth/change-password'}
          .contains(path);

  Future<bool> _tryRefresh() {
    final rt = _refreshToken;
    if (rt == null || rt.isEmpty) return Future.value(false);
    return _refreshing ??= _doRefresh(rt).whenComplete(() => _refreshing = null);
  }

  Future<bool> _doRefresh(String rt) async {
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/auth/refresh'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'refreshToken': rt}),
          )
          .timeout(apiRequestTimeout);
      if (res.statusCode < 200 || res.statusCode >= 300) return false;
      final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final token = data['token'] as String?;
      final user = data['user'] as Map<String, dynamic>?;
      if (token == null || user == null) return false;
      await _saveSession(
        token,
        user,
        refreshToken: data['refreshToken'] as String?,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Map<String, String> _headers([Map<String, String>? extra]) {
    return {
      'Content-Type': 'application/json',
      if (_token != null && _token!.isNotEmpty)
        'Authorization': 'Bearer $_token',
      ...?extra,
    };
  }

  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? body,
    Map<String, String>? headers,
    bool retried = false,
  }) async {
    if (insecureInRelease) {
      throw const ApiException(
        0,
        'Ứng dụng chưa được cấu hình máy chủ HTTPS. Vui lòng liên hệ cửa hàng.',
      );
    }
    final uri = Uri.parse('$baseUrl$path');
    final encoded = body == null ? null : jsonEncode(body);
    late http.Response response;
    try {
      response = switch (method) {
        'POST' =>
          await http
              .post(uri, headers: _headers(headers), body: encoded)
              .timeout(apiRequestTimeout),
        'PUT' =>
          await http
              .put(uri, headers: _headers(headers), body: encoded)
              .timeout(apiRequestTimeout),
        'DELETE' =>
          await http
              .delete(uri, headers: _headers(headers))
              .timeout(apiRequestTimeout),
        _ =>
          await http
              .get(uri, headers: _headers(headers))
              .timeout(apiRequestTimeout),
      };
    } catch (e) {
      throw const ApiException(
        0,
        'Không kết nối được WashCare. Hãy kiểm tra mạng rồi thử lại.',
      );
    }

    dynamic data;
    if (response.bodyBytes.isNotEmpty) {
      try {
        data = jsonDecode(utf8.decode(response.bodyBytes));
      } catch (_) {
        data = null;
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return data;
    }

    if (response.statusCode == 401 &&
        _token != null &&
        !retried &&
        _canRefresh(path)) {
      if (await _tryRefresh()) {
        return request(
          path,
          method: method,
          body: body,
          headers: headers,
          retried: true,
        );
      }
    }

    if (response.statusCode == 401 && _token != null) {
      await signOut();
    }

    // Cùng câu chữ với website (frontend/src/api.js) khi máy chủ không gửi lý do cụ thể.
    String message = switch (response.statusCode) {
      401 => 'Phiên đăng nhập đã hết, vui lòng đăng nhập lại.',
      403 => 'Bạn không có quyền thực hiện thao tác này.',
      429 => 'Bạn thao tác quá nhanh, hãy thử lại sau một phút.',
      >= 500 =>
        'Máy chủ WashCare đang gặp sự cố, vui lòng thử lại sau ít phút.',
      _ => 'Có lỗi xảy ra (${response.statusCode}).',
    };
    if (data is Map<String, dynamic>) {
      if (data['message'] is String && (data['message'] as String).isNotEmpty) {
        message = data['message'] as String;
      } else if (data['errors'] is Map) {
        final first = (data['errors'] as Map).values.first;
        if (first is List && first.isNotEmpty) {
          message = first.first.toString();
        }
      }
    }
    throw ApiException(response.statusCode, message);
  }

  Future<dynamic> get(String path) => request(path);

  Future<dynamic> post(
    String path, {
    Object? body,
    Map<String, String>? headers,
  }) => request(path, method: 'POST', body: body, headers: headers);

  Future<dynamic> delete(String path) => request(path, method: 'DELETE');

  Future<dynamic> put(
    String path, {
    Object? body,
    Map<String, String>? headers,
  }) => request(path, method: 'PUT', body: body, headers: headers);

  Future<ProfileModel> login(String email, String password) async {
    final res = await post(
      '/auth/login',
      body: {'email': email, 'password': password},
    ) as Map<String, dynamic>;
    await _saveSession(
      res['token'] as String,
      res['user'] as Map<String, dynamic>,
      refreshToken: res['refreshToken'] as String?,
    );
    return _user!;
  }

  Future<String> fetchGoogleClientId() async {
    try {
      final res = await get('/auth/providers') as Map<String, dynamic>?;
      return (res?['googleClientId'] as String?)?.trim() ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<ProfileModel> loginWithGoogle(String idToken) async {
    final res = await post(
      '/auth/google',
      body: {'idToken': idToken},
    ) as Map<String, dynamic>;
    await _saveSession(
      res['token'] as String,
      res['user'] as Map<String, dynamic>,
      refreshToken: res['refreshToken'] as String?,
    );
    return _user!;
  }

  Future<ProfileModel> register({
    required String fullName,
    required String email,
    required String phone,
    required String password,
    String address = '',
  }) async {
    final res = await post(
      '/auth/register',
      body: {
        'fullName': fullName,
        'email': email,
        'phone': phone,
        'address': address,
        'password': password,
      },
    ) as Map<String, dynamic>;
    await _saveSession(
      res['token'] as String,
      res['user'] as Map<String, dynamic>,
      refreshToken: res['refreshToken'] as String?,
    );
    return _user!;
  }

  Future<ProfileModel> fetchMe() async {
    final res = await get('/auth/me') as Map<String, dynamic>;
    final user = ProfileModel.fromJson(res);
    await updateLocalUser(user);
    return user;
  }

  Future<ProfileModel> updateMe({
    required String fullName,
    required String phone,
    String? address,
  }) async {
    final res = await put(
      '/auth/me',
      body: {
        'fullName': fullName,
        'phone': phone,
        'address': address ?? _user?.address ?? '',
      },
    ) as Map<String, dynamic>;
    final user = ProfileModel.fromJson(res);
    await updateLocalUser(user);
    return user;
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final res = await post(
      '/auth/change-password',
      body: {'currentPassword': currentPassword, 'newPassword': newPassword},
    ) as Map<String, dynamic>;
    await _saveSession(
      res['token'] as String,
      res['user'] as Map<String, dynamic>,
    );
  }

  Future<Map<String, dynamic>> forgotPassword(String email) async {
    final res = await post(
      '/auth/forgot-password',
      body: {'email': email},
    ) as Map<String, dynamic>;
    return res;
  }

  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    await post(
      '/auth/reset-password',
      body: {'email': email, 'code': code, 'newPassword': newPassword},
    );
  }
}
