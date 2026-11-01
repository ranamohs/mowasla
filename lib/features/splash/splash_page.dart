import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/router/app_router.dart';
import '../../core/constants/app_assets.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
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
    bool isLoggedIn = await RiderSessionStore.isLoggedIn();
    final bool hasSeenOnboarding = await RiderSessionStore.isOnboardingSeen();
    final Map<String, dynamic>? savedUser = await RiderSessionStore.user();

    if (savedUser != null) {
      ProfileState.instance.updateFromApi(savedUser);
    }

    if (isLoggedIn) {
      final token = await RiderSessionStore.token();
      try {
        final response = await _apiClient.get('/me', token: token);
        final user = Map<String, dynamic>.from(
          response['user'] as Map<String, dynamic>,
        );
        ProfileState.instance.updateFromApi(user);
        await RiderSessionStore.save(token: token ?? '', user: user);
      } on ApiException {
        await RiderSessionStore.clear();
        isLoggedIn = false;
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
      backgroundColor: const Color(0xFF050505),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 26),
          child: Column(
            children: [
              const Spacer(),
              const SizedBox(height: 50),
              Center(
                child: Image.asset(
                  AppAssets.brandBadge,
                  width: 240,
                  height: 240,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                ),
              ),
              const Spacer(),
            //  const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'جاري التحميل...',
                  style: textTheme.bodyLarge?.copyWith(
                    color: const Color(0xFFFFFEFE),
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
                    backgroundColor: const Color(0xFFFFFEFE),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      Color(0xFF0000FF),
                    ),
                  );
                },
              ),
              const SizedBox(height: 24),
              Text(
                'تجربه نقل فاخره في انتظارك',
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFFFFFEFE),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                '© 2026 Mowsla',
                style: textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFFFFFEFE),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
