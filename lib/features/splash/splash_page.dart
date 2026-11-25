import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/router/app_router.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/brand_logo.dart';
import '../auth/data/rider_session_store.dart';
import '../profile/profile_state.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage>
    with SingleTickerProviderStateMixin {
  final ApiClient _apiClient = ApiClient();
  late final AnimationController _controller;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..forward();

    _timer = Timer(const Duration(seconds: 3), _handleStartupNavigation);
  }

  Future<void> _handleStartupNavigation() async {
    final token = await RiderSessionStore.token();
    var isLoggedIn = token != null && token.trim().isNotEmpty;
    final hasSeenOnboarding = await RiderSessionStore.isOnboardingSeen();

    if (token != null && isLoggedIn) {
      final savedUser = await RiderSessionStore.user();
      if (savedUser != null) {
        ProfileState.instance.updateFromApi(savedUser);
      }

      try {
        final response = await _apiClient.get('/me', token: token);
        final user = response['user'];
        if (user is Map<String, dynamic>) {
          await RiderSessionStore.save(token: token, user: user);
          ProfileState.instance.updateFromApi(user);
        }
      } on ApiException catch (error) {
        // Keep the saved session when the profile refresh temporarily fails.
        if (error.statusCode == 401) {
          await RiderSessionStore.clear();
          isLoggedIn = false;
        }
      }
    }

    if (!mounted) {
      return;
    }

    final String nextRoute;
    if (isLoggedIn) {
      nextRoute = AppRouter.riderHome;
    } else if (hasSeenOnboarding) {
      nextRoute = AppRouter.login;
    } else {
      nextRoute = AppRouter.onboarding;
    }

    Navigator.pushReplacementNamed(context, nextRoute);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            children: [
              const Spacer(),
              const BrandLogo(size: 280),
              const SizedBox(height: 32),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'جارٍ تشغيل التطبيق...',
                  style: textTheme.bodyLarge?.copyWith(
                    color: AppColors.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  return LinearProgressIndicator(
                    value: _controller.value,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(20),
                    backgroundColor: AppColors.accentSurface,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AppColors.primary,
                    ),
                  );
                },
              ),
              const SizedBox(height: 18),
              Text(
                'نجهز لك كل شيء قبل الدخول',
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '© 2026 مواصلة',
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
