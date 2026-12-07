import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/user_profile.dart';

/// Token de acceso y último perfil conocido. Nunca en SharedPreferences ni
/// en SQLite.
abstract class TokenStore {
  Future<String?> readToken();
  Future<UserProfile?> readUser();
  Future<void> save(String token, UserProfile user);
  Future<void> saveUser(UserProfile user);
  Future<void> clear();
}

/// Almacén cifrado del sistema (Keystore en Android).
class SecureTokenStore implements TokenStore {
  SecureTokenStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _tokenKey = 'eye_manager.access_token';
  static const _userKey = 'eye_manager.user';

  @override
  Future<String?> readToken() async {
    final t = await _storage.read(key: _tokenKey);
    return (t == null || t.isEmpty) ? null : t;
  }

  @override
  Future<UserProfile?> readUser() async {
    final raw = await _storage.read(key: _userKey);
    if (raw == null) return null;
    try {
      return UserProfile.fromJson(
        (jsonDecode(raw) as Map).cast<String, Object?>(),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(String token, UserProfile user) async {
    await _storage.write(key: _tokenKey, value: token);
    await saveUser(user);
  }

  @override
  Future<void> saveUser(UserProfile user) =>
      _storage.write(key: _userKey, value: jsonEncode(user.toJson()));

  @override
  Future<void> clear() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _userKey);
  }
}

/// En memoria, para pruebas.
class MemoryTokenStore implements TokenStore {
  MemoryTokenStore({this.token, this.user});

  String? token;
  UserProfile? user;

  @override
  Future<String?> readToken() async => token;

  @override
  Future<UserProfile?> readUser() async => user;

  @override
  Future<void> save(String token, UserProfile user) async {
    this.token = token;
    this.user = user;
  }

  @override
  Future<void> saveUser(UserProfile user) async => this.user = user;

  @override
  Future<void> clear() async {
    token = null;
    user = null;
  }
}
