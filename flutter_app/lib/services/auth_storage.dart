import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';

/// Persists authenticated user session for up to 24 hours (or until explicit logout).
class AuthStorage {
  static const _kToken = 'bp_session_token';
  static const _kExpiresAt = 'bp_session_expires_at';
  static const _kUser = 'bp_user_json';

  static Future<void> saveSession({
    required String token,
    required String expiresAt,
    required AppUser user,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kToken, token);
    await prefs.setString(_kExpiresAt, expiresAt);
    await prefs.setString(_kUser, jsonEncode(user.toJson()));
  }

  static Future<String?> getValidToken() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_kToken);
    final exp = prefs.getString(_kExpiresAt);
    if (token == null || exp == null) return null;

    final expiry = DateTime.tryParse(exp.replaceFirst(' ', 'T'));
    if (expiry != null && DateTime.now().toUtc().isAfter(expiry.toUtc())) {
      await clear();
      return null;
    }
    return token;
  }

  static Future<AppUser?> getSavedUser() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kUser);
    if (raw == null) return null;
    try {
      return AppUser.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kToken);
    await prefs.remove(_kExpiresAt);
    await prefs.remove(_kUser);
  }
}
