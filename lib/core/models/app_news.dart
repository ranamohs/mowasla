import 'package:flutter/material.dart';

class AppNews {
  const AppNews({
    required this.id,
    required this.category,
    required this.title,
    required this.subtitle,
    required this.details,
    required this.createdAt,
  });

  final int id;
  final String category;
  final String title;
  final String subtitle;
  final String details;
  final String createdAt;

  factory AppNews.fromJson(Map<String, dynamic> json) {
    return AppNews(
      id: json['id'] as int,
      category: json['category']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      subtitle: json['subtitle']?.toString() ?? '',
      details: json['details']?.toString() ?? '',
      createdAt: json['created_at']?.toString() ?? '',
    );
  }

  IconData get icon {
    switch (category) {
      case 'عروض خاصة':
        return Icons.discount_rounded;
      case 'المقالات':
        return Icons.article_rounded;
      default:
        return Icons.newspaper_rounded;
    }
  }

  Color get imageTint {
    switch (category) {
      case 'عروض خاصة':
        return const Color(0xFF6B4F00);
      case 'المقالات':
        return const Color(0xFF3E3A2A);
      default:
        return const Color(0xFFB88700);
    }
  }
}
