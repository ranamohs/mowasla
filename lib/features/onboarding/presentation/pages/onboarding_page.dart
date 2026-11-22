import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

import '../../../../app/router/app_router.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/widgets/primary_action_button.dart';
import '../../../auth/data/rider_session_store.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  final List<_OnboardingItem> _items = const [
    _OnboardingItem(
      imagePath: AppAssets.onboardingOne,
      title: 'يلا نبدأ أول مشوار مع مواصلة',
      subtitle: 'استمتع بتجربة تنقل مريحة وآمنة في كل وقت وبأفضل الأسعار',
      buttonLabel: 'التالي',
      icon: Icons.arrow_forward_rounded,
    ),
    _OnboardingItem(
      imagePath: AppAssets.onboardingTwo,
      title: 'احجز مشوارك في ثواني',
      subtitle: 'اختر وجهتك وحدد نوع السيارة اللي يناسبك بسهولة ولمسة واحدة فقط',
      buttonLabel: 'متابعة',
      icon: Icons.arrow_forward_rounded,
    ),
    _OnboardingItem(
      imagePath: AppAssets.onboardingThree,
      title: 'أهلا بك في مواصلة!',
      subtitle: 'أمان وسرعة في كل مشوار',
      buttonLabel: 'ابدأ الآن',
      icon: Icons.rocket_launch_rounded,
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goNext() {
    if (_currentPage == _items.length - 1) {
      _finishOnboarding();
      return;
    }

    _pageController.nextPage(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _finishOnboarding() async {
    await RiderSessionStore.markOnboardingSeen();
    if (!mounted) {
      return;
    }

    Navigator.pushReplacementNamed(context, AppRouter.login);
  }

  @override
  Widget build(BuildContext context) {
    final currentItem = _items[_currentPage];

    return Scaffold(
      body: Container(
        color: const Color(0xFFFFFFFF),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 16, 22, 0),
                child: Row(
                  children: [
                    TextButton(
                      onPressed: _finishOnboarding,
                      child: const Text(
                        'تخطي',
                        style: TextStyle(
                          color: AppTheme.primary,
                          fontWeight: FontWeight.bold,
                          fontSize: 20,
                        ),
                      ),
                    ),
                    const Spacer(),
                    const _BrandHeader(),
                  ],
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  onPageChanged: (index) {
                    setState(() => _currentPage = index);
                  },
                  itemCount: _items.length,
                  itemBuilder: (context, index) {
                    return _OnboardingSlide(item: _items[index]);
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
                child: _PageIndicator(
                  currentPage: _currentPage,
                  totalPages: _items.length,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
                child: PrimaryActionButton(
                  label: currentItem.buttonLabel,
                  icon: currentItem.icon,
                  expanded: true,
                  onPressed: _goNext,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OnboardingSlide extends StatelessWidget {
  const _OnboardingSlide({required this.item});

  final _OnboardingItem item;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 24),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxHeight: 360),
            decoration: BoxDecoration(
              color: AppTheme.primary,
              borderRadius: BorderRadius.circular(28),
            ),
            clipBehavior: Clip.antiAlias,
            child: Image.asset(item.imagePath, fit: BoxFit.cover),
          ),
          const SizedBox(height: 34),
          Text(
            item.title,
            textAlign: TextAlign.center,
            style: textTheme.headlineMedium?.copyWith(
              fontSize: 30,
              fontWeight: FontWeight.w900,
              color: AppTheme.primary,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            item.subtitle,
            textAlign: TextAlign.center,
            style: textTheme.bodyLarge?.copyWith(
              color: AppTheme.mutedText,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'مواصلة',
          style: TextStyle(
            color: AppTheme.primary,
            fontSize: 24,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppTheme.primary,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.directions_car_filled_rounded,
            color: Colors.white,
            size: 18,
          ),
        ),
      ],
    );
  }
}

class _PageIndicator extends StatelessWidget {
  const _PageIndicator({
    required this.currentPage,
    required this.totalPages,
  });

  final int currentPage;
  final int totalPages;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(totalPages, (index) {
        final isActive = index == currentPage;

        return Padding(
          padding: EdgeInsets.only(right: index == totalPages - 1 ? 0 : 8),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: isActive ? 28 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: isActive
                  ? AppTheme.primary
                  : AppTheme.mutedText,
              borderRadius: BorderRadius.circular(20),
            ),
          ),
        );
      }),
    );
  }
}

class _OnboardingItem {
  const _OnboardingItem({
    required this.imagePath,
    required this.title,
    required this.subtitle,
    required this.buttonLabel,
    required this.icon,
  });

  final String imagePath;
  final String title;
  final String subtitle;
  final String buttonLabel;
  final IconData icon;
}

