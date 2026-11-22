import 'package:flutter/material.dart';

import '../../features/auth/presentation/pages/initial_location_picker_page.dart';
import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/destination/destination_page.dart';
import '../../features/home/home_page.dart';
import '../../features/onboarding/presentation/pages/onboarding_page.dart';
import '../../features/splash/splash_page.dart';

class AppRouter {
  static const String splash = '/';
  static const String onboarding = '/onboarding';
  static const String login = '/login';
  static const String initialLocation = '/initial-location';
  static const String riderHome = '/rider-home';
  static const String destination = '/destination';

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case splash:
        return _buildRoute(const SplashPage(), settings);
      case onboarding:
        return _buildRoute(const OnboardingPage(), settings);
      case login:
        return _buildRoute(const LoginPage(), settings);
      case initialLocation:
        return _buildRoute(const InitialLocationPickerPage(), settings);
      case riderHome:
        return _buildRoute(const RiderHomePage(), settings);
      case destination:
        return _buildRoute(const DestinationPage(), settings);
      default:
        return MaterialPageRoute<dynamic>(
          builder: (context) => const Scaffold(
            body: Center(
              child: Text('No route defined'),
            ),
          ),
        );
    }
  }

  static PageRouteBuilder<dynamic> _buildRoute(
      Widget page,
      RouteSettings settings,
      ) {
    return PageRouteBuilder<dynamic>(
      settings: settings,
      pageBuilder: (context, animation, secondaryAnimation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.08, 0),
            end: Offset.zero,
          ).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
          ),
          child: page,
        ),
      ),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(opacity: animation, child: child);
      },
      transitionDuration: const Duration(milliseconds: 420),
    );
  }
}

