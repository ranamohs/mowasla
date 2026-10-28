import 'dart:io';

import 'package:flutter/material.dart';

class ProfileState extends ChangeNotifier {
  ProfileState._();

  static final ProfileState instance = ProfileState._();

  String _name = 'مستخدم مواصلة';
  String _phone = '01000000000';
  String _email = 'user@mowasla.app';
  String _city = 'الفيوم';
  String? _imagePath;
  double _walletBalance = 0.00;
  String _gender = 'male';
  int _rideCount = 0;
  int _completedRideCount = 0;

  String get name => _name;
  String get phone => _phone;
  String get email => _email;
  String get city => _city;
  String? get imagePath => _imagePath;
  File? get imageFile => _imagePath == null ? null : File(_imagePath!);
  double get walletBalance => _walletBalance;
  String get gender => _gender;
  int get rideCount => _rideCount;
  int get completedRideCount => _completedRideCount;

  void updateFromApi(Map<String, dynamic> user) {
    _name = _sanitizeArabicText(
      user['name'],
      fallback: _name,
      emptyFallback: 'مستخدم مواصلة',
    );
    _phone = (user['phone'] as String?)?.trim().isNotEmpty == true
        ? user['phone'] as String
        : _phone;
    _email = (user['email'] as String?)?.trim().isNotEmpty == true
        ? user['email'] as String
        : _email;
    _city = _sanitizeArabicText(
      user['city'],
      fallback: _city,
      emptyFallback: 'الفيوم',
    );
    _walletBalance = (user['wallet_balance'] as num?)?.toDouble() ?? _walletBalance;
    _gender = (user['gender'] as String?)?.trim().isNotEmpty == true
        ? user['gender'] as String
        : _gender;
    final imagePath = user['image_path']?.toString().trim() ?? '';
    if (imagePath.isNotEmpty) {
      _imagePath = imagePath;
    }
    notifyListeners();
  }

  void updateProfile({
    required String name,
    required String phone,
    required String email,
    required String city,
    required String gender,
  }) {
    _name = _sanitizeArabicText(
      name,
      fallback: 'مستخدم مواصلة',
      emptyFallback: 'مستخدم مواصلة',
    );
    _phone = phone.trim().isEmpty ? '01000000000' : phone.trim();
    _email = email.trim().isEmpty ? 'user@mowasla.app' : email.trim();
    _city = _sanitizeArabicText(
      city,
      fallback: 'الفيوم',
      emptyFallback: 'الفيوم',
    );
    _gender = gender == 'female' ? 'female' : 'male';
    notifyListeners();
  }

  String _sanitizeArabicText(
    Object? value, {
    required String fallback,
    required String emptyFallback,
  }) {
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty) {
      return emptyFallback;
    }

    final lower = text.toLowerCase();
    final hasArabic = RegExp(r'[\u0600-\u06FF]').hasMatch(text);
    final looksBroken = text.contains('Ø') ||
        text.contains('Ù') ||
        text.contains('?') ||
        lower == 'null' ||
        lower == 'user' ||
        lower == 'unknown';

    if (hasArabic && !looksBroken) {
      return text;
    }

    return fallback;
  }

  void updateImage(String path) {
    _imagePath = path;
    notifyListeners();
  }

  void addToWallet(double amount) {
    if (amount <= 0) {
      return;
    }

    _walletBalance += amount;
    notifyListeners();
  }

  void updateRideStats({
    required int rideCount,
    required int completedRideCount,
  }) {
    _rideCount = rideCount;
    _completedRideCount = completedRideCount;
    notifyListeners();
  }

  bool deductFromWallet(double amount) {
    if (amount <= 0 || _walletBalance < amount) {
      return false;
    }

    _walletBalance -= amount;
    notifyListeners();
    return true;
  }
}
