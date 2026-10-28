import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class RiderSessionStore {
  static const String _tokenKey = 'rider_token';
  static const String _userKey = 'rider_user';
  static const String _onboardingSeenKey = 'rider_onboarding_seen';

  static Future<void> save({
    required String token,
    required Map<String, dynamic> user,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final rawExistingUser = prefs.getString(_userKey);
    final existingUser = rawExistingUser != null && rawExistingUser.isNotEmpty
        ? jsonDecode(rawExistingUser) as Map<String, dynamic>
        : <String, dynamic>{};
    final mergedUser = <String, dynamic>{
      ...existingUser,
      ...user,
    };
    final savedImagePath = existingUser['image_path']?.toString().trim() ?? '';
    final incomingImagePath = user['image_path']?.toString().trim() ?? '';
    if (incomingImagePath.isEmpty && savedImagePath.isNotEmpty) {
      mergedUser['image_path'] = savedImagePath;
    }

    await prefs.setBool(_onboardingSeenKey, true);
    await prefs.setString(_tokenKey, token);
    await prefs.setString(_userKey, jsonEncode(mergedUser));
  }

  static Future<void> markOnboardingSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onboardingSeenKey, true);
  }

  static Future<bool> isOnboardingSeen() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_onboardingSeenKey) ?? false;
  }

  static Future<String?> token() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_tokenKey);
  }

  static Future<bool> isLoggedIn() async {
    final savedToken = await token();
    return savedToken != null && savedToken.trim().isNotEmpty;
  }

  static Future<Map<String, dynamic>?> user() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_userKey);
    if (raw == null || raw.isEmpty) { 
      return null;
    }

    return jsonDecode(raw) as Map<String, dynamic>;
  }

  /// Merges [patches] into the stored user map without changing the token.
  static Future<void> updateUser(Map<String, dynamic> patches) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_userKey);
    final existing = raw != null && raw.isNotEmpty
        ? jsonDecode(raw) as Map<String, dynamic>
        : <String, dynamic>{};
    existing.addAll(patches);
    await prefs.setString(_userKey, jsonEncode(existing));
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_userKey);
  }
}
