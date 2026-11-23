import 'package:flutter/material.dart';
import '../constants/app_assets.dart';
import '../theme/app_colors.dart';

class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: Image.asset(
        AppAssets.brandBadge,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        semanticLabel: 'مواصلة',
        errorBuilder: (context, error, stackTrace) {
          return const Icon(
            Icons.local_taxi_rounded,
            size: 56,
            color: AppColors.accent,
          );
        },
      ),
    );
  }
}
