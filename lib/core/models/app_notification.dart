import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class AppNotificationItem {
  const AppNotificationItem({
    required this.id,
    required this.role,
    required this.title,
    required this.body,
    required this.createdAt,
  });

  final int id;
  final String role;
  final String title;
  final String body;
  final String createdAt;

  factory AppNotificationItem.fromJson(Map<String, dynamic> json) {
    return AppNotificationItem(
      id: json['id'] as int,
      role: json['role']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      body: json['body']?.toString() ?? '',
      createdAt: json['created_at']?.toString() ?? '',
    );
  }

  IconData get icon {
    if (title.contains('خصم') || body.contains('خصم')) {
      return Icons.local_offer_rounded;
    }
    if (title.contains('محفظة') || body.contains('محفظة')) {
      return Icons.account_balance_wallet_rounded;
    }
    return Icons.notifications_active_rounded;
  }

  Color get accent {
    if (title.contains('خصم') || body.contains('خصم')) {
      return AppTheme.primary;
    }
    if (title.contains('محفظة') || body.contains('محفظة')) {
      return AppTheme.warning;
    }
    return const Color(0xFF9A4600);
  }
}
